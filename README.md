<p align="center">
  <img src="docs/assets/readme/icon.png" width="128" alt="Notchwise icon">
</p>

<h1 align="center">Notchwise</h1>

<p align="center">
  <b>Your Mac's notch, finally useful.</b><br>
  A Dynamic Island in Liquid Glass, a private voice assistant and a toolbox of Mac utilities, in one app.
</p>

<p align="center">
  <a href="https://github.com/vivaanseth/notchwise/releases/latest"><b>Download</b></a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="#features">Features</a> ·
  <a href="#faq">FAQ</a> ·
  <a href="#build-from-source">Build from source</a>
</p>

<p align="center">
  <a href="https://github.com/vivaanseth/notchwise/releases/latest"><img src="https://img.shields.io/github/v/release/vivaanseth/notchwise?label=release&color=0a84ff" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-555" alt="Universal: Apple Silicon and Intel">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue" alt="License GPL 3.0 or later"></a>
</p>

<p align="center">
  <img src="docs/assets/readme/home.png" width="760" alt="The Notchwise island open on its Home: a greeting with the time and battery ring, focus and break timers, shortcuts, live CPU and memory readings, and a Mix widget with Cleaning Mode, Keep Awake, the time, battery, date and Focus">
</p>

## Why Notchwise

- **The notch becomes a place you use.** Hover over it and your day opens up: a Home you arrange like a phone's, with music, timers, calendar, weather and more.
- **Every control is one click away.** Everything Notchwise can do is in the island, searchable, and you can put any of it on your Home in any combination you like.
- **Real Liquid Glass.** On macOS 26 the island uses Apple's own Liquid Glass. On macOS 14 and 15, Notchwise can draw its own.
- **An assistant that respects your privacy.** Talk to it or type. Speech recognition and a free model run on your own Mac first, so most of what you say never leaves your computer.
- **One app instead of a dozen.** Volume mixer, system monitor, clipboard history, window snapping, screenshots, battery care and much more, all optional.
- **No account, no tracking, no subscription.** Everything stays on your Mac.

## Getting started

1. **Download** `Notchwise.dmg` from the [latest release](https://github.com/vivaanseth/notchwise/releases/latest).
2. **Open the disk image** and drag **Notchwise** into **Applications**.
3. **Open Notchwise.** It isn't notarized by Apple yet, so the first time, macOS asks you to confirm:
   - Right-click (or Control-click) Notchwise in Applications, choose **Open**, then **Open** again. Or
   - Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.
4. **Follow the short setup.** Pick the features you want; Notchwise only asks for the permissions those features need.
5. **Move your pointer to the notch.** The island opens and says hello, offering the weather and a lock screen.
6. **Make it yours.** Click the pencil on Home to move, resize, add and remove widgets. Click the grid next to it to see every control Notchwise has.

> [!TIP]
> Want the voice assistant to run fully offline? Install [Ollama](https://ollama.com) and Notchwise will use a local model automatically. It opens Ollama only when you start talking, never at login.

## Features

### The island

A Dynamic Island for the Mac, around the camera on a Mac with a notch and as a floating capsule on other displays. It opens on hover, closes when you leave, and moves with spring animations throughout.

- **Liquid Glass.** On macOS 26 Tahoe the island, its controls and Notchwise's panels use Apple's own Liquid Glass. On earlier versions you can turn on Notchwise's own glass, drawn with Metal shaders. On a dark wallpaper the island's edge catches the light, so it never disappears into the menu bar.
- **Home in one click.** A house button leads every page, so Home is always one click away.
- **Pages for everything.** Controls, Now Playing, Calendar, Timer, Clipboard, Files, Downloads, Captures, Notifications, System, Volume mixer, Battery and the assistant. Hide the ones you don't use in Settings → Dynamic Island.
- **Live activities** for music (with bars that move to the actual audio), timers, downloads, meetings, Focus, charging and AI agents at work.
- **Stand-in for the menu bar icon.** Everything the menu bar icon offers is also in the island, so you can hide the icon.
- **Sizes to suit you.** A Small island close to a phone's open Dynamic Island, roomier presets, or any width and height you set.

<table>
  <tr>
    <td width="50%"><img src="docs/assets/readme/controls.png" alt="All controls: readings and actions in one view, with a search field at the top"></td>
    <td width="50%"><img src="docs/assets/readme/mix.png" alt="Editing a Mix widget: the chosen pieces in order, with a search of every control below"></td>
  </tr>
  <tr>
    <td><b>All controls.</b> Every action, feature switch, slider, reading, window layout, media key and Settings page, in one searchable view. Lock your keyboard, keep the Mac awake or take a scrolling screenshot without leaving the island. Anything Notchwise adds shows up here on its own.</td>
    <td><b>Mix anything.</b> A Mix widget holds any controls you choose, in any order: a brightness slider, keyboard lock and the weather, say. Build one from its editor, or right-click any control and choose <b>Add to Home</b>.</td>
  </tr>
</table>

#### A Home you build

Home opens on a sky that follows the time of day, with a greeting, the clock, the weather, your Focus and the battery as a ring. Below it, whatever is running gets its own card: the song over its blurred cover, an agent at work, a timer or a download.

The rest is yours. Home is a four-column grid of widgets, each one to four columns wide and as tall as you make it. Choose from 22 kinds: Mix, Clock, Date, World Clock, Weather, Battery, Music, AI Agents, AI Spend, Pomodoro, Timer, Downloads, Up Next, Shortcuts, Vitals, Disk, Keep Awake, Microphone, Focus, Volume, Clipboard and Notes. Each one has its own options, and you can add the same kind more than once.

<p align="center">
  <img src="docs/assets/readme/pages.png" width="700" alt="Every island page as a grid of coloured icons with their keyboard shortcuts">
</p>

#### Music and lyrics

- **Now Playing** for Spotify, Music and other players, with live audio bars and a full-screen player.
- **Lyrics that follow the singer,** lit word by word, if you turn online lyrics on.
- **Your Spotify library** in the full-screen player: your playlists and albums, private ones included, read from the Spotify app itself. No Premium account or sign-in is needed.
- **A volume mixer** with per-app volume, boost past 100% and a five-band equalizer for each app.

#### Lock screen

Optionally, a full scene over your lock screen: a clock in Liquid Glass with the date, widgets for weather, battery, headphones, Focus, timers, events, agents and downloads, and while music plays, the cover, a player and its lyrics.

<p align="center">
  <img src="docs/assets/readme/dock.png" width="700" alt="The closed island's dock of pages">
</p>

Rest the pointer on the closed island to see every page in a dock, with the one you probably want first.

### The assistant

<table>
  <tr>
    <td width="55%"><img src="docs/assets/readme/assistant.png" alt="A conversation with the assistant, with a drafted message waiting for confirmation"></td>
    <td>
      <ul>
        <li><b>Hold a key and talk</b>, or just type. Words appear as you speak, and answers can be read aloud.</li>
        <li><b>Hears you on your Mac.</b> Handy's speech engine is built in, with Whisper and Apple's recognizer as alternatives. It learns the names you use.</li>
        <li><b>Local first, with a waterfall of backups.</b> A free model on your Mac handles what it can. Claude, ChatGPT, Gemini, OpenRouter, Groq and Mistral are optional, using the plan you already pay for or your own API keys. The task decides where to start; if an AI is unavailable or fails, the next one tries, and the local model is always the last resort.</li>
        <li><b>Gets things done.</b> Drafts messages, emails, notes, reminders and calendar events, and always asks before sending or changing anything. Ask it to open a YouTube channel and it opens the channel, not a search.</li>
        <li><b>Follow-ups and check-ins.</b> Suggested next questions under each answer, and "check in with me in 20 minutes" brings the island back when it's time.</li>
        <li><b>Dictation everywhere</b>, with clean-up on your Mac and a dictionary for names you use.</li>
      </ul>
    </td>
  </tr>
</table>

You can also send a question to [Freebuff](https://freebuff.com): say "ask Freebuff…" and Notchwise copies the question and opens it there.

### Battery care

Keep your battery healthy: set a charge limit, let it sail between levels, top up for a trip, calibrate, and pause charging when it's hot. A power-flow view shows where every watt goes.

<p align="center">
  <img src="docs/assets/readme/battery.png" width="700" alt="The island's Battery page showing the charge and the limit bar">
</p>

> [!NOTE]
> Holding a charge limit needs a small helper that runs as administrator. Someone with an administrator password approves it once.

### Settings that make sense

<p align="center">
  <img src="docs/assets/readme/settings.png" width="760" alt="Notchwise settings on the Dictation page, with the sidebar of every feature">
</p>

Install only the features you use: anything you turn off stops running and disappears. Every permission is explained in plain words, and Notchwise even tells you when a permission is no longer needed.

### Everything else

Click a category to see what's inside.

<details>
<summary><b>Sound</b></summary>

- **Volume mixer.** Set volume per app, boost quiet audio past 100%, shape each app with a five-band equalizer, and pin or reorder favorites. No audio driver required.
- **Per app output.** Play music through speakers while a call uses your headset.
- **Output switcher.** Switch audio outputs with a shortcut and lower the volume when headphones disconnect.
- **Microphone tools.** Choose a preferred input, adjust its level on supported devices, and mute all microphones with one shortcut.
- **Music app blocker.** Prevent unwanted Music launches after detected playback-button presses. Requires Accessibility.

</details>

<details>
<summary><b>Know what your Mac is doing</b></summary>

- **System monitor.** CPU, GPU, memory, temperatures, battery health and power use, with history graphs and a view of energy-hungry apps.
- **Fan Control (beta).** Set manual fan speeds or temperature curves and monitor live RPM.
- **Menu bar readouts.** Put your chosen readings, usage bars, battery time or fan speed directly in the menu bar.
- **Network.** See live traffic, session totals and your local IP address, or run a speed test.
- **Alerts.** Get notified about sustained CPU load, high temperatures, memory pressure, low disk space or low battery.

</details>

<details>
<summary><b>Windows and the Dock</b></summary>

- **App switcher.** Switch between apps and windows with live previews, search and display filters. A simpler mode works without screen capture.
- **Window layout.** Snap windows into layouts, move them between displays and restore earlier positions using shortcuts, screen edges or modifier-drag gestures.
- **Dock Preview.** Hover over Dock icons to preview windows across desktops. Switch, close, move or snap them from the preview.
- **Dock clicks.** Click an active app's Dock icon to minimize, hide or cycle through its windows.
- **Maximize windows.** Use the green button to fill the screen without creating another Space.
- **Fixed Space order.** Keep Spaces in the order you set instead of rearranging them by recent use. Turning it off restores your previous setting.
- **Quit on close.** Quit selected apps when their last window closes.
- **Quit and close protection.** Prevent accidental ⌘Q or ⌘W with a hold, double press or extra modifier, per app.

</details>

<details>
<summary><b>Keyboard and mouse</b></summary>

- **Text snippets.** Expand short triggers into text with clipboard, date and time variables, or insert snippets from a searchable menu.
- **Smooth scrolling.** Give your mouse wheel a fluid glide with adjustable speed and response.
- **Pointer acceleration.** Disable mouse acceleration and restore your previous setting when turned off.
- **Linear scrolling.** Make every mouse wheel notch scroll the same number of lines, however fast the wheel spins.
- **Focus follows mouse.** Bring the window under the pointer forward after an adjustable pause.
- **Scroll direction.** Invert vertical and horizontal mouse scrolling independently of the trackpad.
- **Scroll sideways while holding a key.** Turn vertical wheel movement into horizontal scrolling while holding a chosen key.
- **Side buttons.** Use mouse Back and Forward buttons in Finder, browsers and compatible apps.
- **Mouse button shortcuts.** Assign keys to extra buttons and side wheels, or use button-drag gestures for Spaces and Mission Control.
- **Middle click.** Turn a three-finger trackpad press into a middle click.
- **Apps to leave alone.** Exclude chosen apps from mouse enhancements.
- **Extra click filter.** Ignore accidental rapid clicks from worn mouse buttons without delaying normal clicks.
- **Key debounce.** Filter repeated letters caused by a worn keyboard.
- **Super key.** Use Caps Lock or a right-side modifier as a shortcut combination, with a separate tap action and app exclusions.
- **Keyboard shortcuts.** Manage feature shortcuts in one place, including optional takeover of supported macOS shortcuts while a feature is active.

</details>

<details>
<summary><b>Clipboard, files and links</b></summary>

- **Clipboard history.** Search local text, image and file history, pin favorites, preview entries and paste with shortcuts.
- **Auto clear clipboard.** Clear the system clipboard after a delay, sleep or lock, while keeping saved history.
- **Paste as plain text.** Paste without formatting while preserving the original clipboard content.
- **Shelf.** Park files, text and links near your cursor while dragging, then drop or share them later.
- **Finder shortcuts.** Move files with ⌘X and ⌘V, rename with F2, or paste copied images as PNG files.
- **Clean URL.** Remove tracking parameters from links, manually or automatically.
- **Disk image installer.** Install an app from a mounted disk image and eject it, with optional download cleanup.

</details>

<details>
<summary><b>Everyday tools</b></summary>

- **AI agents.** Follow Claude, Codex, OpenCode, GitHub Copilot and Freebuff in the Dynamic Island: plan limits and when they reset where available, tokens, API value, models, projects and live work, with a notice when a long task finishes. Codex's banked resets can be used from there too, and each extra Codex account (`CODEX_HOME`) can have a limits card of its own. Copilot uses local CLI/app session logs; its token totals update when shutdown metrics arrive, and aggregate API-value estimates use base rates. Freebuff reads its Desktop app's local project databases and uses the cost its messages record.
- **Weather.** Local weather in the island and on the lock screen, from your location or a city you choose.
- **Command Bar.** Search apps, windows, files, clipboard history, snippets and app menu commands from one field. Calculate, convert units, find emoji or run saved scripts.
- **Quick panel.** Open a floating palette of favorite tools with ⌃⌘V.
- **Quick toggles.** Switch appearance, hide desktop icons, eject disks, empty the Trash, lock the screen and more.
- **Radial menu.** Open a customizable wheel of apps, files, shortcuts and tools around the pointer, with profiles and submenus.
- **Scratchpad.** Keep autosaved notes in tabs, with Markdown preview and export, in a floating window or the island.
- **Timers.** A Pomodoro with your own focus and break lengths, timers and a stopwatch, on the island.
- **Cleaning Mode.** Lock keyboard input while cleaning, with a black screen or a small visible indicator. Find it in All controls by searching "lock keyboard".

</details>

<details>
<summary><b>Capture and create</b></summary>

- **Screen capture.** Switch between screenshots, recording, text recognition and color picking in one selector with a pixel magnifier.
- **Screenshot.** Capture an area, window, screen or scrolling page. Annotate, crop, redact, add backgrounds and watermarks, pin captures, send them through the Share menu or share an expiring link.
- **Screen recording.** Record with separate system-audio and microphone tracks. Trim, cut, add automatic zooms, blur private details and export video or GIFs, or share an expiring link.
- **Camera preview.** Check your camera in a floating mirror or the island before a call.
- **Copy text from screen.** Recognize text offline from any screen area, or read a QR code.
- **Color picker.** Copy a screen color as HEX, RGB, HSL or SwiftUI code.
- **Media tools.** Compress and edit videos, batch-convert images, add watermarks, make GIFs and extract text, all locally.

</details>

<details>
<summary><b>App management</b></summary>

- **App updates.** Check store apps, package-managed apps and supported developer feeds in one list. Install managed updates together or open an app's own updater.
- **Cleaner.** Remove caches, logs and app leftovers, manually or on a schedule.
- **Messaging downloads.** Review, organize or move messaging downloads to the Trash using retention rules.
- **Uninstaller.** Remove apps and review their related caches, preferences and helpers before moving them to the Trash.
- **Homebrew manager.** Search, install and remove formulae and casks without opening a terminal.
- **Port manager.** Find processes listening on network ports and stop them with Kill Process when installed.

</details>

<details>
<summary><b>Energy and display</b></summary>

- **Keep awake.** Keep your Mac working on a timer, with the lid closed, or while selected apps, power or external displays are present.
- **Displays.** Control individual displays and brightness, with hardware control where supported, half or quarter steps for the brightness keys, optional extra dimming below a monitor's minimum, and software dimming as a fallback.
- **Extra brightness.** Use a MacBook Pro XDR display's HDR headroom to go beyond its normal maximum brightness.
- **Bluetooth on sleep.** Disconnect Bluetooth during sleep and restore it on wake only if Notchwise turned it off.

</details>

## Privacy

Notchwise works on your Mac, without an account, analytics or tracking. Speech recognition runs on your Mac. It only goes online for things you ask for:

- the weather, if you turn it on ([Open-Meteo](https://open-meteo.com), using your location or a city you choose)
- song lyrics, if you turn them on
- finding songs (Apple's public iTunes catalogue) and naming playlists you add by link
- speech models you choose to download
- a speed test, Homebrew actions and app update checks
- the cloud AIs you choose to connect

Read the details in the [privacy notes](docs/PRIVACY.md) and the [permissions guide](docs/PERMISSIONS.md).

## FAQ

<details>
<summary><b>Which Macs does it run on?</b></summary>

Any Mac with macOS 14 Sonoma or later, Apple Silicon or Intel. The download is a universal app. The island looks best on a Mac with a notch, and works as a floating capsule on other displays.
</details>

<details>
<summary><b>Why does the glass look different on my Mac?</b></summary>

On macOS 26 Tahoe, Notchwise uses Apple's own Liquid Glass, the same material as the system, and turns it on for you. On macOS 14 and 15, which don't have it, you can turn on Notchwise's own glass in Settings → Dynamic Island; it needs Screen Recording to see what's behind the island. With glass off, the island is black, like an iPhone's.
</details>

<details>
<summary><b>How do I put a control on my Home?</b></summary>

Open **All controls** (the grid button on Home, or right-click the island), right-click any control and choose **Add to Home**. It goes into a Mix widget, which you can edit from Home's pencil button to reorder or remove its pieces.
</details>

<details>
<summary><b>macOS says it can't check Notchwise for malicious software.</b></summary>

Notchwise isn't notarized by Apple yet. Right-click it in Applications and choose **Open**, or click **Open Anyway** in System Settings → Privacy & Security. You only need to do this once.
</details>

<details>
<summary><b>Does the assistant need the internet or a paid AI?</b></summary>

No. Speech recognition runs on your Mac, and with [Ollama](https://ollama.com) installed the assistant runs on a free local model. Connecting a cloud AI is optional.
</details>

<details>
<summary><b>How do I update?</b></summary>

Notchwise tells you when a new version is out. Download it and replace the app in Applications. Your settings and permissions carry over.
</details>

<details>
<summary><b>How do I uninstall it?</b></summary>

Use **Uninstall Notchwise completely** in Settings → Advanced to remove the app and everything it set up, or drag it to the Trash.
</details>

## Build from source

You need the Xcode Command Line Tools (`xcode-select --install`). [Rust](https://rustup.rs) is optional: with it, the build includes the built-in speech engine; without it, Notchwise hears with Whisper or Apple's recognizer.

```sh
git clone https://github.com/vivaanseth/notchwise.git
cd notchwise
./Tools/setup-signing.sh   # once: a local signing identity, so permissions survive rebuilds
./build.sh                 # builds build/stage/Notchwise.app
./build.sh --test          # runs the test suites
```

The first build with Rust compiles the speech engine, which takes several minutes. Later builds reuse it. See the [contributing guide](CONTRIBUTING.md) for the project layout, and [the island's design](docs/ISLAND_DESIGN.md) for its visual rules.

## Help and feedback

Found a bug or have an idea? [Open an issue](https://github.com/vivaanseth/notchwise/issues/new). The [troubleshooting guide](docs/TROUBLESHOOTING.md) covers the common fixes, and security issues go through the [security policy](SECURITY.md).

## Credits

Notchwise is built on **[Vorssaint](https://github.com/vorssaint/vorssaint-utils)**, a free, open-source Mac utility by Vorssaint, licensed under GPL-3.0-or-later. Its menu bar utilities and the original island come from Vorssaint 3.4.2. Notchwise adds the voice assistant, universal builds, Battery Care, the customizable island, Liquid Glass, the lock screen, the redesign and many fixes. Notchwise is an independent project and is not affiliated with or endorsed by Vorssaint.

The speech engine comes from [Handy](https://handy.computer), under the MIT license; its license is in [Sources/SpeechEngine](Sources/SpeechEngine/HANDY-LICENSE.txt). Weather data is by [Open-Meteo](https://open-meteo.com) (CC BY 4.0). Lyrics come from [LRCLIB](https://lrclib.net).

The assistant's design is inspired by VoiceOS, and the island's glass and lock screen by Canopy. Notchwise is not affiliated with, endorsed by or connected to VoiceOS, Canopy, Handy, Freebuff or their makers.

## License

Notchwise is free software under the [GNU GPL 3.0 or later](LICENSE). Copyright © 2026 Vivaan; portions copyright © 2026 Vorssaint. See [TRADEMARKS.md](TRADEMARKS.md) for names and branding.
