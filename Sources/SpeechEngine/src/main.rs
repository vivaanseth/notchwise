// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
//
// Notchwise's built-in speech engine. It hears the way Handy does
// (github.com/cjpais/Handy, MIT License, Copyright (c) 2025 CJ Pais): one
// worker process holds a transcribe-cpp model, streams text while the person
// talks, and gives the model the person's vocabulary, dropping a transcript
// that only reads that vocabulary back. Handy's worker protocol is reduced to
// what the app needs.
//
// One JSON request a line on stdin, one JSON reply a line on stdout:
//   {"op":"load","model":"/path/model.gguf"}
//       -> {"ok":true,"streaming":bool,"vocabulary":bool}
//   {"op":"begin","vocabulary":["MrBeast", ...]}       -> {"ok":true}
//   {"op":"feed","pcm":"<base64 f32 LE, 16 kHz mono>"} -> {"ok":true} or
//       {"ok":true,"committed":"...","tentative":"..."} when the text changed
//   {"op":"finish"}                                    -> {"ok":true,"text":"..."}
//   {"op":"cancel"}                                    -> {"ok":true}
//   {"op":"run","pcm":"...","vocabulary":[...]}        -> {"ok":true,"text":"..."}
// A failure answers {"ok":false,"error":"..."}. The process ends when stdin
// closes, which is how the app unloads the model.
//
// `notchwise-speech --file model.gguf audio.f32` transcribes a raw recording,
// and `--stream` streams it in pieces, both for testing.

use base64::Engine as _;
use serde::Deserialize;
use serde_json::{json, Value};
use std::io::{self, BufRead, Write};
use std::path::Path;
use transcribe_cpp::{Feature, Model, ModelOptions, RunOptions, Session, StreamOptions};

#[derive(Deserialize)]
struct Request {
    op: String,
    #[serde(default)]
    model: Option<String>,
    #[serde(default)]
    pcm: Option<String>,
    #[serde(default)]
    vocabulary: Vec<String>,
}

/// The longest recording heard again in full for the final text: twelve
/// seconds at 16 kHz.
const FULL_PASS_LIMIT: usize = 16_000 * 12;

struct Loaded {
    session: Session,
    streaming: bool,
    vocabulary: bool,
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    init_backends();
    if args.len() >= 4 && (args[1] == "--file" || args[1] == "--stream") {
        std::process::exit(test_file(&args[2], &args[3], args[1] == "--stream"));
    }
    serve();
}

fn init_backends() {
    // Intel Macs have no Metal build; the CPU backend is linked in.
    let _ = transcribe_cpp::init_backends_default();
}

fn serve() {
    let stdin = io::stdin();
    let mut lines = stdin.lock().lines();
    let mut out = io::stdout().lock();
    let mut loaded: Option<Loaded> = None;

    while let Some(Ok(line)) = lines.next() {
        let Ok(request) = serde_json::from_str::<Request>(&line) else {
            reply(&mut out, failure("unreadable request"));
            continue;
        };
        match request.op.as_str() {
            "load" => {
                // The old model goes first, so two are never held at once.
                loaded = None;
                let response = match request.model.as_deref().map(load) {
                    Some(Ok(model)) => {
                        let response = json!({"ok": true, "streaming": model.streaming, "vocabulary": model.vocabulary});
                        loaded = Some(model);
                        response
                    }
                    Some(Err(e)) => failure(&e),
                    None => failure("no model given"),
                };
                reply(&mut out, response);
            }
            "run" => {
                let response = match (loaded.as_mut(), request.pcm.as_deref().map(decode)) {
                    (Some(model), Some(pcm)) => {
                        let options = run_options(model, &request.vocabulary);
                        match transcribe(&mut model.session, &pcm, &options) {
                            Ok(text) => json!({"ok": true, "text": text}),
                            Err(e) => failure(&e),
                        }
                    }
                    (None, _) => failure("no model loaded"),
                    (_, None) => failure("no audio given"),
                };
                reply(&mut out, response);
            }
            "begin" => match loaded.as_mut() {
                Some(model) => {
                    let options = run_options(model, &request.vocabulary);
                    reply(&mut out, json!({"ok": true}));
                    if !listen(model, &options, &mut lines, &mut out) {
                        return;
                    }
                }
                None => reply(&mut out, failure("no model loaded")),
            },
            "cancel" => reply(&mut out, json!({"ok": true})),
            "feed" | "finish" => reply(&mut out, failure("not listening")),
            _ => reply(&mut out, failure("unknown request")),
        }
    }
}

/// One listening, from begin to finish or cancel. Streams when the model
/// can; either way the whole recording is kept, so a stream that hears
/// nothing still gets one full pass at the end, as Handy falls back to a
/// batch run. Returns false when stdin closed.
fn listen(
    model: &mut Loaded,
    options: &RunOptions,
    lines: &mut io::Lines<io::StdinLock<'_>>,
    out: &mut impl Write,
) -> bool {
    let mut recording: Vec<f32> = Vec::new();
    let streaming = model.streaming;
    let mut stream = if streaming {
        model.session.stream(options, &StreamOptions::default()).ok()
    } else {
        None
    };
    let mut last = (String::new(), String::new());

    while let Some(Ok(line)) = lines.next() {
        let Ok(request) = serde_json::from_str::<Request>(&line) else {
            reply(out, failure("unreadable request"));
            continue;
        };
        match request.op.as_str() {
            "feed" => {
                let pcm = request.pcm.as_deref().map(decode).unwrap_or_default();
                recording.extend_from_slice(&pcm);
                let mut response = json!({"ok": true});
                if let Some(live) = stream.as_mut() {
                    match live.feed(&pcm) {
                        Ok(update) if update.committed_changed || update.tentative_changed => {
                            let text = live.text();
                            if (text.committed.clone(), text.tentative.clone()) != last {
                                last = (text.committed.clone(), text.tentative.clone());
                                response = json!({"ok": true, "committed": text.committed, "tentative": text.tentative});
                            }
                        }
                        Ok(_) => {}
                        // A stream that fails stops streaming; the recording
                        // still gets its full pass at the end.
                        Err(_) => stream = None,
                    }
                }
                reply(out, response);
            }
            "finish" => {
                // The stream's words are for showing while the person talks;
                // the final text is one full pass with the vocabulary, as
                // Handy hears once the key is let go (the streaming API does
                // not take the vocabulary). A long recording keeps the
                // stream's text rather than wait for a second pass.
                let full_pass = !options.vocabulary.is_empty() && recording.len() <= FULL_PASS_LIMIT;
                let mut text = String::new();
                if let Some(mut live) = stream.take() {
                    if full_pass {
                        live.reset();
                    } else if live.finalize().is_ok() {
                        text = live.text().full.trim().to_string();
                    }
                }
                // The stream lets go of the session before the full pass.
                drop(stream);
                if echoes(&text, &options.vocabulary) {
                    text.clear();
                }
                if text.is_empty() && !recording.is_empty() {
                    text = transcribe(&mut model.session, &recording, options).unwrap_or_default();
                }
                reply(out, json!({"ok": true, "text": text}));
                return true;
            }
            "cancel" => {
                if let Some(mut live) = stream.take() {
                    live.reset();
                }
                reply(out, json!({"ok": true}));
                return true;
            }
            _ => reply(out, failure("listening: finish or cancel first")),
        }
    }
    false
}

fn load(path: &str) -> Result<Loaded, String> {
    let model = Model::load_with(Path::new(path), &ModelOptions::default())
        .map_err(|e| format!("Failed to load model: {e}"))?;
    let streaming = model.capabilities().map(|c| c.supports_streaming).unwrap_or(false);
    let vocabulary = model.supports(Feature::Vocabulary);
    let session = model.session().map_err(|e| format!("Failed to create session: {e}"))?;
    Ok(Loaded { session, streaming, vocabulary })
}

/// The options Handy runs with: the model's own defaults, and the custom
/// words as vocabulary only for a model that takes them.
fn run_options(model: &Loaded, vocabulary: &[String]) -> RunOptions {
    RunOptions {
        vocabulary: if model.vocabulary { vocabulary.to_vec() } else { Vec::new() },
        ..Default::default()
    }
}

fn transcribe(session: &mut Session, pcm: &[f32], options: &RunOptions) -> Result<String, String> {
    let transcript = session.run(pcm, options).map_err(|e| e.to_string())?;
    let text = transcript.text.trim().to_string();
    Ok(if echoes(&text, &options.vocabulary) { String::new() } else { text })
}

/// Whether `text` is the vocabulary read back instead of a transcript, as
/// Handy checks: a model that takes the words as a prompt can answer audio
/// with no speech by repeating the list in order. Three or more of them in
/// list order, with next to nothing else, is the list.
fn echoes(text: &str, vocabulary: &[String]) -> bool {
    let words = |s: &str| -> Vec<String> {
        s.split(|c: char| !c.is_alphanumeric())
            .filter(|word| !word.is_empty())
            .map(str::to_lowercase)
            .collect()
    };
    let said = words(text);
    let (mut at, mut found, mut covered) = (0, 0, 0);
    for term in vocabulary.iter().map(|term| words(term)) {
        if term.is_empty() || at >= said.len() {
            continue;
        }
        if let Some(offset) = said[at..].windows(term.len()).position(|w| w == term) {
            at += offset + term.len();
            found += 1;
            covered += term.len();
        }
    }
    found >= 3 && covered * 4 >= said.len() * 3
}

fn decode(base64: &str) -> Vec<f32> {
    let bytes = base64::engine::general_purpose::STANDARD.decode(base64).unwrap_or_default();
    bytes.chunks_exact(4).map(|b| f32::from_le_bytes([b[0], b[1], b[2], b[3]])).collect()
}

fn failure(message: &str) -> Value {
    json!({"ok": false, "error": message})
}

fn reply(out: &mut impl Write, value: Value) {
    let _ = writeln!(out, "{value}");
    let _ = out.flush();
}

/// For testing: a raw 16 kHz mono f32 recording, heard whole or streamed in
/// 320 ms pieces as the app feeds it.
fn test_file(model_path: &str, audio_path: &str, stream: bool) -> i32 {
    let started = std::time::Instant::now();
    let mut model = match load(model_path) {
        Ok(model) => model,
        Err(e) => {
            eprintln!("{e}");
            return 1;
        }
    };
    eprintln!(
        "loaded in {:.1}s, streaming={}, vocabulary={}",
        started.elapsed().as_secs_f32(),
        model.streaming,
        model.vocabulary
    );
    let bytes = std::fs::read(audio_path).unwrap_or_default();
    let pcm: Vec<f32> = bytes.chunks_exact(4).map(|b| f32::from_le_bytes([b[0], b[1], b[2], b[3]])).collect();
    let options = run_options(&model, &["MrBeast".to_string(), "YouTube".to_string()]);
    let started = std::time::Instant::now();
    if stream && model.streaming {
        let Ok(mut live) = model.session.stream(&options, &StreamOptions::default()) else {
            eprintln!("could not stream");
            return 1;
        };
        for piece in pcm.chunks(16_000 * 32 / 100) {
            if let Ok(update) = live.feed(piece) {
                if update.committed_changed || update.tentative_changed {
                    let text = live.text();
                    eprintln!("  {:.1}s  [{}] {}", started.elapsed().as_secs_f32(), text.committed, text.tentative);
                }
            }
        }
        let _ = live.finalize();
        println!("{}", live.text().full.trim());
    } else {
        match transcribe(&mut model.session, &pcm, &options) {
            Ok(text) => println!("{text}"),
            Err(e) => {
                eprintln!("{e}");
                return 1;
            }
        }
    }
    eprintln!("heard in {:.1}s", started.elapsed().as_secs_f32());
    0
}
