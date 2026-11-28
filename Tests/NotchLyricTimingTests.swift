// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Lyrics timed by when each line starts show a line at a time, with a ♪
/// wherever the music plays on with no one singing.
enum NotchLyricTimingTests {
    static func run(_ suite: TestSuite) {
        suite.expect(NotchLyricTiming.syllables(in: "I") == 1 && NotchLyricTiming.syllables(in: "time") == 1
                     && NotchLyricTiming.syllables(in: "baby") == 2 && NotchLyricTiming.syllables(in: "beautiful") == 3,
                     "syllables count vowel groups and leave a silent e out")
        suite.expect(NotchLyricTiming.syllables(in: "你好") == 2, "each Chinese character is a syllable")

        // One Dance's opening: sung in about two seconds, then eight before the next line.
        let lines = [NotchLyricLine(time: 3.44, text: "Baby, I like your style"),
                     NotchLyricLine(time: 11.44, text: "Grips on your waist, front way, back way"),
                     NotchLyricLine(time: 14.24, text: "You know that I don't play")]
        let shown = NotchLyricTiming.withInterludes(lines, duration: 174)
        suite.expect(shown.first == NotchLyricLine(time: 0, text: ""), "an intro before the first line shows a ♪")
        let breakLine = shown.first { $0.text.isEmpty && $0.time > 3.44 && $0.time < 11.44 }
        suite.expect(breakLine != nil && breakLine!.time > 3.44 + 1.2,
                     "a long pause after a line is sung shows a ♪, once the line has been sung")
        suite.expect(!shown.contains { $0.text.isEmpty && $0.time > 11.44 && $0.time < 14.24 },
                     "lines sung close together keep their lines")
        suite.expect(shown.last?.text.isEmpty == true && (shown.last?.time ?? 0) > 14.24,
                     "the music after the last line shows a ♪, not the last line sung")
        suite.expect(shown.filter { !$0.text.isEmpty } == lines, "every sung line stays, at its time")

        let marked = [NotchLyricLine(time: 1, text: "Hello"), NotchLyricLine(time: 4, text: ""),
                      NotchLyricLine(time: 20, text: "Again")]
        suite.expect(NotchLyricTiming.withInterludes(marked, duration: 22).filter { $0.text.isEmpty }.count == 1,
                     "a ♪ the lyrics already have is kept, not doubled")
        suite.expect(NotchLyricTiming.withInterludes([], duration: 100).isEmpty, "no lyrics, no ♪")

        let verse = (0..<8).map { NotchLyricLine(time: Double($0) * 1.2, text: "running through the city lights at night") }
        let pace = NotchLyricTiming.pace(of: verse)
        suite.expect(pace > 6 && NotchLyricTiming.paceRange.contains(pace), "a song's pace comes from its lines sung back to back")
        suite.expect(NotchLyricTiming.pace(of: Array(verse.prefix(2))) == NotchLyricTiming.defaultPace,
                     "too few lines to tell keeps a typical pace")
    }
}
