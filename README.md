# PSBoombox

<p align="center">
  <img src="Docs/Images/PSBoomboxIcon512.png" />
</p>

## Version 3.0 "Boomcast" is Here!

<p align="center">
  <img src="Docs/Images/PSBoomboxBoompodBannerLowRes.png" />
</p>

Norman Osborne ~~has officially endorsed~~  _still_ endorses PSBoombox.

<p align="center">
  <img src="Docs/Images/PSBoomboxThing.jpg" />
</p>

---

## WTH

PSBoombox will let you boom that box, all in the terminal. Inspired by [MOC](https://terminaltrove.com/moc/), [CMUS](https://cmus.github.io/), and Winamp (because we still gotta whip that llama's azz).

---

## Features

- **Plays audio files** because that's kinda the point. Supported formats are listed below.
- **Cross-platform support** for Windows, macOS, and Linux. Now you can rock out with Satya, apples, and penguins.
- **Wide-Character support** for all those songs you listen to that aren't in English.
- **256-color fallback support** because even though TrueColor is king, sometimes it's necessary to be the court jester.
- **10-band equalizer** to tweak that noise real good.
- **A visualizer** which was one of the cool things Windows Media Player had.
- **Directory browsing** so you can find stuff.
- **Responsive layouts** to fit sungly in that terminal window.
- **Dark and light themes** for when you're feeling happy or moody.
- **Notifications** can and will show when new tracks start (all non-Radio playback).
- **Podcast subscriptions** because why have a separate program for that?
- **Radio mode (new in Boomcast)** makes broadcasting your audio over the network easy peasy.

<!-- - Plays audio files across OS-native backends (Windows Media Foundation / `winmm`, macOS CoreAudio `AudioQueue`, Linux PulseAudio / PipeWire via `libpulse-simple` + `ffmpeg`). Supported formats listed below.
- 10-band equalizer with a few baked in presets and the ability to create your own.
- A fancy little Visualizer Mode. Because what the hell.
- Directory browsing (with `~` path expansion and optional dotfile visibility) plus an in-memory playlist supporting common playlist formats (listed below).
- Responsive layout. Will resize with the buffer window/pane. If the buffer drops below certain dimensions, you'll be smacked in your face.
- Dark and light color themes for your eyelids to enjoy.
- Cross-platform **Desktop Notifications** with embedded track metadata (optional [`BurntToast`](https://github.com/Windos/BurntToast) on Windows, native `osascript` on macOS, `notify-send` on Linux).
- **Podcast Mode** (`2`) with RSS + iTunes search/subscriptions, alphabetical sorting (`L`), complete offline downloads, and **Fullscreen Artwork & Show Notes** (`V`).
- **Radio Mode ("Boomcast")** (`2`) for Icecast-compatible live **AAC-ADTS** HTTP streaming with ICY track metadata, decoupled playback, an embedded 10-band Radio Equalizer, and an optional browser **Web Player**.
- Centralized **Options Menu** (`3`) with **General** (desktop notifications, quit confirmation prompt, show dotfiles), **Podcasts** (startup refresh, completed episode retention, download folder), and **Radio** (server port, bitrate, max listeners, mount path, station ID, LAN binding, web player) settings. -->

---

## System & Software Requirements

| Requirement | Specification |
| --- | --- |
| **Operating System** | Windows, macOS, and Linux |
| **PowerShell** | **PowerShell Core 7.0+** Windows PowerShell 5.1 is not supported and likely won't be due to impending deprecation by Microsoft and lack of cross-platform support. |
| **Terminal Emulator** | VT/ANSI terminal with **24-bit TrueColor (256-color fallback)** and **Unicode** glyph support. Tested with `Cascadia Code`, `Consolas`, and `GeistMono Nerd Font` fonts. RMV with other fonts; I can't test everything. Headless terminals in Linux have been tested and work as well, obviously with diminished character fidelity in certain cases. |
| **Terminal Size** | Minimum **80 × 24** cells. Layout scales with your buffer size. |
| **Audio Output** | Speakers. Your mouth isn't acceptable. |
| **Optional Dependencies** | [`BurntToast`](https://github.com/Windos/BurntToast) (`v1.1.0`) for Windows Toast Notifications *(optional, Windows only — dynamically detected if installed)*; `notify-send` (`libnotify`) for Linux desktop notifications; `osascript` for macOS notifications. |
| **Required Dependencies** | [`Sixel`](https://www.powershellgallery.com/packages/Sixel) (`v0.7.1`) for Fullscreen Podcast Album Artwork rendering *(installed automatically via `Install-Module PSBoombox`)*; **`ffmpeg`** on **macOS** and **Linux** for audio decoding and Radio AAC-ADTS encoding *(not required on Windows)*. |

### Known Good Operating Systems

![Static Badge](https://img.shields.io/badge/Windows-10-green?style=flat)
![Static Badge](https://img.shields.io/badge/Windows-11-green?style=flat)
![Static Badge](https://img.shields.io/badge/macOS-27%20Golden%20Gate-green?style=flat)
![Static Badge](https://img.shields.io/badge/Linux-Fedora%2045%20GNOME-green?style=flat)
![Static Badge](https://img.shields.io/badge/Linux-Fedora%2045%20KDE-green?style=flat)
![Static Badge](https://img.shields.io/badge/Linux-Fedora%2045%20Headless-green?style=flat)

### Known Good Terminal Emulators

![Static Badge](https://img.shields.io/badge/xterm%20256-green?style=flat)
![Static Badge](https://img.shields.io/badge/GNOME%20Terminal-green?style=flat)
![Static Badge](https://img.shields.io/badge/Konsole-green?style=flat)
![Static Badge](https://img.shields.io/badge/Windows%20Terminal-green?style=flat)

---

## Installation & Module Loading

PSBoombox is available on the PowerShell Gallery. Install, then import. Easy, peasy.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxInstallationDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxInstallationLight.png">
    <img alt="PSBoombox Installation" src="Docs/Images/PSBoomboxInstallationLight.png" />
  </picture>
</p>

### Platform Prerequisites

#### Windows

Windows doesn't need any external dependencies. If you want the notifications feature to work, you'll need to install the `BurntToast` module and ensure it's imported into your session before launching PSBoombox:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxBurntToastInstallationDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxBurntToastInstallationLight.png">
    <img alt="PSBoombox BurntToast Installation" src="Docs/Images/PSBoomboxBurntToastInstallationLight.png" />
  </picture>
</p>

Installing the PSBoombox Module from the PowerShell Gallery will automatically install the `Sixel` module. PSBoombox will use native Windows Media Foundation for audio playback.

#### macOS (Homebrew)

Mac users will need to install `ffmpeg` via [Homebrew](https://brew.sh/):

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxMacFfmpegInstallationDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxMacFfmpegInstallationLight.png">
    <img alt="PSBoombox Mac FFMpeg Installation" src="Docs/Images/PSBoomboxMacFfmpegInstallationLight.png" />
  </picture>
</p>

Installation the PSBoombox Module from the PowerShell Gallery will automatically install the `Sixel` module. PSBoombox will use `CoreAudio` and `ffmpeg` for audio playback/streaming.

#### Linux - Debian/Ubuntu (`apt`)

Debian Linux users will need `ffmpeg` and, if not already installed (which it likely is but whatever), `libnotify-bin` for desktop notifications (doesn't work in headless installations):

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxDebianDepsInstallationDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxDebianDepsInstallationLight.png">
    <img alt="PSBoombox Debain Dependencies Installation" src="Docs/Images/PSBoomboxDebianDepsInstallationLight.png" />
  </picture>
</p>

Installation of the PSBoombox Module from the PowerShell Gallery will automatically install the `Sixel` module. PSBoombox will use `PipeWire/PulseAudio` and `ffmpeg` for audio playback/streaming.

#### Linux - Fedora/RHEL (`dnf`/`yum`)

Fedora or RHEL-based Linux users will need `ffmpeg` and, if not already installed (which it likely is but whatever), `libnotify` for desktop notifications (doesn't work in headless installations):

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxRhelDepsInstallationDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxRhelDepsInstallationLight.png">
    <img alt="PSBoombox RHEL Dependencies Installation" src="Docs/Images/PSBoomboxRhelDepsInstallationLight.png" />
  </picture>
</p>

Installation of the PSBoombox Module from the PowerShell Gallery will automatically install the `Sixel` module. PSBoombox will use `PipeWire/PulseAudio` and `ffmpeg` for audio playback/streaming.

#### Linux - Headless

A caveat with a headless Linux machine is that depending on the hardware availability or VM capabilities (or lack thereof), is that you may need to create a PulseAudio Null Sink:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxLinuxHeadlessNullSinkDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxLinuxHeadlessNullSinkLight.png">
    <img alt="PSBoombox RHEL Dependencies Installation" src="Docs/Images/PSBoomboxLinuxHeadlessNullSinkLight.png" />
  </picture>
</p>

---

## Invocation

Starting PSBoombox is really simple: `Start-PSBoombox`. There are several options you can apply to modify the startup behavior:

### Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `-Path` | `[String]` | Current Working Directory | Optional starting directory displayed in the Directory Browser pane (relative, rooted, or `~` home-relative paths supported). If omitted, PSBoombox will use the current directory you started it from. |
| `-Playlist` | `[String]` | Empty (`''`) | Optional path to a `.m3u`, `.m3u8`, `.pls`, or `.wpl` playlist file to load on startup (`~` expansion supported). If omitted, PSBoombox will use a default, empty, in-memory playlist. |
| `-Theme` | `[String]` | Persisted / `'PSBoombox Default'` | Optional built-in theme name (e.g. `'Catppuccin Latte'`, `'Dracula'`, `'Nord'`) or path to a custom Gogh-format `.json` color scheme file (`~` expansion supported). |

### Examples

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxInvocationDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxInvocationLight.png">
    <img alt="PSBoombox Invocation" src="Docs/Images/PSBoomboxInvocationLight.png" />
  </picture>
</p>

---

## Supported Formats

### Audio Formats

| Extension | Format | Caveats |
| --- | --- | --- |
| `.mp3` | MPEG Audio Layer III |  |
| `.wav` | RIFF WAVE PCM *(8/16/24/32-bit, up to 7.1 ch)* |  |
| `.wma` | Windows Media Audio |  |
| `.flac` | Free Lossless Audio Codec |  |
| `.m4a`, `.aac` | MPEG-4 Audio (AAC / ALAC) & ADTS AAC |  |
| `.mka`, `.weba` | Matroska / WebM Audio |  |
| `.mid`, `.midi` | Standard MIDI | Windows only; doesn't support EQ and Visualizer Mode |

Pure-C# binary metadata readers extract track tags (title, artist, and album) across all eight native audio formats on Windows, macOS, and Linux.

### Playlist Formats

| Extension | Format | Notes |
| --- | --- | --- |
| `.m3u` | M3U Playlist |  |
| `.m3u8` | UTF-8 M3U Playlist |  |
| `.pls` | PLS Playlist |  |
| `.wpl` | Windows Media Player Playlist |  |

---

## Usage Guide

### Interface Overview

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxLocalMediaDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxLocalMediaLight.png">
    <img alt="PSBoombox Local Media" src="Docs/Images/PSBoomboxLocalMediaLight.png" />
  </picture>
</p>

The TUI divides the terminal into four regions:

1. **Playback Controls (Top Panel)**: Displays the active track title (with wide-character CJK/emoji display-width awareness), `[ON AIR: N]` indicator when Radio Mode is broadcasting in the background, compact equalizer badge (`[EQ:Off]` or `[EQ:<Preset>]`), state badge (`[STOPPED]`, `[LOADING]`, `[PLAYING]`, `[PAUSED]`, `[ERROR]`), animated activity indicator, seekable track progress bar (`HH:MM:SS`), common controls (`|◀`, `▶`/`‖`, `■`, `▶|`, `Rpt:Off|All|One`, `Shf:Off|On`), and volume/mute indicator (`VOL`/`MUT`).
2. **Directory Browser (Bottom-Left Panel)**: Shows the current path and media file count in the title bar (`Dir: <path> (<count>)`), color-coded by entry type:
   - `.. (Parent Directory)` *(orange)*
   - `[DIR] <Folder>` *(cyan)*
   - `≡ <Playlist>` *(purple)*
   - `♪ <Audio File>` *(white; turns green with `▶` when playing, highlighted with a theme accent background when selected)*
3. **Playlist (Bottom-Right Panel)**: Shows the active playlist name (when loaded/saved) and track count, track numbering and a green `▶` marker on the active track.
4. **Status Footer (Bottom Row)**: Displays the latest action status or error message on the bottom row.

### Help Menu

A Help dialog that provides all available keyboard shortcuts for each mode is available by pressing the `1` key.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxHelpDialogDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxHelpDialogLight.png">
    <img alt="PSBoombox Help Dialog" src="Docs/Images/PSBoomboxHelpDialogLight.png" />
  </picture>
</p>

The `Left` or `Right` arrow keys will cycle between the active tab (highlighted with italicized font). If the content stretches beyond the boundary of the window, a paging arrow will appear on the bottom-right or top-right side of the list to indicate this. You use the `Up` or `Down` arrow keys to page the list:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxHelpNavigationDark.gif" width="70%">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxHelpNavigationLight.gif" width="70%">
    <img alt="PSBoombox Help Navigation" src="Docs/Images/PSBoomboxHelpNavigationLight.gif" width="70%" />
  </picture>
</p>

---

### Browsing Directories & Building a Playlist

- Use `Up` / `Down` (`PageUp` / `PageDown` / `Home` / `End`) in the **Directory Browser** to highlight items.
- Press `Enter` on `[DIR]` or `.. (Parent Directory)` (or `Backspace` anywhere in the Directory Browser) to change folders.
- Press `Enter` on a playlist entry (`≡ Favorites.pls`) to load it into the **Playlist** pane.
- Press `Enter` on an audio file (`♪ Midnight Drive.mp3`) to add it to the playlist (if not already queued) and start playback immediately.
- Press `A` to append the highlighted audio file—or, when highlighted on a `[DIR]` folder, all top-level supported audio files inside that directory—to the playlist without interrupting playback.
- Press `Tab` to move focus to the **Playlist** pane to play (`Enter`), reorder (`U`/`Shift+Up`, `J`/`Shift+Down`), remove (`Delete`/`X`), or clear (`C`) tracks.

---

### Controlling Playback, Seeking & Volume

Press `Tab` (or `Shift+Tab`) to cycle focus to the top **PSBoombox** panel:

- **Transport Row**: Use `Left` / `Right` to move between `|◀`, `▶` / `‖`, `■`, `▶|`, `Rpt:*`, `Shf:*`, and `VOL`. Press `Enter` or `Space` to trigger the focused button.
- **Track Scrubber**: Press `Up` from any transport button to highlight the progress bar, then use `Left` / `Right` to seek backward or forward in **5-second** steps. Press `Down` to return to the transport row.
- **Volume Control**: Move focus to `VOL` and press `Up` / `Down` to adjust volume in **5%** increments or toggle mute (`MUT`). The bar renders green up to 80%, amber above 80%, and red when muted. On Windows, if MCI per-alias volume commands are unavailable for a given format, `PSBoombox` falls back to Windows wave output volume and restores your original system wave level cleanly on exit.

Alternatively, there are global keys you can press to perform these funcions without needing to navigate to the control panel:

- `N` - Skip to the next track.
- `P` - Skip to the previous track.
- `Space` - Pause/Resume current track.
- `R` - Cycle repeat mode.
- `H` - Toggle shuffle mode.
- `+` - Increase volume by 5%.
- `-` - Decrease volume by 5%.

A full list of keyboard shortcuts can be found in the Help menu by pressing the `1` key.

---

### Jumping Directly to a Directory

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxDirJumpDark.gif" width="70%">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxDirJumpLight.gif" width="70%">
    <img alt="PSBoombox Directory Jump" src="Docs/Images/PSBoomboxDirJumpLight.gif" width="70%" />
  </picture>
</p>

Press `G` from anywhere in the main screen to open the centered **Go to Directory** modal:

- Type or edit any absolute, relative, or `~` home-relative directory path (up to 260 characters with horizontal scrolling).
- Press `Enter` (or `Tab` to `[ Go ]`) to load the directory, or press `Esc` to cancel.
- Invalid or nonexistent paths report an inline error inside the modal without discarding your input.

---

### Saving Playlists

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxPlaylistSaveDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxPlaylistSaveLight.png">
    <img alt="PSBoombox Playlist Save" src="Docs/Images/PSBoomboxPlaylistSaveLight.png" />
  </picture>
</p>

Press `W` at any time on the main screen to open the **Save Playlist** modal:

- Pre-fills the path using your active playlist's source path or `<CurrentDir>/playlist.m3u8`.
- Enter a filename ending in `.m3u`, `.m3u8`, `.pls`, or `.wpl` (omitting an extension defaults to `.m3u8`).
- Press `Enter` (or select `[ Save ]`) to write the playlist to disk and immediately refresh the Directory Browser listing.

---

### Tuning the Equalizer (`E`)

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxEqualizerDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxEqualizerLight.png">
    <img alt="PSBoombox Equalizer" src="Docs/Images/PSBoomboxEqualizerLight.png" />
  </picture>
</p>

Press `E` from anywhere on the main screen to open the centered **Equalizer (10-Band ISO)** modal while audio continues playing smoothly:

- **On/Off Toggle (`T` or `[ EQ: On/Off ]`)**: Enables or disables equalization in real time and immediately updates the top panel badge (`[EQ:<Preset>]` or `[EQ:Off]`). Your enabled/disabled state is persisted in `config.json` and restored automatically on the next launch.
- **Preamp & 10 ISO Bands (`Pre`, `31 Hz` – `16 kHz`)**: Use `Left` / `Right` to move across `Pre` and all 10 frequency bands, then adjust values from **`-12 dB` to `+12 dB` in `1 dB` steps** (`Up` / `Down`, `PageUp` / `PageDown` for ±3 dB, `Home` / `End` for ±12 dB, or `0` to zero the selected slider). All changes take effect live during playback and automatically switch the active profile to `Custom`.
- **9 Baked-In Presets (`P` / `Shift+P` or `[ < Preset > ]`)**: Cycle through `Flat`, `Bass Boost`, `Rock`, `Pop`, `Jazz`, `Classical`, `Vocal`, `Electronic`, and `Treble Boost`, plus any saved user presets. Press `F` to quickly reset all bands back to `Flat`.
- **Custom Named User Presets (`S` / `X`)**: Press `S` (or select `[ Save ]`) to name and store your current fader curve in `config.json`. All saved custom presets are automatically reloaded on startup alongside your active preset and On/Off setting. Press `X` (or select `[ Del ]`) to remove the active custom user preset.

---

### Visualizer Mode (`V`)

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxVisualizationsDark.gif" width="70%">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxVisualizationsLight.gif" width="70%">
    <img alt="PSBoombox Visualizations" src="Docs/Images/PSBoomboxVisualizationsLight.gif" width="70%"/>
  </picture>
</p>

Press `V` from the main Playlist Mode screen to enter full-screen **Visualizer Mode** (`PSBoombox` always starts in Playlist Mode on launch):

- **Active Playback Required**: A decoded audio track (`.mp3`, `.wav`, `.wma`, `.flac`, `.m4a`, `.aac`, `.mka`, `.weba`) must be actively playing to enter Visualizer Mode; if stopped or paused, the status bar prompts you to start playback first.
- **MIDI Protection**: Attempting to enter Visualizer Mode while playing a `.mid` / `.midi` track (or advancing to a MIDI track while in Visualizer Mode) displays a centered modal notice explaining that MIDI synthesis does not produce decodable PCM audio buffers.
- **Post-EQ Real-Time Visuals & Layout**: Taps live post-EQ audio from the streaming DSP pipeline across the full canvas (`Rows 1 .. Height - 2`), displaying the currently playing track name in the bottom-left and concise controls on the bottom row. Supports both 24-bit TrueColor and automatic xterm-256 color fallback.
- **5 Built-In Visualizations (`Tab`)**: Press `Tab` to cycle forward through the visualizers (wrapping cleanly from the last visualization back to the first; reverse `Shift+Tab` cycling is disabled):
  1. **Spectrum Analyzer** *(default)* — Logarithmic vertical FFT bars (`▁`–`█`) with TrueColor gradient and falling peak-hold caps.
  2. **Mirrored Spectrum** — Symmetrical top/bottom frequency bars radiating from the vertical midpoint.
  3. **Braille Oscilloscope** — High-resolution `2 × 4` Unicode Braille waveform plotter with bass-reactive gradients.
  4. **Radial Pulse** — Aspect-corrected concentric expanding rings and starburst field driven by live bass, mid, and treble energy.
  5. **Spectrogram Waterfall** — Scrolling time-frequency heat map rendered at 2× vertical resolution with paired half-blocks (`▀`).
- **Controls & Auto-Return**: Global media controls (`Space`, `N`, `P`, `S`, `+`, `-`, `M`, `R`, `H`, `Q`) remain active while Equalizer/Modal prompts (`E`, `G`, `W`) are disabled. Press `V` to return to Playlist Mode at any time, or stop playback (`S` / end of playlist) to return automatically. *(Visualizer Mode applies to Local Media Mode; pressing `V` in Podcast Mode opens Fullscreen Artwork & Show Notes, and `V` is disabled in Radio Mode.)*

---

### Customizing Color Themes (`T`)

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxThemesDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxThemesLight.png">
    <img alt="PSBoombox Themes" src="Docs/Images/PSBoomboxThemesLight.png" />
  </picture>
</p>

Press `T` from the main or Podcast screen to open the tabbed **Themes** selector modal, organizing 21 embedded palettes (20 [Gogh](https://github.com/Gogh-Co/Gogh) schemes plus `PSBoombox Default`) across **Dark** and **Light** tabs:

- **Dark Tab (`11`)**: `PSBoombox Default`, `Catppuccin Mocha`, `Dracula`, `Gruvbox Dark`, `Nord`, `One Dark`, `Tokyo Night`, `Solarized Dark`, `Everforest Dark`, `Rose Pine`, `Monokai Dark`.
- **Light Tab (`10`)**: `Catppuccin Latte`, `Gruvbox Light`, `Solarized Light`, `One Light`, `GitHub Light`, `Tokyo Night Light`, `Everforest Light`, `Rose Pine Dawn`, `Nord Light`, `Ayu Light`.
- **Live Preview & Cancel Rollback**: Cycling through themes (`Up` / `Down`) or switching tabs (`Left` / `Right`) immediately re-themes the entire UI background, foreground, panels, modal swatches, and visualizer palettes. Press `Enter` (or select `[ Apply ]`) to commit and save your selection to `config.json`, or press `Esc` (or `[ Cancel ]`) to revert to your previous theme.
- **Custom Gogh JSON Themes**: Launch with `Start-PSBoombox -Theme '.\my-theme.json'` using any standard Gogh-format JSON file (`background`, `foreground`, `cursor`, `color_01`–`color_16`).

---

### Options Menu (`3`)

Press `3` from Local Media Mode, Podcast Mode, or Radio Mode to open the tabbed **Options** modal with explicit **`[ Save ]`** and **`[ Cancel ]`** controls. Changes only persist to `config.json` when you select **Save** (pressing `Esc` or `Cancel` discards unsaved edits).

#### General Tab

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxOptionsGeneralDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxOptionsGeneralLight.png">
    <img alt="PSBoombox Options General" src="Docs/Images/PSBoomboxOptionsGeneralLight.png" />
  </picture>
</p>

- **Enable desktop notifications**: Turns desktop "Now Playing" notifications on or off (uses optional `BurntToast` on Windows, `osascript` on macOS, or `notify-send` on Linux; defaults to **off**).
- **Prompt before quitting**: Intercepts quit requests (`Q`, or `Esc` on the main/Podcast/Radio screens) with a confirmation dialog (defaults to **on**). Focusing defaults to **`[ Cancel ]`** to prevent accidental exits:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxQuitConfirmDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxQuitConfirmLight.png">
    <img alt="PSBoombox Quit Confirm" src="Docs/Images/PSBoomboxQuitConfirmLight.png" />
  </picture>
</p>

- **Show dotfiles in Directory Browser**: Displays hidden files and folders starting with a dot (`.` — defaults to **off**).

#### Podcasts Tab

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxOptionsPodcastsDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxOptionsPodcastsLight.png">
    <img alt="PSBoombox Options Podcasts" src="Docs/Images/PSBoomboxOptionsPodcastsLight.png" />
  </picture>
</p>

- **Refresh podcast feeds on program start**: When enabled, asynchronously refreshes all subscribed feeds in the background at launch and reports progress in the status footer (defaults to **off**).
- **Keep completed downloads (`0`–`99` days)**: Numeric dial controlling automatic cleanup of local downloaded episodes after completion—triggered when an episode finishes naturally or is manually marked played (`K`). Defaults to **`7` days**; setting **`0`** enables permanent retention. Active playing episodes are always skipped.
- **Podcast download directory**: Configures where complete episode downloads are saved (leave blank to reset to `%USERPROFILE%\Music\PSBoombox\Podcasts` on Windows or `~/Music/PSBoombox/Podcasts` on macOS/Linux; `~` expansion supported). If previously managed podcast files exist in the outgoing folder when changing paths, PSBoombox prompts you to either **Move Files** (relocating tracked podcast files and stopping active playback/downloads if needed) or **Leave Orphaned** (clearing references in `podcasts.json` while leaving the old files untouched on disk).

#### Radio Tab

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxOptionsRadioDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxOptionsRadioLight.png">
    <img alt="PSBoombox Options Radio" src="Docs/Images/PSBoomboxOptionsRadioLight.png" />
  </picture>
</p>

- **Allow LAN/VPN connections (`0.0.0.0`)**: Binds the built-in Radio server to all interfaces so devices on your LAN/VPN can tune in, or restricts binding to `127.0.0.1` localhost only (defaults to **off**).
- **Enable built-in Web Player (`/`)**: Serves an HTML/CSS/JS player page from the Radio server root (`http://<host>:<port>/`) alongside the audio stream (defaults to **on**).
- **Port (`1024`–`65535`)**: TCP port for the Radio HTTP/ICY stream and Web Player (default **`8000`**).
- **Bitrate (`96`, `128`, or `192` kbps)**: Live AAC-ADTS encoding bitrate (default **`128 kbps`**).
- **Max Listeners (`1`–`50`)**: Maximum concurrent HTTP stream clients (default **`5`**).
- **Mount**: HTTP mount path for the raw AAC-ADTS stream (default **`/stream`**).
- **Station ID**: Station name advertised in ICY headers (`icy-name`) and the Web Player (default **`PSBoombox Radio`**).
- *Note*: Saving modified Radio options while already On-Air preserves the active stream uninterrupted and flags a footer reminder to toggle the broadcast Off-Air/On-Air (`B`) when ready to apply the new listener settings.

> [!IMPORTANT]
> Ensure that your firewall ACLs (Windows Firewall, firewalld, ufw) contain allow rules for the TCP port you've selected here, otherwise the radio broadcasting feature won't work even if enabled in PSBoombox.

---

### Podcast Mode

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxPodcastModeDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxPodcastModeLight.png">
    <img alt="PSBoombox Podcast Mode" src="Docs/Images/PSBoomboxPodcastModeLight.png" />
  </picture>
</p>

PSBoombox includes a dedicated **Podcast Mode** (`2` cycles **Local Media → Podcast → Radio → Local Media**) backed by RSS/iTunes feeds, persisted in `podcasts.json` inside your configuration directory, with persistent cover art and pre-computed terminal graphics sidecars cached under `Podcasts/AlbumArtworkCache/` via the `Sixel` module (**Kitty Graphics Protocol** → **Sixel** → **24-bit / 256-color Half-Block ANSI**).

- **Video & Unsupported Audio Protection**: Feeds that contain only video (`video/*`, `.m4v`, `<podcast:medium>video</podcast:medium>`) or unsupported audio formats (e.g., Ogg Vorbis, Opus) are rejected during subscription; hybrid feeds automatically filter out unplayable items.
- **Stream vs. Download & Custom Download Folder**: Play episodes immediately via HTTP streaming (`Enter`), or download them completely (`D`, `↓` badge) to `%USERPROFILE%\Music\PSBoombox\Podcasts` on Windows or `~/Music/PSBoombox/Podcasts` on macOS/Linux (configurable via **`3` Options → Podcasts** and stored in `config.json` under `Podcasts.DownloadDirectory`). Changing the download directory prompts to **Move Files** (relocating previously managed downloads cleanly, stopping active playback/download if needed) or **Leave Orphaned** (clearing references and leaving existing files unmanaged on disk).
- **Startup Feed Refresh & Completed Download Retention**: Configure **`3` Options → Podcasts** to optionally refresh all subscribed feeds asynchronously in the background at launch (`RefreshOnStartup`, default `false`), and set how many days (`0–99`, default `7`, `0` = permanent retention) to keep local downloads after episodes finish or are manually marked played (`CompletedRetentionDays`).
- **Subscriptions & Episodes Panes**: Browse subscribed shows on the left (`Subscriptions`) with unplayed episode counts (`(N)`), and browse episodes on the right (`Episodes`) via a virtualized row list with status badges (`▶` playing, `↓` downloaded locally, `●` unplayed, `✓` played). Press **`L`** in Podcast Mode to sort subscribed shows alphabetically (**`A → Z`**) and persist the order to `podcasts.json`.
- **Subscribing & Searching (`A`)**: Press `A` to subscribe by direct RSS 2.0 feed URL or search keywords live via the iTunes Search API. PSBoombox rejects video-only feeds, and filters unsupported audio formats automatically.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxPodcastSubscribeDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxPodcastSubscribeLight.png">
    <img alt="PSBoombox Podcast Subscribe" src="Docs/Images/PSBoomboxPodcastSubscribeLight.png" />
  </picture>
</p>

- **Streaming & Full Downloads**: Press `Enter` on an episode to play its local download or stream directly over HTTP (auto-resuming saved playback positions). Press `D` to download an episode completely to your Podcast download directory (or cancel an active download), and press `Delete` / `X` to delete local downloads or unsubscribe from a show.
- **Fullscreen Artwork & Show Notes (`V`)**: Press `V` in Podcast Mode on a playing or selected episode to enter Fullscreen Artwork & Show Notes view. Cover art is converted via the **`Sixel`** module (**Kitty Graphics Protocol** → **Sixel** → **24-bit Half-Block ANSI**, automatically quantized when running in 256-color fallback) with disk sidecar caching, displayed alongside a five-line metadata block (Show, Episode, Author, Date, and color-coded `Source`—green for local downloads, yellow for HTTP streams), seek bar, and scrollable show notes.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxPodcastFullscreenDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxPodcastFullscreenLight.png">
    <img alt="PSBoombox Podcast Fullscreen" src="Docs/Images/PSBoomboxPodcastFullscreenLight.png" />
  </picture>
</p>

---

### Radio Mode

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxRadioModeDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxRadioModeLight.png">
    <img alt="PSBoombox Podcast Fullscreen" src="Docs/Images/PSBoomboxRadioModeLight.png" />
  </picture>
</p>

Press `2` from Podcast Mode (second step of the 3-way `Local Media → Podcast → Radio` cycle) to open **Radio Mode**:

- **Decoupled Playback & Background Broadcasting**: Radio Mode runs on its own isolated playlist, gain/mute controls, and 10-band equalizer—leaving your local music and podcast playback untouched. Once you go **On-Air (`B`)**, you can switch back to Local Media or Podcast Mode (`2`) while the broadcast keeps streaming in the background (indicated by **`[ON AIR: N]`** in the top panel header).
- **Icecast-Compatible AAC-ADTS HTTP Stream & Web Player**: Streams live AAC-ADTS audio (`96`, `128`, or `192` kbps) encoded natively via Media Foundation on Windows or `ffmpeg` on macOS/Linux at `http://<host>:<port><mount>` (default `/stream`), complete with `ICY` track metadata injection. When enabled, `http://<host>:<port>/` serves the built-in browser **Web Player**.
- **Broadcast Info & Embedded Radio Equalizer**: Load any `.m3u`, `.m3u8`, `.pls`, or `.wpl` playlist with **`O`** (defaults to `Repeat: All`), monitor live status, stream/web URLs, throughput, buffer fill, listener peaks, and connected clients in the scrollable **Broadcast Info** pane, and shape the broadcast output live using the embedded 10-band **Radio Equalizer** *(persisted under `RadioEqualizer` in `config.json`)*.
- *Note*: The standalone Equalizer (`E`) and Visualizer (`V`) modals are disabled inside Radio Mode because Radio Mode embeds its own live Equalizer.

---

## Desktop Notifications

PSBoombox supports cross-platform "Now Playing" desktop notifications using per-OS native mechanisms:

- **Windows**: Uses optional [**Burnt Toast**](https://github.com/Windos/BurntToast) (`v1.1.0`), dynamically discovered if already installed or loaded in your session (PSBoombox does not auto-download modules in the background).
- **macOS**: Uses built-in `/usr/bin/osascript` notifications (no additional packages required).
- **Linux**: Uses `notify-send` (`libnotify`) when present on `PATH`.

In PSBoombox, you can enable or disable desktop notifications inside the **Options** menu (`3` → **General** tab → `Enable desktop notifications` → **Save**). It defaults to **off** on first launch, and once saved, your preference is persisted in `config.json` and restored automatically on future runs. If notifications were previously saved as enabled while `BurntToast` (Windows) or `notify-send` (Linux) is missing, PSBoombox alerts you once on startup and lets you quit or continue with the setting turned off.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxOptionsGeneralDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxOptionsGeneralLight.png">
    <img alt="PSBoombox Options General" src="Docs/Images/PSBoomboxOptionsGeneralLight.png" />
  </picture>
</p>

With the feature turned **on**, a notification will appear **only when a song starts (or changes):**

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxNotificationDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxNotificationLight.png">
    <img alt="PSBoombox Notification" src="Docs/Images/PSBoomboxNotificationLight.png" />
  </picture>
</p>


A few notes on notification behavior:

- PSBoombox updates a single active notification (`Now Playing` with embedded Artist / Album / Track tags) instead of spawning notification spam for each song play.
- Spamming skip will not spawn multiple notifications, nor will it constantly update the single one. PSBoombox debounces rapid skips before updating.
- Stopping playback, clearing the playlist, or closing PSBoombox explicitly dismisses/clears active toast notifications on Windows so you don't have to close them yourself.

### Technical Note on Burnt Toast

Burnt Toast has been marked as archived by the original author. PSBoombox is tested against **`BurntToast` v1.1.0**, which is no longer a hard requirement in `PSBoombox.psd1` (`RequiredModules`) so cross-platform installations work cleanly without pulling Windows-only dependencies.

---

## Configuration

PSBoombox stores all persisted application settings in a single centralized `config.json` file (auto-created with default values on first launch if it does not already exist), alongside `podcasts.json` and `Podcasts/AlbumArtworkCache/`:

- **Windows**: `%APPDATA%\PSBoombox\config.json`
- **macOS & Linux**: `~/.config/PSBoombox/config.json`

`config.json` persists grouped sections for `General` (`PromptToQuit`, `ShowDotfiles`), `Notifications`, `Theme`, `Equalizer`, `RadioEqualizer`, `Podcasts`, and `Radio`:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxConfigurationDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxConfigurationLight.png">
    <img alt="PSBoombox Configuration" src="Docs/Images/PSBoomboxConfigurationLight.png" />
  </picture>
</p>

- **Legacy Migration *(Deprecated)*:** When launching without an existing `config.json`, PSBoombox automatically imports settings from any legacy `%APPDATA%\PSBoombox\theme.json` and `equalizer.json` files into `config.json` and removes the legacy files once migrated. This one-time migration path is deprecated and will be removed in a future release.
- **Malformed JSON Resilience:** If `config.json` (or an individual section/field) contains invalid JSON or unexpected types after a manual edit, PSBoombox falls back to in-memory defaults for the affected values without blocking startup or overwriting the file on load.

---

## Keyboard Shortcuts

*(Top-row number keys `1`, `2`, and `3` work uniformly across Windows, macOS, and Linux.)*

### Global Shortcuts (Main Screen)

| Key | Action |
| --- | --- |
| `1` | Open tabbed **Help** dialog (`Global`, `Playback`, `Pods`, `Viz`, `EQ`, `Themes`, `Radio`) |
| `2` | Cycle between **Local Media Mode**, **Podcast Mode**, and **Radio Mode** *(audio continues playing seamlessly)* |
| `3` | Open tabbed **Options** dialog (`General`, `Podcasts`, `Radio`) |
| `Tab` / `Shift+Tab` | Cycle focus pane (`Directory Browser` / `Subscriptions` ↔ `Playlist` / `Episodes` ↔ `Playback Controls`) |
| `Space` | Toggle Play / Pause *(when focused on a Playback Control button, activates that button)* |
| `N` / `P` | Play Next / Previous track or episode |
| `S` | Stop playback |
| `R` | Cycle Repeat mode (`Off` → `Playlist` (`Rpt:All`) → `Track` (`Rpt:One`)) |
| `H` | Toggle Shuffle (`Off` / `On`) |
| `+` / `-` | Increase / decrease volume by 5% |
| `M` | Toggle Mute |
| `E` | Open **Equalizer (10-Band ISO)** modal |
| `V` | Enter **Visualizer Mode** *(Main)* or **Fullscreen Artwork & Show Notes** *(Podcast Mode)* |
| `T` | Open **Themes** selector modal (`Dark` / `Light`) |
| `G` | Open **Go to Directory** modal *(Main Mode)* |
| `W` | Open **Save Playlist** modal *(Main Mode)* |
| `Q` / `Esc` | Quit PSBoombox *(shows confirmation prompt when `Prompt before quitting` is enabled)* |

### Directory Browser (`Tab` → Left Pane)

| Key | Action |
| --- | --- |
| `Up` / `Down` | Move selection up / down (wraps around) |
| `PageUp` / `PageDown` | Scroll one page up / down |
| `Home` / `End` | Jump to first / last entry |
| `Enter` | Open folder, load playlist file, or add & play audio track |
| `Backspace` | Navigate to parent directory |
| `A` | Add highlighted audio file, or all top-level supported audio files in a highlighted `[DIR]` entry, to playlist |

### Playlist Pane (`Tab` → Right Pane)

| Key | Action |
| --- | --- |
| `Up` / `Down` | Move selection up / down |
| `PageUp` / `PageDown` | Scroll one page up / down |
| `Home` / `End` | Jump to first / last track |
| `Enter` | Play selected track |
| `U` / `Shift+Up` | Move selected track up |
| `J` / `Shift+Down` | Move selected track down |
| `Delete` / `X` | Remove selected track from playlist |
| `C` | Clear entire playlist and stop playback |

### Playback Controls (`Tab` → Top Pane)

| Focus Row / Control | Key | Action |
| --- | --- | --- |
| Transport Row (`|◀` .. `VOL`) | `Left` / `Right` | Cycle focus across buttons and Volume control |
| Transport Buttons (`|◀` .. `Shf:*`) | `Up` | Move focus up to the Track Scrubber |
| Transport Buttons (`|◀` .. `Shf:*`) | `Enter` / `Space` | Activate focused button |
| Track Scrubber | `Left` / `Right` | Seek backward / forward by 5 seconds |
| Track Scrubber | `Down` | Move focus down to `[ ▶ ]` / `[ ‖ ]` |
| Volume Control (`VOL`) | `Up` / `Down` | Adjust volume by ±5% *(M mutes)* |

### Modal Dialogs (`Go to Directory` / `Save Playlist`)

| Key | Action |
| --- | --- |
| Printable characters | Insert text at cursor (up to 260 characters) |
| `Left` / `Right` / `Home` / `End` | Move text cursor within the input field |
| `Backspace` / `Delete` | Delete character before / at cursor |
| `Tab` / `Shift+Tab` | Cycle focus between Path Input, Confirm button, and `Cancel` |
| `Enter` | Submit modal (or invoke focused button) |
| `Esc` | Cancel modal and return to Main Screen |

### Options Modal (`3`)

| Key | Action |
| --- | --- |
| `Tab` / `Shift+Tab` / `Up` / `Down` | Move focus between Tab bar, option controls, `[ Save ]`, and `[ Cancel ]` |
| `Left` / `Right` | Switch between **General** / **Podcasts** / **Radio** tabs *(on Tab bar)*, adjust retention days *(on dial)*, move text cursor, or toggle `[ Save ]` / `[ Cancel ]` |
| `PageUp` / `PageDown` / `Home` / `End` | Step retention dial by ±10 days or jump to `0` (`Permanent`) / `99` |
| `Space` / `Enter` | Toggle checkbox, cycle bitrate, or activate focused `[ Save ]` / `[ Cancel ]` button |
| `3` / `Esc` | Cancel and discard unsaved changes *(pressing `3` while a text field is focused types `3`)* |

### Quit Confirmation (`Q`)

| Key | Action |
| --- | --- |
| `Y` | Confirm quit and exit PSBoombox |
| `N` / `Esc` | Cancel quit and return to the previous screen |
| `Left` / `Right` / `Tab` | Switch between `[ Quit ]` and `[ Cancel ]` *(defaults to `[ Cancel ]`)* |
| `Enter` / `Space` | Activate focused button |

### Equalizer Modal (`E`)

| Key | Action |
| --- | --- |
| `Tab` / `Shift+Tab` | Switch focus between Fader Bank (`Pre`, `31`–`16k`) and Top Control Buttons |
| `Left` / `Right` | Select slider band or navigate top buttons |
| `Up` / `Down` | Adjust focused slider by **±1 dB** (`-12 dB` to `+12 dB`) |
| `PageUp` / `PageDown` | Adjust focused slider by **±3 dB** |
| `Home` / `End` | Jump focused slider to `+12 dB` / `-12 dB` |
| `0` / `Delete` | Reset focused slider to `0 dB` |
| `T` | Toggle Equalizer On / Off *(persisted to `config.json`)* |
| `P` / `Shift+P` *(or `]` / `[`)* | Cycle forward / backward through built-in and custom user presets |
| `S` | Save current slider settings as a custom named preset *(Enter saves, Esc cancels name entry)* |
| `X` | Delete the currently active user preset *(built-in presets are protected)* |
| `F` | Reset all bands to `Flat` (`0 dB`) |
| `E` / `Esc` | Close Equalizer modal *(or select `[ Close ]`)* |

### Visualizer Mode (`V`)

| Key | Action |
| --- | --- |
| `Tab` | Advance forward to the next visualizer *(loops back to first after last; no reverse cycling)* |
| `V` | Exit Visualizer Mode and return to Playlist Mode |
| `Space` | Toggle Play / Pause |
| `N` / `P` | Play Next / Previous track |
| `S` | Stop playback and automatically return to Playlist Mode |
| `+` / `-` / `M` | Adjust volume ±5% or toggle Mute |
| `R` / `H` | Cycle Repeat mode / Toggle Shuffle |
| `Q` | Quit PSBoombox cleanly |

### Theme Selector Modal (`T`)

| Key | Action |
| --- | --- |
| `Left` / `Right` | Switch between **Dark** and **Light** tabs *(previews immediately)* |
| `Up` / `Down` (`PageUp`/`PageDown`/`Home`/`End`) | Browse themes in the active tab *(previews immediately across entire UI)* |
| `Tab` / `Shift+Tab` | Toggle focus between Tabs and Theme List |
| `Enter` | Apply selected theme and persist to `config.json` |
| `Esc` | Cancel selection and revert back to the active theme |

### Podcast Mode (`2`)

| Key | Action |
| --- | --- |
| `A` | Open **Subscribe / Search Podcast** modal *(enter direct RSS URL or search keywords via iTunes Search API)* |
| `3` | Open **Options** modal *(configure startup feed refresh, completed download retention, and download directory)* |
| `L` | Sort subscribed podcasts alphabetically (`A → Z`) *(persisted to `podcasts.json`)* |
| `Enter` | Play local download if present, otherwise stream episode over HTTP *(auto-resumes saved position)* |
| `D` | Download selected episode completely to the Podcast Download Directory *(or cancel active download)* |
| `Delete` / `X` | Unsubscribe selected show *(Subscriptions pane)* or delete local downloaded file *(Episodes pane)* |
| `F5` / `U` | Refresh selected feed *(or `Shift+F5` to refresh all feeds)* |
| `K` | Toggle episode **Played** (`✓`) / **Unplayed** (`●`) state |
| `[` / `]` | Seek backward **15s** / forward **30s** |
| `V` | Open **Fullscreen Artwork & Show Notes** view *(`Up`/`Down`/`PgUp`/`PgDn` scroll notes; `V`/`Esc` return)* |

### Radio Mode (`2` from Podcast Mode)

| Key | Action |
| --- | --- |
| `B` | Toggle **On-Air** / **Off-Air** broadcast |
| `O` | Load Radio playlist (`.m3u` / `.m3u8` / `.pls` / `.wpl`) |
| `Tab` / `Shift+Tab` | Cycle Controls, Broadcast Info, Playlist, and Embedded Radio Equalizer |
| `Space` / `N` / `P` / `S` | Play/Pause, Next, Previous, Stop *(Radio playlist)* |
| `R` / `H` / `+` / `-` / `M` | Repeat *(All default)*, Shuffle, Radio Gain / Mute |
| `Left` / `Right` | Navigate embedded Radio EQ bands (`Pre`..`16k`) and EQ buttons *(when EQ pane focused)* |
| `Up` / `Down` / `PgUp` / `PgDn` | Adjust focused Radio EQ band (`±1` / `±3 dB`); `0` / `Delete` resets band to `0 dB` |
| `3` | Open **Options** modal *(switch to **Radio** tab for port, bitrate, listeners, mount, station ID, LAN & Web Player)* |

*(Note: The standalone Equalizer `E` and Visualizer `V` modes are disabled in Radio Mode.)*
