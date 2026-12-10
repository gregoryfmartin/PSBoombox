# PSBoombox

<p align="center">
  <img alt="PSBoombox Icon" src="Docs/Images/PSBoomboxIcon512.png" />
</p>

## Version 3.0 "Boomcast" is Here!

<p align="center">
  <img alt="PSBoombox 3.0 Boomcast Banner" src="Docs/Images/PSBoomboxBoomcastBannerLowRes.png" />
</p>

Norman Osborne ~~has officially endorsed~~ *still* endorses PSBoombox.

<p align="center">
  <img alt="Norman Osborne endorses PSBoombox" src="Docs/Images/PSBoomboxThing.jpg" />
</p>

---

## WTH

PSBoombox lets you boom that box, all in the terminal. Inspired by [MOC](https://terminaltrove.com/moc/), [CMUS](https://cmus.github.io/), and Winamp (because we still gotta whip that llama's azz).

### Contents

- [Features & What's New in 3.0](#features--whats-new-in-30)
- [Requirements & Compatibility](#requirements--compatibility)
- [Installation & Launch](#installation--launch)
- [Navigation, Help & Global Shortcuts](#navigation-help--global-shortcuts)
- [The Modes](#the-three-modes)
  - [Local Media Mode](#1-local-media-mode)
  - [Podcast Mode](#2-podcast-mode-2)
  - [Radio Mode](#3-radio-mode-boomcast)
- [Shared Tools & Customization](#shared-tools--customization)
  - [10-Band Equalizer](#10-band-equalizer-e)
  - [Visualizer Mode](#visualizer-mode-v)
  - [Color Themes](#color-themes-t)
  - [Desktop Notifications](#desktop-notifications)
- [Options Menu & Configuration](#options-menu-3--configuration)

---

## Features & What's New in 3.0

- **`NEW` Radio Mode ("Boomcast")**: Built-in, one-button-to-broadcast Icecast-compatible AAC-ADTS HTTP streaming server supporting up to **50 concurrent listeners** and an integrated dark/light **Web Player** (`/`). Broadcasting your audio over the network is so easy it's practically illegal.
- **`NEW` Cross-Platform Support**: Runs on **Windows**, **macOS**, and **Linux**. Now you can rock out with Satya, apples, and penguins.
- **`NEW` 256-Color & ASCII Glyph Fallbacks**: Automatically falls back to xterm-256 colors on limited terminals and substitutes clean ASCII glyphs (`-Ascii` or auto-detected on headless Linux consoles).
- **`NEW` Wide-Character Support**: Proper display-width alignment and truncation for tracks with CJK, emoji, and non-English metadata.
- **`NEW` Seasonal Visualizers & Color Themes**: Adds 11 seasonal visualizers (Spring, Summer, Fall, and Christmas) and 8 seasonal dark/light themes, with opt-in toggles in the **Options → Visualizers** tab.
- **Audio & Playlist Playback**: Plays `.mp3`, `.wav`, `.wma`, `.flac`, `.m4a`, `.aac`, `.mka`, `.weba`, `.ogg`, `.oga`, `.opus`, and Windows MIDI with `.m3u`, `.m3u8`, `.pls`, and `.wpl` playlist save/load support.
- **10-Band Live Equalizer**: Tune preamp and 10 ISO bands (`-12 dB` to `+12 dB`) with 9 built-in presets and custom saved presets.
- **Post-EQ Visualizers**: Full-screen real-time visualizations (5 built-in defaults plus 11 optional seasonal scenes).
- **Podcast Subscriptions**: Subscribe by RSS/iTunes search, stream or download episodes, auto-resume playback position, and view fullscreen cover art + show notes.
- **Dark & Light Themes**: 29 built-in Gogh-based themes plus custom `.json` theme loading.
- **Desktop Notifications**: Optional opt-in "Now Playing" alerts across Windows, macOS, and Linux.

---

## Requirements & Compatibility

| Requirement | Specification |
| --- | --- |
| **Operating System** | Windows, macOS, and Linux *(see [Known Good Operating Systems](#known-good-operating-systems))*. |
| **PowerShell** | **PowerShell Core 7.0+** *(Windows PowerShell 5.1 is not supported)*. |
| **Terminals** | 24-bit TrueColor VT/ANSI terminals preferred; automatic **256-color fallback** and **headless ASCII glyph fallback** included. Tested with `Cascadia Mono`, `Consolas`, and `GeistMono Nerd Font` *(YMMV with other fonts)*. |
| **Terminal Size** | Minimum **80 × 24** cells. Responsive layout scales dynamically with buffer size. |
| **Audio Output** | Speakers. Your mouth isn't acceptable. *(Headless Linux without audio hardware can configure a PulseAudio Null Sink or run Radio Mode.)* |
| **Required Dependencies** | [`Sixel`](https://www.powershellgallery.com/packages/Sixel) (`v0.7.1`) for Fullscreen Podcast Artwork *(installed automatically via `Install-Module PSBoombox`)*; **`ffmpeg`** on **macOS** and **Linux** for audio decoding and Radio AAC-ADTS encoding *(not required on Windows)*. |
| **Optional Dependencies** | [`BurntToast`](https://github.com/Windos/BurntToast) (`v1.1.0`) for Windows notifications; [`terminal-notifier`](https://github.com/julienXX/terminal-notifier) (`brew install terminal-notifier`), terminal OSC, or `osascript` on macOS; `notify-send` (`libnotify`) on Linux desktop sessions. |

### Known Good Operating Systems

![Static Badge](https://img.shields.io/badge/Windows-10-green?style=flat)
![Static Badge](https://img.shields.io/badge/Windows-11-green?style=flat)
![Static Badge](https://img.shields.io/badge/macOS-27%20Golden%20Gate-green?style=flat)
![Static Badge](https://img.shields.io/badge/Linux-Fedora%2045%20GNOME-green?style=flat)
![Static Badge](https://img.shields.io/badge/Linux-Fedora%2045%20KDE-green?style=flat)
![Static Badge](https://img.shields.io/badge/Linux-Fedora%2045%20Headless-green?style=flat)
![Static Badge](https://img.shields.io/badge/Linux-Debian%2013%20GNOME-green?style=flat)
![Static Badge](https://img.shields.io/badge/Linux-Debian%2013%20KDE-green?style=flat)
![Static Badge](https://img.shields.io/badge/Linux-Debian%2013%20Headless-green?style=flat)

### Known Good Terminal Emulators

![Static Badge](https://img.shields.io/badge/xterm%20256-green?style=flat)
![Static Badge](https://img.shields.io/badge/GNOME%20Terminal-green?style=flat)
![Static Badge](https://img.shields.io/badge/Konsole-green?style=flat)
![Static Badge](https://img.shields.io/badge/Windows%20Terminal-green?style=flat)
![Static Badge](https://img.shields.io/badge/Kitty-green?style=flat)

---

## Installation & Launch

### Install & Import

PSBoombox is available on the PowerShell Gallery. Install, then import—installing `PSBoombox` automatically pulls in the required `Sixel` module:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxInstallationDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxInstallationLight.png">
    <img alt="PSBoombox Installation" src="Docs/Images/PSBoomboxInstallationLight.png" />
  </picture>
</p>

### Platform Prerequisites

Expand your operating system below for platform-specific audio and notification setup:

<details>
<summary><strong>Windows</strong> — Zero required external dependencies (optional <code>BurntToast</code> for notifications)</summary>

Windows uses native **Windows Media Foundation** for audio playback and AAC streaming, so no external codecs or binaries are required for the core formats (for `.ogg`, `.oga`, and `.opus`, Windows uses Microsoft **Web Media Extensions** from the Microsoft Store or optional `ffmpeg` on `PATH`). If you want desktop toast notifications, install `BurntToast` and import it into your PowerShell session before launching PSBoombox:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxBurntToastInstallationDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxBurntToastInstallationLight.png">
    <img alt="PSBoombox BurntToast Installation" src="Docs/Images/PSBoomboxBurntToastInstallationLight.png" />
  </picture>
</p>

</details>

<details>
<summary><strong>macOS (Homebrew)</strong> — Requires <code>ffmpeg</code>; optional <code>terminal-notifier</code> for notifications</summary>

Mac users need `ffmpeg` installed via [Homebrew](https://brew.sh/) alongside built-in **CoreAudio** (`AudioQueue`) output:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxMacFfmpegInstallationDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxMacFfmpegInstallationLight.png">
    <img alt="PSBoombox Mac FFmpeg Installation" src="Docs/Images/PSBoomboxMacFfmpegInstallationLight.png" />
  </picture>
</p>

For always-visible silent macOS notifications without configuring Apple Script Editor permissions, you can also install optional `terminal-notifier` (`brew install terminal-notifier`), or rely on PSBoombox's automatic terminal OSC fallback in **Kitty**, **Ghostty**, **WezTerm**, or **iTerm2**. See [Desktop Notifications](#desktop-notifications) for details.

</details>

<details>
<summary><strong>Linux — Debian / Ubuntu (<code>apt</code>)</strong> — Requires <code>ffmpeg</code>; optional <code>libnotify-bin</code></summary>

Debian and Ubuntu users need `ffmpeg` for decoding/streaming and `libnotify-bin` (`notify-send`) for desktop notifications *(not used on headless servers)*. Audio outputs via **PipeWire / PulseAudio** (`libpulse-simple.so.0` with `pw-cat` / `paplay` / `aplay` fallbacks):

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxDebianDepsInstallationDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxDebianDepsInstallationLight.png">
    <img alt="PSBoombox Debian Dependencies Installation" src="Docs/Images/PSBoomboxDebianDepsInstallationLight.png" />
  </picture>
</p>

</details>

<details>
<summary><strong>Linux — Fedora / RHEL (<code>dnf</code> / <code>yum</code>)</strong> — Requires <code>ffmpeg</code>; optional <code>libnotify</code></summary>

Fedora and RHEL-based users need `ffmpeg` for decoding/streaming and `libnotify` (`notify-send`) for desktop notifications *(not used on headless servers)*. Audio outputs via **PipeWire / PulseAudio**:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxRhelDepsInstallationDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxRhelDepsInstallationLight.png">
    <img alt="PSBoombox RHEL Dependencies Installation" src="Docs/Images/PSBoomboxRhelDepsInstallationLight.png" />
  </picture>
</p>

</details>

<details>
<summary><strong>Linux — Headless</strong> — PulseAudio Null Sink &amp; automatic ASCII glyph fallback</summary>

Depending on VM or headless server audio hardware availability, you may need a PulseAudio Null Sink for local playback pipelines, while PSBoombox automatically detects minimal consoles (`TERM=linux`, `vt100`, `dumb`, or non-UTF-8 locales) and enables ASCII glyph fallback:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxLinuxHeadlessNullSinkDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxLinuxHeadlessNullSinkLight.png">
    <img alt="PSBoombox Linux Headless Null Sink Setup" src="Docs/Images/PSBoomboxLinuxHeadlessNullSinkLight.png" />
  </picture>
</p>

</details>

### Launching PSBoombox (`Start-PSBoombox`)

Launch from any PowerShell session by running `Start-PSBoombox`. When launched with no arguments, PSBoombox opens the current working directory and auto-queues any supported audio files found there.

| Parameter | Type | Default | Description |
| --- | --- | --- | --- |
| `-Path` | `[String]` | Current Working Directory | Starting folder shown in the Directory Browser (supports relative, rooted, and `~` home paths). |
| `-Playlist` | `[String]` | Empty (`''`) | Loads a `.m3u`, `.m3u8`, `.pls`, or `.wpl` playlist on startup (`~` expansion supported). |
| `-Theme` | `[String]` | Persisted / `'PSBoombox Default'` | Built-in theme name (e.g. `'Catppuccin Latte'`, `'Dracula'`, `'Nord'`) or path to a custom Gogh `.json` theme file. |
| `-Ascii` | `[Switch]` | Auto-detected | Forces ASCII-only UI glyphs (`+\|-\|/\\#*`) for minimal or headless terminals. |

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxInvocationDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxInvocationLight.png">
    <img alt="PSBoombox Invocation Examples" src="Docs/Images/PSBoomboxInvocationLight.png" />
  </picture>
</p>

### Supported Formats

#### Audio Formats

Pure-C# binary metadata readers extract track tags (`Title`, `Artist`, `Album`) across all ten native audio containers on Windows, macOS, and Linux:

| Extension | Format | Notes |
| --- | --- | --- |
| `.mp3` | MPEG Audio Layer III | |
| `.wav` | RIFF WAVE PCM *(8/16/24/32-bit, up to 7.1 ch)* | |
| `.wma` | Windows Media Audio | |
| `.flac` | Free Lossless Audio Codec | |
| `.m4a`, `.aac` | MPEG-4 Audio (AAC / ALAC) & ADTS AAC | |
| `.mka`, `.weba` | Matroska / WebM Audio | |
| `.ogg`, `.oga` | Ogg Vorbis / Ogg Audio | Native on macOS/Linux via `ffmpeg`; Windows uses Web Media Extensions or optional `ffmpeg` on `PATH` |
| `.opus` | Ogg Opus | Native on macOS/Linux via `ffmpeg`; Windows uses Web Media Extensions or optional `ffmpeg` on `PATH` |
| `.mid`, `.midi` | Standard MIDI | Windows only; bypasses Equalizer and Visualizer Mode |

#### Playlist Formats

`.m3u` · `.m3u8` *(UTF-8)* · `.pls` · `.wpl` *(Windows Media Player XML)*

---

## Navigation, Help & Global Shortcuts

Top-row number keys **`1`**, **`2`**, and **`3`** work consistently across **Windows, macOS, and Linux**:
- Press **`1`** anywhere to open the tabbed **Help** dialog (`Global`, `Playback`, `Pods`, `Viz`, `EQ`, `Themes`, `Radio`). Use `Left` / `Right` to switch tabs and `Up` / `Down` to scroll.
- Press **`2`** to cycle between the three primary screens while audio continues playing smoothly: **Local Media Mode → Podcast Mode → Radio Mode → Local Media Mode**.
- Press **`3`** to open the tabbed **Options** dialog (`General`, `Podcasts`, `Radio`, `Visualizers`).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxHelpDialogDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxHelpDialogLight.png">
    <img alt="PSBoombox Help Dialog" src="Docs/Images/PSBoomboxHelpDialogLight.png" />
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxHelpNavigationDark.gif" width="70%">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxHelpNavigationLight.gif" width="70%">
    <img alt="PSBoombox Help Navigation" src="Docs/Images/PSBoomboxHelpNavigationLight.gif" width="70%" />
  </picture>
</p>

### Global Shortcuts

| Key | Action |
| --- | --- |
| `1` | Open tabbed **Help** dialog |
| `2` | Cycle mode: **Local Media → Podcast → Radio** *(audio continues uninterrupted)* |
| `3` | Open tabbed **Options** dialog (`General`, `Podcasts`, `Radio`, `Visualizers`) |
| `Tab` / `Shift+Tab` | Cycle active pane focus *(varies per mode)* |
| `Space` | Toggle Play / Pause *(or activate focused transport button)* |
| `N` / `P` | Play Next / Previous track or episode |
| `S` | Stop playback |
| `R` | Cycle Repeat mode (`Off` → `Playlist` (`Rpt:All`) → `Track` (`Rpt:One`)) |
| `H` | Toggle Shuffle (`Off` / `On`) |
| `+` / `-` | Increase / decrease volume by 5% |
| `M` | Toggle Mute |
| `E` | Open **Equalizer (10-Band ISO)** modal *(Local Media & Podcast modes)* |
| `V` | Open **Visualizer Mode** *(Local Media)* or **Fullscreen Artwork & Show Notes** *(Podcast Mode)* |
| `T` | Open **Themes** selector modal (`Dark` / `Light`) |
| `G` / `W` | Open **Go to Directory** (`G`) / **Save Playlist** (`W`) modal *(Local Media Mode)* |
| `Q` / `Esc` | Quit PSBoombox *(opens confirmation dialog when enabled)* |

### Quit Confirmation (`Q`)

When **Prompt before quitting** is enabled (default **on**), pressing `Q` (or `Esc` on primary screens) opens a confirmation modal defaulting focus to `[ Cancel ]`:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxQuitConfirmDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxQuitConfirmLight.png">
    <img alt="PSBoombox Quit Confirmation Dialog" src="Docs/Images/PSBoomboxQuitConfirmLight.png" />
  </picture>
</p>

| Key | Action |
| --- | --- |
| `Y` | Confirm quit and exit PSBoombox |
| `N` / `Esc` | Cancel quit and return to the previous screen |
| `Left` / `Right` / `Tab` | Switch between `[ Quit ]` and `[ Cancel ]` |
| `Enter` / `Space` | Activate focused button |

---

## The Modes

### Local Media Mode

Local Media Mode is the default landing screen when PSBoombox starts:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxLocalMediaDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxLocalMediaLight.png">
    <img alt="PSBoombox Local Media Mode" src="Docs/Images/PSBoomboxLocalMediaLight.png" />
  </picture>
</p>

The screen is divided into four regions:
1. **Playback Controls (Top Panel)**: Shows the active track title, `[ON AIR: N]` badge while Radio Mode streams in the background, EQ badge (`[EQ:Off]` / `[EQ:<Preset>]`), playback state (`[STOPPED]`, `[LOADING]`, `[PLAYING]`, `[PAUSED]`, `[ERROR]`), activity indicator, seekable `HH:MM:SS` progress bar, transport buttons (`|◀`, `▶`/`‖`, `■`, `▶|`, `Rpt:*`, `Shf:*`), and volume/mute bar (`VOL`/`MUT`).
2. **Directory Browser (Bottom-Left Panel)**: Shows `Dir: <path> (<count>)` with color-coded entries: `.. (Parent Directory)` *(orange)*, `[DIR] <Folder>` *(cyan)*, `≡ <Playlist>` *(purple)*, and `♪ <Audio File>` *(white, or green `▶` when playing)*.
3. **Playlist (Bottom-Right Panel)**: Shows the loaded/saved playlist name, track count, track numbers, and the green `▶` active marker.
4. **Status Footer (Bottom Row)**: Displays action confirmations and error messages.

#### Directory Browser (`Tab` → Left Pane)

Navigate folders, queue individual songs or entire folders, load playlists locally, or send a playlist straight to **Radio Mode** with `B`:

| Key | Action |
| --- | --- |
| `Up` / `Down` | Move selection up / down (wraps around) |
| `PageUp` / `PageDown` | Scroll one page up / down |
| `Home` / `End` | Jump to first / last entry |
| `Enter` | Open folder, load playlist into Playlist pane, or add & play audio track |
| `Backspace` | Navigate to parent directory |
| `A` | Append highlighted audio file (or all top-level audio files in a `[DIR]`) to Playlist |
| `B` | Open highlighted playlist file directly in **Radio Mode** *(switches immediately)* |

#### Playlist Pane (`Tab` → Right Pane)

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

#### Playback Controls, Seeking & Volume (`Tab` → Top Pane)

You can use global playback shortcuts (`Space`, `N`, `P`, `R`, `H`, `+`, `-`, `M`) from anywhere, or `Tab` to the top **PSBoombox** panel for interactive transport buttons, 5-second track scrubbing, and volume control. On Windows, if MCI per-alias volume is unavailable for a format, PSBoombox falls back to wave output volume and restores your original system level cleanly on exit.

| Focus Row / Control | Key | Action |
| --- | --- | --- |
| Transport Row (`\|◀` .. `VOL`) | `Left` / `Right` | Cycle focus across transport buttons and `VOL` |
| Transport Buttons (`\|◀` .. `Shf:*`) | `Up` | Move focus up to the Track Scrubber |
| Transport Buttons (`\|◀` .. `Shf:*`) | `Enter` / `Space` | Activate focused button |
| Track Scrubber | `Left` / `Right` | Seek backward / forward in **5-second** steps |
| Track Scrubber | `Down` | Return focus down to `[ ▶ ]` / `[ ‖ ]` |
| Volume Control (`VOL`) | `Up` / `Down` | Adjust volume by ±5% *(green ≤ 80%, amber > 80%, red when muted via `M`)* |

#### Jumping to a Directory (`G`) & Saving Playlists (`W`)

- **Go to Directory (`G`)**: Opens a centered path prompt supporting absolute, relative, or `~` home paths (up to 260 characters) with inline validation.
- **Save Playlist (`W`)**: Pre-fills your active playlist path (or `<CurrentDir>/playlist.m3u8`), saves `.m3u`, `.m3u8`, `.pls`, or `.wpl` files, and refreshes the Directory Browser immediately.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxDirJumpDark.gif" width="70%">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxDirJumpLight.gif" width="70%">
    <img alt="PSBoombox Go to Directory Modal" src="Docs/Images/PSBoomboxDirJumpLight.gif" width="70%" />
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxPlaylistSaveDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxPlaylistSaveLight.png">
    <img alt="PSBoombox Save Playlist Modal" src="Docs/Images/PSBoomboxPlaylistSaveLight.png" />
  </picture>
</p>

| Key *(Path Input Modals `G` / `W`)* | Action |
| --- | --- |
| Printable characters | Insert text at cursor (up to 260 characters) |
| `Left` / `Right` / `Home` / `End` | Move cursor within path field |
| `Backspace` / `Delete` | Delete character before / at cursor |
| `Tab` / `Shift+Tab` | Cycle focus between Path Input, Confirm button, and `Cancel` |
| `Enter` | Submit modal (or invoke focused button) |
| `Esc` | Cancel and close modal |

---

### Podcast Mode

Press `2` from Local Media Mode to enter **Podcast Mode**, backed by RSS 2.0 feeds and live iTunes keyword search (`podcasts.json` in your configuration directory).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxPodcastModeDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxPodcastModeLight.png">
    <img alt="PSBoombox Podcast Mode" src="Docs/Images/PSBoomboxPodcastModeLight.png" />
  </picture>
</p>

- **Subscriptions & Episodes**: Browse subscribed shows on the left (`(N)` unplayed badge) and episodes on the right (`▶` playing, `↓` downloaded locally, `●` unplayed, `✓` played). Press **`L`** to sort shows alphabetically (`A → Z`) and persist the order.
- **Subscribe & Search (`A`)**: Enter any RSS feed URL or search keywords via the iTunes Search API. Video-only feeds (`video/*`, `.m4v`, `<podcast:medium>video</podcast:medium>`) and unsupported formats (e.g., Speex, AIFF, AMR) are rejected/filtered automatically.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxPodcastSubscribeDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxPodcastSubscribeLight.png">
    <img alt="PSBoombox Podcast Subscribe Modal" src="Docs/Images/PSBoomboxPodcastSubscribeLight.png" />
  </picture>
</p>

- **Stream or Download (`Enter` / `D`)**: Play local downloads or stream directly over HTTP with automatic resume from your saved position. Configure download directory, startup feed refresh, and retention cleanup under [Options → Podcasts](#podcasts-tab).
- **Fullscreen Artwork & Show Notes (`V`)**: Renders cached episode/show cover art via the `Sixel` module (**Kitty Graphics Protocol → Sixel → 24-bit / 256-color Half-Block ANSI**, cached under `Podcasts/AlbumArtworkCache/`) alongside episode metadata, seek bar, and scrollable show notes.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxPodcastFullscreenDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxPodcastFullscreenLight.png">
    <img alt="PSBoombox Fullscreen Podcast Artwork and Notes" src="Docs/Images/PSBoomboxPodcastFullscreenLight.png" />
  </picture>
</p>

#### Podcast Mode Shortcuts

| Key | Action |
| --- | --- |
| `A` | Open **Subscribe / Search Podcast** modal (RSS URL or iTunes search) |
| `L` | Sort subscribed shows alphabetically (`A → Z`) |
| `Enter` | Play local download or stream episode over HTTP *(auto-resumes saved position)* |
| `D` | Download selected episode *(or cancel active download)* |
| `Delete` / `X` | Unsubscribe show *(Subscriptions pane)* or delete local download *(Episodes pane)* |
| `F5` / `U` | Refresh selected feed *(or `Shift+F5` to refresh all feeds)* |
| `K` | Toggle episode **Played** (`✓`) / **Unplayed** (`●`) |
| `[` / `]` | Seek backward **15s** / forward **30s** |
| `V` | Open **Fullscreen Artwork & Show Notes** *(`Up`/`Down`/`PgUp`/`PgDn` scroll notes; `V`/`Esc` close)* |

---

### Radio Mode

Press `2` from Podcast Mode (or **`B`** on any playlist file in the Directory Browser) to open **Radio Mode**:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxRadioModeDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxRadioModeLight.png">
    <img alt="PSBoombox Radio Mode" src="Docs/Images/PSBoomboxRadioModeLight.png" />
  </picture>
</p>

- **Decoupled Background Broadcasting (`B`)**: Radio Mode maintains its own isolated playlist (`Repeat: All` by default), gain/mute control, and 10-band equalizer—leaving local playback and podcasts completely untouched. Once **On-Air**, you can press `2` to return to Local Media or Podcast Mode while the stream keeps broadcasting (shown by **`[ON AIR: N]`** in the top panel).
- **Filtered Playlist File Picker (`O`)**: Press `O` in Radio Mode to browse directories from CWD with a filtered picker displaying only folders and valid `.m3u` / `.m3u8` / `.pls` / `.wpl` playlists, or send one directly with `B` from the Local Media Directory Browser.
- **Icecast AAC-ADTS Stream & Built-In Web Player (`/`)**: Encodes live `96` / `128` / `192 kbps` AAC-ADTS audio via Media Foundation (Windows) or `ffmpeg` (macOS/Linux), serving up to **50 concurrent async listeners** at `http://<host>:<port><mount>` (default `/stream`) with `ICY` track metadata. When enabled, `http://<host>:<port>/` serves the built-in browser **Web Player** complete with a header dark/light theme toggle.
- **Broadcast Info & Embedded Radio EQ**: Inspect live stream/web URLs, throughput, buffer fill, peak/active listener counts, and connected clients in **Broadcast Info**, and shape stream audio in real time with the embedded **Radio Equalizer** *(persisted under `RadioEqualizer` in `config.json`)*. Configure port, bind interface, bitrate, mount, station ID, and max listeners in [Options → Radio](#radio-tab).

Listeners can either use an app on their computer or mobile device to open the stream URL or the web interface for a nice visual radio:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxRadioWebInterfaceDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxRadioWebInterfaceLight.png">
    <img alt="PSBoombox Radio Mode" src="Docs/Images/PSBoomboxRadioWebInterfaceLight.png" />
  </picture>
</p>

> [!IMPORTANT]
> Ensure that your firewall ACLs (**Windows Defender Firewall**, `firewalld`, or `ufw`) allow inbound TCP traffic on your configured Radio port (`8000` by default) when broadcasting to LAN/VPN listeners.

#### Radio Mode Shortcuts

| Key | Action |
| --- | --- |
| `B` | Toggle **On-Air** / **Off-Air** broadcast |
| `O` | Open filtered **Radio Playlist Picker** (`.m3u` / `.m3u8` / `.pls` / `.wpl`) |
| `Tab` / `Shift+Tab` | Cycle focus across Radio Controls, Broadcast Info, Playlist, and Embedded Radio EQ |
| `Space` / `N` / `P` / `S` | Play/Pause, Next, Previous, Stop on the Radio playlist |
| `R` / `H` / `+` / `-` / `M` | Cycle Repeat, Toggle Shuffle, adjust Radio Gain ±5% / Mute |
| `Left` / `Right` | Select Radio EQ band (`Pre`, `31`–`16k`) or EQ buttons *(when Radio EQ focused)* |
| `Up` / `Down` / `PgUp` / `PgDn` | Adjust focused Radio EQ band (`±1` / `±3 dB`); `0` / `Delete` resets band to `0 dB` |

*(Note: The standalone Equalizer `E` and Visualizer `V` modals are disabled in Radio Mode because Radio Mode embeds its own live Equalizer.)*

---

## Shared Tools & Customization

### 10-Band Equalizer

Press `E` from Local Media Mode or Podcast Mode to open the live **Equalizer (10-Band ISO)** modal while audio plays smoothly:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxEqualizerDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxEqualizerLight.png">
    <img alt="PSBoombox 10-Band Equalizer" src="Docs/Images/PSBoomboxEqualizerLight.png" />
  </picture>
</p>

- **Preamp & 10 ISO Bands (`Pre`, `31 Hz` – `16 kHz`)**: Adjust `-12 dB` to `+12 dB` in real time (`Custom` profile activates automatically on manual slider changes).
- **9 Built-In Presets + Custom Saved Presets**: Cycle `Flat`, `Bass Boost`, `Rock`, `Pop`, `Jazz`, `Classical`, `Vocal`, `Electronic`, `Treble Boost`, and any user-named presets persisted in `config.json`.

| Key | Action |
| --- | --- |
| `Tab` / `Shift+Tab` | Switch focus between Fader Bank and Top Control Buttons |
| `Left` / `Right` | Select slider band or navigate top control buttons |
| `Up` / `Down` | Adjust focused slider by **±1 dB** (`-12 dB` to `+12 dB`) |
| `PageUp` / `PageDown` | Adjust focused slider by **±3 dB** |
| `Home` / `End` | Jump focused slider to `+12 dB` / `-12 dB` |
| `0` / `Delete` | Reset focused slider to `0 dB` |
| `T` | Toggle Equalizer On / Off *(persisted to `config.json`)* |
| `P` / `Shift+P` *(or `]` / `[`)* | Cycle forward / backward through built-in and custom presets |
| `S` | Save current curve as a custom named preset *(`Enter` saves, `Esc` cancels)* |
| `X` | Delete the active custom user preset *(built-in presets are protected)* |
| `F` | Reset all bands to `Flat` (`0 dB`) |
| `E` / `Esc` | Close Equalizer modal *(or activate `[ Close ]`)* |

---

### Visualizer Mode

Press `V` during active decoded playback in Local Media Mode to launch 60 FPS full-screen **Visualizer Mode** *(requires non-MIDI decoded PCM audio; MIDI tracks show a centered protection notice)*:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxVisualizationsDark.gif" width="70%">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxVisualizationsLight.gif" width="70%">
    <img alt="PSBoombox Real-Time Visualizers" src="Docs/Images/PSBoomboxVisualizationsLight.gif" width="70%" />
  </picture>
</p>

- **Post-EQ Real-Time DSP**: Taps live post-EQ spectrum, waveform, and energy metrics with automatic 256-color and ASCII fallbacks.
- **5 Built-In Default Visualizers** *(always enabled)*:
  1. **Spectrum Analyzer** — Logarithmic vertical FFT bars (`▁`–`█`) with falling peak-hold caps.
  2. **Mirrored Spectrum** — Symmetrical top/bottom frequency bars radiating from center.
  3. **Braille Oscilloscope** — `2 × 4` Unicode Braille waveform plotter.
  4. **Radial Pulse** — Aspect-corrected concentric expanding rings and starbursts.
  5. **Spectrogram Waterfall** — Scrolling time-frequency heat map at 2× vertical resolution (`▀`).
- **11 Optional Seasonal Visualizers** *(all disabled by default; toggle each season on/off under [Options → Visualizers](#visualizers-tab))*:
  - **Spring**: **Spring Meadow** *(wildflower plain with treble-driven blowing petals & bass wind gusts)*, **Flower Garden** *(picket fence & dancing hero blooms)*.
  - **Summer**: **Beach Volleyball** *(early-sunset coastal rally silhouettes)*, **Ocean Waves** *(top-down waves washing ashore past a blue-and-yellow sandal)*.
  - **Fall**: **Autumn Path** *(autumn forest trail with falling leaves)*, **Autumn Bike Ride** *(late-afternoon suburban street with children riding bikes & drifting leaves)*.
  - **Christmas**: **Christmas Tree**, **Winter Cabin**, **Cozy Fireplace**, **Rudolph**, and **Santa's Sleigh**.

| Key *(Visualizer Mode)* | Action |
| --- | --- |
| `Tab` | Advance forward to the next enabled visualizer *(loops back to start; `Shift+Tab` disabled)* |
| `V` | Exit Visualizer Mode and return to Playlist Mode |
| `Space` / `N` / `P` / `S` | Play/Pause, Next, Previous, Stop *(stopping auto-returns to Playlist Mode)* |
| `+` / `-` / `M` / `R` / `H` | Volume ±5%, Mute, Repeat, Shuffle |
| `Q` | Quit PSBoombox *(respects quit confirmation prompt if enabled)* |

---

### Color Themes

Press `T` in Local Media Mode or Podcast Mode to open the tabbed **Themes** selector containing **29 embedded themes** (**15 Dark** and **14 Light**) with instant live preview and cancel rollback:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxThemesDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxThemesLight.png">
    <img alt="PSBoombox Themes Modal" src="Docs/Images/PSBoomboxThemesLight.png" />
  </picture>
</p>

- **Dark Tab (`15`)**: `PSBoombox Default`, `Catppuccin Mocha`, `Dracula`, `Gruvbox Dark`, `Nord`, `One Dark`, `Tokyo Night`, `Solarized Dark`, `Everforest Dark`, `Rose Pine`, `Monokai Dark`, `Christmas Night`, `Spring Night`, `Summer Night`, `Fall Night`.
- **Light Tab (`14`)**: `Catppuccin Latte`, `Gruvbox Light`, `Solarized Light`, `One Light`, `GitHub Light`, `Tokyo Night Light`, `Everforest Light`, `Rose Pine Dawn`, `Nord Light`, `Ayu Light`, `Christmas Day`, `Spring Day`, `Summer Day`, `Fall Day`.
- **Custom Gogh JSON**: Pass `-Theme '.\my-theme.json'` to `Start-PSBoombox` with any standard Gogh JSON palette (`background`, `foreground`, `cursor`, `color_01`–`color_16`).

| Key *(Themes Modal)* | Action |
| --- | --- |
| `Left` / `Right` | Switch between **Dark** and **Light** tabs *(previews immediately)* |
| `Up` / `Down` (`PgUp`/`PgDn`/`Home`/`End`) | Highlight themes *(live-previews entire UI & visualizers)* |
| `Tab` / `Shift+Tab` | Toggle focus between Tabs and Theme List |
| `Enter` | Apply selected theme and save to `config.json` |
| `Esc` | Cancel selection and revert to active theme |

---

### Desktop Notifications

PSBoombox supports optional, opt-in **"Now Playing"** desktop notifications when tracks start or change (off by default; enable in [Options → General](#general-tab)):

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxNotificationDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxNotificationLight.png">
    <img alt="PSBoombox Desktop Notification" src="Docs/Images/PSBoomboxNotificationLight.png" />
  </picture>
</p>

- **Windows**: Dynamically discovers optional [**Burnt Toast**](https://github.com/Windos/BurntToast) (`v1.1.0`) if installed or imported *(tested against `v1.1.0`; archived upstream and omitted from `RequiredModules` so cross-platform installs remain lightweight)*.
- **macOS**: Uses an automatic 3-tier priority chain:
  1. **`terminal-notifier`** (`brew install terminal-notifier`) — highest priority; displays silent native banners even when focused and clears notifications on stop/quit without requiring Script Editor permissions.
  2. **Terminal OSC escapes** — silent `OSC 99` (`s=c2lsZW50`) on Kitty, `OSC 777` on Ghostty & WezTerm, and `OSC 9` on iTerm2 (all ST-terminated with `\e\\`, zero `BEL` characters, displayed when the terminal is unfocused).
  3. **`/usr/bin/osascript`** — fallback when neither is available *(requires Script Editor notification permission in macOS System Settings)*.
- **Linux**: Uses `notify-send` (`libnotify`) when available in graphical desktop sessions.
- **Behavior**: Coalesces rapid track skips via debouncing so notification banners aren't spammed, updates in place where supported, and explicitly clears active notifications on stop, clear, or exit on Windows and macOS (`terminal-notifier`). If enabled in `config.json` while the required OS backend (`BurntToast` on Windows or `notify-send` on Linux) is missing, PSBoombox alerts you once at startup.

---

## Options Menu & Configuration

### Options Menu

Press `3` from Local Media, Podcast, or Radio Mode to open the tabbed **Options** dialog. Edits only write to `config.json` when you choose **`[ Save ]`** (`Esc` or `[ Cancel ]` discards changes).

#### General Tab

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxOptionsGeneralDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxOptionsGeneralLight.png">
    <img alt="PSBoombox Options General Tab" src="Docs/Images/PSBoomboxOptionsGeneralLight.png" />
  </picture>
</p>

- **Enable desktop notifications**: Opt-in "Now Playing" alerts *(defaults to **off**)*.
- **Prompt before quitting**: Ask before closing PSBoombox *(defaults to **on**)*.
- **Show dotfiles in Directory Browser**: Display hidden `.` files and folders *(defaults to **off**)*.

#### Podcasts Tab

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxOptionsPodcastsDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxOptionsPodcastsLight.png">
    <img alt="PSBoombox Options Podcasts Tab" src="Docs/Images/PSBoomboxOptionsPodcastsLight.png" />
  </picture>
</p>

- **Refresh podcast feeds on program start**: Asynchronously refresh all subscriptions in the background at launch *(defaults to **off**)*.
- **Keep completed downloads (`0`–`99` days)**: Auto-delete local downloads after episodes finish or are marked played (`0` keeps permanently; default **`7` days**). Active playing files are always preserved.
- **Podcast download directory**: Blank defaults to `%USERPROFILE%\Music\PSBoombox\Podcasts` (Windows) or `~/Music/PSBoombox/Podcasts` (macOS/Linux; `~` supported). When previously managed episodes exist, PSBoombox prompts to **Move Files** or **Leave Orphaned**.

#### Radio Tab

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxOptionsRadioDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxOptionsRadioLight.png">
    <img alt="PSBoombox Options Radio Tab" src="Docs/Images/PSBoomboxOptionsRadioLight.png" />
  </picture>
</p>

- **Allow LAN/VPN connections (`0.0.0.0`)**: Binds all interfaces for network listeners, or restricts to `127.0.0.1` localhost *(defaults to **off**)*.
- **Enable built-in Web Player (`/`)**: Serves the browser player page alongside the audio stream *(defaults to **on**)*.
- **Port (`1024`–`65535`)**: Stream & Web Player TCP port *(default **`8000`**)*.
- **Bitrate (`96`, `128`, `192 kbps`)**: Live AAC-ADTS encoding bitrate *(default **`128 kbps`**)*.
- **Max Listeners (`1`–`50`)**: Concurrent stream limit *(default **`5`**)*.
- **Mount / Station ID**: Stream endpoint *(default **`/stream`**)* and ICY station name *(default **`PSBoombox Radio`**)*.
- *Note*: Saving changes while On-Air keeps the current broadcast running and reminds you to toggle Off-Air/On-Air (`B`) when ready to apply new server settings.

#### Visualizers Tab

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxOptionsVisualizerDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxOptionsVisualizerLight.png">
    <img alt="PSBoombox Options Radio Tab" src="Docs/Images/PSBoomboxOptionsVisualizerLight.png" />
  </picture>
</p>

- Toggle **Spring**, **Summer**, **Fall**, and **Christmas** seasonal visualizer sets into or out of `Tab` rotation in Visualizer Mode *(all 4 seasonal checkboxes default to **off**; the 5 built-in visualizers always stay enabled)*.

#### Options Modal Shortcuts

| Key | Action |
| --- | --- |
| `Tab` / `Shift+Tab` / `Up` / `Down` | Move focus across Tab bar, controls, `[ Save ]`, and `[ Cancel ]` |
| `Left` / `Right` | Switch tabs (`General`, `Podcasts`, `Radio`, `Visualizers`), adjust retention/listener dial, move cursor, or switch `[ Save ]`/`[ Cancel ]` |
| `PageUp` / `PageDown` / `Home` / `End` | Step dial by ±10 or jump to min/max (`0` = `Permanent` / `99`, or `1` / `50`) |
| `Space` / `Enter` | Toggle checkbox, cycle bitrate, or activate `[ Save ]` / `[ Cancel ]` |
| `3` / `Esc` | Cancel and discard edits *(`3` inserts `'3'` when focused inside a text box)* |

---

### Configuration (`config.json`)

PSBoombox stores all settings centrally in `config.json` *(auto-created on first launch)* alongside `podcasts.json` and `Podcasts/AlbumArtworkCache/`:

- **Windows**: `%APPDATA%\PSBoombox\config.json`
- **macOS & Linux**: `~/.config/PSBoombox/config.json`

`config.json` organizes grouped sections for `General`, `Notifications`, `Theme`, `Equalizer`, `RadioEqualizer`, `Podcasts`, `Radio`, and `Visualizers`:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/Images/PSBoomboxConfigurationDark.png">
    <source media="(prefers-color-scheme: light)" srcset="Docs/Images/PSBoomboxConfigurationLight.png">
    <img alt="PSBoombox Configuration File" src="Docs/Images/PSBoomboxConfigurationLight.png" />
  </picture>
</p>

- **Legacy Migration *(Deprecated)***: On Windows without an existing `config.json`, PSBoombox migrates legacy `%APPDATA%\PSBoombox\theme.json` and `equalizer.json` files automatically and deletes the old files once migrated *(deprecated; slated for removal in a future release)*.
- **Malformed JSON Resilience**: Invalid JSON or unexpected field types fall back cleanly to safe defaults without blocking startup or overwriting your file on load.

---

## Call to Arms

Given that the potential install footprint is much larger now with Linux compatibility, if you don't see a distro compatibility or terminal emulator badge at the [top](#known-good-operating-systems), let me know what to test and I'll test it. I'm only going to test for the distros and terminals that I would regularly use, which isn't everything.
