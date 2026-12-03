# PSBoombox

<p align="center">
  <img src="Docs/Images/PSBoomboxIcon512.png" />
</p>

## Version 2.0 "Boompod" is Here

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

- Plays audio files. Woooooo. Supported formats listed below.
- 10-band equalizer with a few baked in presets and the ability to create your own.
- A fancy little Visualizer Mode. Because what the hell.
- Directory browsing with an in-memory playlist. Also supports common playlist formats (listed below).
- Responsive layout. Will resize with the buffer window/pane. If the buffer drops below certain dimensions, you'll be smacked in your face.
- Dark and light color themes for your eyelids to enjoy.
- [Burnt Toast](https://github.com/Windos/BurntToast) integration for "Now Playing" updates.
- **Podcast Mode** (`F2`) with RSS + iTunes search/subscriptions, alphabetical sorting (`L`), complete offline downloads, and **Fullscreen Artwork & Show Notes** (`V`).
- Centralized **Options Menu** (`F3`) with configurable Windows notifications, quit confirmation prompt, startup background feed refresh, and automatic completed episode cleanup.

---

## System & Software Requirements

| Requirement | Specification |
| --- | --- |
| **Operating System** | **Windows 10 / Windows 11** - Plans to look at Mac and Linux are forthcoming. |
| **PowerShell** | **PowerShell Core 7.0+** Windows PowerShell 5.1 is not supported and likely won't be due to impending deprecation by Microsoft. |
| **Terminal Emulator** | VT/ANSI terminal with **24-bit TrueColor** and **Unicode** glyph support. Tested with `Cascadia Code`, `Consolas`, and `GeistMono Nerd Font` fonts. RMV with other fonts; I can't test everything. |
| **Terminal Size** | Minimum **80 × 24** cells. Layout scales with your buffer size. |
| **Audio Output** | Speakers. Your mouth isn't acceptable. |
| **Dependencies** | Required: [`BurntToast`](https://github.com/Windos/BurntToast) (`v1.1.0`) for Windows Toast Notifications and [`Sixel`](https://www.powershellgallery.com/packages/Sixel) (`v0.7.1`) for Fullscreen Podcast Album Artwork rendering *(installed automatically via `Install-Module PSBoombox`)*. |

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

---

## Invocation

Starting PSBoombox is really simple: `Start-PSBoombox`. There are several options you can apply to modify the startup behavior:

### Options

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `-Path` | `[String]` | Current Working Directory | Optional starting directory displayed in the Directory Browser pane (relative or rooted paths supported). If omitted, PSBoombox will use the current directory you started it from. |
| `-Playlist` | `[String]` | Empty (`''`) | Optional path to a `.m3u`, `.m3u8`, `.pls`, or `.wpl` playlist file to load on startup. If omitted, PSBoombox will use a default, empty, in-memory playlist. |
| `-Theme` | `[String]` | Persisted / `'PSBoombox Default'` | Optional built-in theme name (e.g. `'Catppuccin Latte'`, `'Dracula'`, `'Nord'`) or path to a custom Gogh-format `.json` color scheme file. |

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
| `.mid`, `.midi` | Standard MIDI | Doesn't support EQ and Visualizer Mode |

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

1. **Playback Controls (Top Panel)**: Displays the active track title, compact equalizer badge (`[EQ:Off]` or `[EQ:<Preset>]`), state badge (`[STOPPED]`, `[LOADING]`, `[PLAYING]`, `[PAUSED]`, `[ERROR]`), animated activity indicator, seekable track progress bar (`HH:MM:SS`), common controls (`|◀`, `▶`/`‖`, `■`, `▶|`, `Rpt:Off|All|One`, `Shf:Off|On`), and volume/mute indicator (`VOL`/`MUT`).
2. **Directory Browser (Bottom-Left Panel)**: Shows the current path and media file count in the title bar (`Dir: <path> (<count>)`), color-coded by entry type:
   - `.. (Parent Directory)` *(orange)*
   - `[DIR] <Folder>` *(cyan)*
   - `≡ <Playlist>` *(purple)*
   - `♪ <Audio File>` *(white; turns green with `▶` when playing, highlighted with a theme accent background when selected)*
3. **Playlist (Bottom-Right Panel)**: Shows the active playlist name (when loaded/saved) and track count, track numbering and a green `▶` marker on the active track.
4. **Status Footer (Bottom Row)**: Displays the latest action status or error message on the bottom row.

### Help Menu

A Help dialog that provides all available keyboard shortcuts for each mode is available by pressing the `F1` key.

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
- **Volume Control**: Move focus to `VOL` and press `Up` / `Down` to adjust volume in **5%** increments or toggle mute (`MUT`). The bar renders green up to 80%, amber above 80%, and red when muted. If MCI per-alias volume commands are unavailable for a given format, `PSBoombox` falls back to Windows wave output volume and restores your original system wave level cleanly on exit.

Alternatively, there are global keys you can press to perform these funcions without needing to navigate to the control panel:

- `N` - Skip to the next track.
- `P` - Skip to the previous track.
- `Space` - Pause/Resume current track.
- `R` - Cycle repeat mode.
- `H` - Toggle shuffle mode.
- `+` - Increase volume by 5%.
- `-` - Decrease volume by 5%.

A full list of keyboard shortcuts can be found in the Help menu by pressing the `F1` key.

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

- Type or edit any absolute or relative directory path (up to 260 characters with horizontal scrolling).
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

- Pre-fills the path using your active playlist's source path or `<CurrentDir>\playlist.m3u8`.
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

- **On/Off Toggle (`T` or `[ EQ: On/Off ]`)**: Enables or disables equalization in real time and immediately updates the top panel badge (`[EQ:<Preset>]` or `[EQ:Off]`). Your enabled/disabled state is persisted in `%APPDATA%\PSBoombox\config.json` and restored automatically on the next launch.
- **Preamp & 10 ISO Bands (`Pre`, `31 Hz` – `16 kHz`)**: Use `Left` / `Right` to move across `Pre` and all 10 frequency bands, then adjust values from **`-12 dB` to `+12 dB` in `1 dB` steps** (`Up` / `Down`, `PageUp` / `PageDown` for ±3 dB, `Home` / `End` for ±12 dB, or `0` to zero the selected slider). All changes take effect live during playback and automatically switch the active profile to `Custom`.
- **9 Baked-In Presets (`P` / `Shift+P` or `[ < Preset > ]`)**: Cycle through `Flat`, `Bass Boost`, `Rock`, `Pop`, `Jazz`, `Classical`, `Vocal`, `Electronic`, and `Treble Boost`, plus any saved user presets. Press `F` to quickly reset all bands back to `Flat`.
- **Custom Named User Presets (`S` / `X`)**: Press `S` (or select `[ Save ]`) to name and store your current fader curve in `%APPDATA%\PSBoombox\config.json`. All saved custom presets are automatically reloaded on startup alongside your active preset and On/Off setting. Press `X` (or select `[ Del ]`) to remove the active custom user preset.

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
- **Post-EQ Real-Time Visuals & Layout**: Taps live post-EQ audio from the streaming DSP pipeline across the full canvas (`Rows 1 .. Height - 2`), displaying the currently playing track name in the bottom-left and concise controls on the bottom row.
- **5 Built-In Visualizations (`Tab`)**: Press `Tab` to cycle forward through the visualizers (wrapping cleanly from the last visualization back to the first; reverse `Shift+Tab` cycling is disabled):
  1. **Spectrum Analyzer** *(default)* — Logarithmic vertical FFT bars (`▁`–`█`) with TrueColor gradient and falling peak-hold caps.
  2. **Mirrored Spectrum** — Symmetrical top/bottom frequency bars radiating from the vertical midpoint.
  3. **Braille Oscilloscope** — High-resolution `2 × 4` Unicode Braille waveform plotter with bass-reactive gradients.
  4. **Radial Pulse** — Aspect-corrected concentric expanding rings and starburst field driven by live bass, mid, and treble energy.
  5. **Spectrogram Waterfall** — Scrolling time-frequency heat map rendered at 2× vertical resolution with paired half-blocks (`▀`).
- **Controls & Auto-Return**: Global media controls (`Space`, `N`, `P`, `S`, `+`, `-`, `M`, `R`, `H`, `Q`) remain active while Equalizer/Modal prompts (`E`, `G`, `W`) are disabled. Press `V` to return to Playlist Mode at any time, or stop playback (`S` / end of playlist) to return automatically. *(Visualizer Mode applies to Local Media Mode; pressing `V` in Podcast Mode opens Fullscreen Artwork & Show Notes instead.)*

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
- **Live Preview & Cancel Rollback**: Cycling through themes (`Up` / `Down`) or switching tabs (`Left` / `Right`) immediately re-themes the entire UI background, foreground, panels, modal swatches, and visualizer palettes. Press `Enter` (or select `[ Apply ]`) to commit and save your selection to `%APPDATA%\PSBoombox\config.json`, or press `Esc` (or `[ Cancel ]`) to revert to your previous theme.
- **Custom Gogh JSON Themes**: Launch with `Start-PSBoombox -Theme '.\my-theme.json'` using any standard Gogh-format JSON file (`background`, `foreground`, `cursor`, `color_01`–`color_16`).

---

### Options Menu (`F3`)

Press `F3` from either Local Media Mode or Podcast Mode to open the tabbed **Options** modal with explicit **`[ Save ]`** and **`[ Cancel ]`** controls. Changes only persist to `%APPDATA%\PSBoombox\config.json` when you select **Save** (pressing `Esc` or `Cancel` discards unsaved edits).

#### General Tab

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxOptionsGeneralDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxOptionsGeneralLight.png">
    <img alt="PSBoombox Options General" src="Docs/Images/PSBoomboxOptionsGeneralLight.png" />
  </picture>
</p>

- **Enable BurntToast desktop notifications**: Turns Windows "Now Playing" toast notifications on or off (defaults to **off**).
- **Prompt before quitting**: Intercepts quit requests (`Q`, or `Esc` on the main/Podcast screens) with a confirmation dialog (defaults to **on**). Focusing defaults to **`[ Cancel ]`** to prevent accidental exits:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxQuitConfirmDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxQuitConfirmLight.png">
    <img alt="PSBoombox Quit Confirm" src="Docs/Images/PSBoomboxQuitConfirmLight.png" />
  </picture>
</p>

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
- **Podcast download directory**: Configures where complete episode downloads are saved (leave blank to reset to `%USERPROFILE%\Music\PSBoombox\Podcasts`). If previously managed podcast files exist in the outgoing folder when changing paths, PSBoombox prompts you to either **Move Files** (relocating tracked podcast files and stopping active playback/downloads if needed) or **Leave Orphaned** (clearing references in `podcasts.json` while leaving the old files untouched on disk).

---

### Podcast Mode (`F2`)

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxPodcastModeDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxPodcastModeLight.png">
    <img alt="PSBoombox Podcast Mode" src="Docs/Images/PSBoomboxPodcastModeLight.png" />
  </picture>
</p>

PSBoombox includes a dedicated **Podcast Mode** (`F2`) backed by RSS/iTunes feeds, persisted in `%APPDATA%\PSBoombox\podcasts.json`, with persistent cover art and pre-computed terminal graphics sidecars cached under `%APPDATA%\PSBoombox\Podcasts\AlbumArtworkCache\` via the `Sixel` module (**Kitty Graphics Protocol** → **Sixel** → **24-bit Half-Block ANSI**).

- **Video & Unsupported Audio Protection**: Feeds that contain only video (`video/*`, `.m4v`, `<podcast:medium>video</podcast:medium>`) or unsupported audio formats (e.g., Ogg Vorbis, Opus) are rejected during subscription; hybrid feeds automatically filter out unplayable items.
- **Stream vs. Download & Custom Download Folder**: Play episodes immediately via HTTP streaming (`Enter`), or download them completely (`D`, `↓` badge) to `%USERPROFILE%\Music\PSBoombox\Podcasts` (configurable via **`F3` Options → Podcasts** and stored in `config.json` under `Podcasts.DownloadDirectory`). Changing the download directory prompts to **Move Files** (relocating previously managed downloads cleanly, stopping active playback/download if needed) or **Leave Orphaned** (clearing references and leaving existing files unmanaged on disk).
- **Startup Feed Refresh & Completed Download Retention**: Configure **`F3` Options → Podcasts** to optionally refresh all subscribed feeds asynchronously in the background at launch (`RefreshOnStartup`, default `false`), and set how many days (`0–99`, default `7`, `0` = permanent retention) to keep local downloads after episodes finish or are manually marked played (`CompletedRetentionDays`).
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
- **Fullscreen Artwork & Show Notes (`V`)**: Press `V` in Podcast Mode on a playing or selected episode to enter Fullscreen Artwork & Show Notes view. Cover art is converted via the **`Sixel`** module (**Kitty Graphics Protocol** → **Sixel** → **24-bit Half-Block ANSI**) with disk sidecar caching, displayed alongside a five-line metadata block (Show, Episode, Author, Date, and color-coded `Source`—green for local downloads, yellow for HTTP streams), seek bar, and scrollable show notes.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxPodcastFullscreenDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxPodcastFullscreenLight.png">
    <img alt="PSBoombox Podcast Fullscreen" src="Docs/Images/PSBoomboxPodcastFullscreenLight.png" />
  </picture>
</p>

---

## Burnt Toast Notifications

PSBoombox offers [Burnt Toast](https://github.com/Windos/BurntToast) notification support. Because `BurntToast` (`v1.1.0`) is a hard dependency, installing PSBoombox from the Gallery pulls it in automatically.

In PSBoombox, you can enable or disable desktop notifications inside the **Options** menu (`F3` → **General** tab → `Enable BurntToast desktop notifications` → **Save**). It defaults to **off** on first launch, and once saved, your preference is persisted in `%APPDATA%\PSBoombox\config.json` and restored automatically on future runs (provided `BurntToast` is imported in the session).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxOptionsGeneralDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxOptionsGeneralLight.png">
    <img alt="PSBoombox Options General" src="Docs/Images/PSBoomboxOptionsGeneralLight.png" />
  </picture>
</p>

With the feature turned **on**, a notification will appear in the Notification Center **only when a song starts (or changes):**

<p align="center">
  <picture>
    <source media="(prefers-color-scheme:dark") srcset="Docs/Images/PSBoomboxNotificationDark.png">
    <source media="(prefers-color-scheme:light") srcset="Docs/Images/PSBoomboxNotificationLight.png">
    <img alt="PSBoombox Notification" src="Docs/Images/PSBoomboxNotificationLight.png" />
  </picture>
</p>


A few notes on Burnt Toast functionality:

- PSBoombox only uses a single notification source, so multiple notifications won't spam for each song play. It just updates the one.
- Spamming skip will not spawn multiple notifications, nor will it constantly update the single one. PSBoombox will wait a bit before updating the notification.
- Stopping playback, clearing the playlist, or closing PSBoombox explicitly removes the active notification from the Notification Center so you don't have to go close it yourself.

### Technical Note on Burnt Toast

Burnt Toast has been marked as archived by the original author. PSBoombox is tested and version-locked against **`BurntToast` v1.1.0** via `RequiredModules` in `PSBoombox.psd1`.

---

## Configuration

PSBoombox stores all persisted application settings in a single centralized file at `%APPDATA%\PSBoombox\config.json` (auto-created with default values on first launch if it does not already exist).

The configuration is organized into grouped sections:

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

### Global Shortcuts (Main Screen)

| Key | Action |
| --- | --- |
| `F1` | Open tabbed **Help** dialog (`Global`, `Playback`, `Pods`, `Viz`, `EQ`, `Themes`) |
| `F2` | Toggle between Local Media Mode and **Podcast Mode** *(audio continues playing seamlessly)* |
| `F3` | Open tabbed **Options** dialog (`General`: BurntToast notifications & prompt before quitting / `Podcasts`: startup refresh, completed retention, download folder) |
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

### Options Modal (`F3`)

| Key | Action |
| --- | --- |
| `Tab` / `Shift+Tab` / `Up` / `Down` | Move focus between Tab bar, option controls, `[ Save ]`, and `[ Cancel ]` |
| `Left` / `Right` | Switch between **General** / **Podcasts** tabs *(on Tab bar)*, adjust retention days *(on dial)*, move text cursor, or toggle `[ Save ]` / `[ Cancel ]` |
| `PageUp` / `PageDown` / `Home` / `End` | Step retention dial by ±10 days or jump to `0` (`Permanent`) / `99` |
| `Space` / `Enter` | Toggle checkbox or activate focused `[ Save ]` / `[ Cancel ]` button |
| `F3` / `Esc` | Cancel and discard unsaved changes |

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
| `T` | Toggle Equalizer On / Off *(persisted to `%APPDATA%\PSBoombox\config.json`)* |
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
| `Enter` | Apply selected theme and persist to `%APPDATA%\PSBoombox\config.json` |
| `Esc` | Cancel selection and revert back to the active theme |

### Podcast Mode (`F2`)

| Key | Action |
| --- | --- |
| `A` | Open **Subscribe / Search Podcast** modal *(enter direct RSS URL or search keywords via iTunes Search API)* |
| `F3` | Open **Options** modal *(configure startup feed refresh, completed download retention, and download directory)* |
| `L` | Sort subscribed podcasts alphabetically (`A → Z`) *(persisted to `podcasts.json`)* |
| `Enter` | Play local download if present, otherwise stream episode over HTTP *(auto-resumes saved position)* |
| `D` | Download selected episode completely to the Podcast Download Directory *(or cancel active download)* |
| `Delete` / `X` | Unsubscribe selected show *(Subscriptions pane)* or delete local downloaded file *(Episodes pane)* |
| `F5` / `U` | Refresh selected feed *(or `Shift+F5` to refresh all feeds)* |
| `K` | Toggle episode **Played** (`✓`) / **Unplayed** (`●`) state |
| `[` / `]` | Seek backward **15s** / forward **30s** |
| `V` | Open **Fullscreen Artwork & Show Notes** view *(`Up`/`Down`/`PgUp`/`PgDn` scroll notes; `V`/`Esc` return)* |
