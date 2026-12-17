# Omarchy Vibez

Apple Music from [`vibez`](https://github.com/simonepelosi/vibez), seamlessly integrated into the Omarchy status bar.

**Omarchy Vibez** is a native Omarchy shell plugin that reads the MPRIS player exported by [`vibez`](https://github.com/simonepelosi/vibez). It provides a theme-aware bar widget with now-playing metadata, album art, interactive seekable progress bar, and media transport controls, while keeping the full `vibez` TUI accessible in a persistent terminal session.

[![Version](https://img.shields.io/badge/version-0.3.0-blue.svg)](CHANGELOG.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Omarchy Plugin](https://img.shields.io/badge/omarchy-plugin-6366f1.svg)](https://omarchy.org)

![Omarchy Vibez Preview](preview.png)

![Omarchy Vibez panel](assets/panel.png)

![vibez TUI running in tmux](assets/vibez-tui.png)

---

## ✨ Features

- 🎵 **Now-Playing Status**: Displays track title, artist, album, and live playback status in the Omarchy bar.
- 📊 **Animated Equalizer Icon**: Dynamic pulsing equalizer bars in the status bar while playing.
- 🔀 **Shuffle & Repeat Modes**: One-click toggles for Shuffle (`On`/`Off`) and Repeat (`None`/`Playlist`/`Track`).
- 📜 **Synced Lyrics Viewer**: Expandable lyrics view powered by LRCLIB with real-time autoscrolling and click-to-seek.
- 🔔 **Track Change Notifications**: Native Omarchy OSD toast notifications whenever songs change.
- 🖼️ **Album Art & Metadata**: Clean popup with album cover preview, title, artist, and album name.
- ⏱️ **Seekable Progress Bar**: Interactive time slider with elapsed and total duration timestamps (`mm:ss`).
- ⏯️ **Transport Controls**: Previous, Play/Pause, Next, Shuffle, Repeat, Lyrics, and Open TUI buttons.
- 🔄 **Mouse Wheel Track Switching**: Scroll on the bar icon to skip forward or backward between tracks.
- ⚡ **IPC Support**: Full CLI and keybind control via `omarchy ipc io.github.jeffcortez23.vibez <action>`.
- 🪟 **Persistent Supervisor**: Runs `vibez` in a managed `tmux` session with persistent logs (`~/.local/state/vibez/vibez.log`) and auto-recovery.
- 🎨 **Adaptive Omarchy Theming**: Automatically matches your active Omarchy theme colors and typography.
- ⚙️ **Configurable**: In-bar label, animated icon toggle, toast toggle, click actions, scroll actions, and idle hiding.

---

## 📋 Requirements

1. **Omarchy Linux** (v4+) with the Quickshell-based shell.
2. [`vibez`](https://github.com/simonepelosi/vibez) installed and authenticated on your system.
3. `tmux` (recommended for persistent background playback).
4. Any supported terminal emulator: `ghostty`, `alacritty`, `kitty`, `foot`, or `xdg-terminal-exec`.
5. Nerd Font support on your system.

### Quick Setup

Check your system prerequisites:

```bash
./scripts/check-prereqs.sh
```

Install `tmux` and your preferred terminal (`ghostty`, `alacritty`, `kitty`, or `foot`) using your package manager.

Install `vibez` following the official [vibez installation instructions](https://github.com/simonepelosi/vibez).

*Note: Launch `vibez` in your terminal once and complete the initial Apple Music login before using the bar controls.*

---

## 🚀 Installation

### From GitHub

```bash
# Add the plugin and enable it
omarchy plugin add https://github.com/JeffCortez23/omarchy-vibez.git --enable

# Place it on the center section of your bar (or left / right)
omarchy bar move io.github.jeffcortez23.vibez --section center
```

### From Local Checkout

```bash
omarchy plugin add /path/to/omarchy-vibez --enable
omarchy bar move io.github.jeffcortez23.vibez --section center
```

If the plugin is already installed but you want to place or re-enable it:

```bash
omarchy plugin enable io.github.jeffcortez23.vibez --section center
omarchy bar put io.github.jeffcortez23.vibez --section center
```

---

## 🎮 Usage & Controls

### Mouse Controls
- **Left click**: Opens the popup panel (or toggles play/pause if configured).
- **Middle / Right click**: Toggles play/pause.
- **Mouse scroll (wheel up/down)**: Skips to Next / Previous track.

### Keyboard Controls (Inside Popup Panel)
- `Space`: Toggle play/pause.
- `n`: Next track.
- `p`: Previous track.
- `s`: Toggle Shuffle mode (`On` / `Off`).
- `r`: Cycle Repeat mode (`None` -> `Playlist` -> `Track`).
- `y` or `l`: Toggle Lyrics viewer.
- `o`: Open `vibez` TUI in terminal.
- `Left` / `Right` arrow: Seek backward / forward.
- `Esc`: Close the popup panel.

### IPC & Keybindings
You can trigger plugin actions from custom scripts, shortcuts, or your window manager:

| Command | Action |
| :--- | :--- |
| `quickshell -p /usr/share/omarchy/shell ipc call io.github.jeffcortez23.vibez toggle` | Open / close the popup panel |
| `quickshell -p /usr/share/omarchy/shell ipc call io.github.jeffcortez23.vibez playpause` | Toggle play / pause |
| `quickshell -p /usr/share/omarchy/shell ipc call io.github.jeffcortez23.vibez next` | Next track |
| `quickshell -p /usr/share/omarchy/shell ipc call io.github.jeffcortez23.vibez previous` | Previous track |
| `quickshell -p /usr/share/omarchy/shell ipc call io.github.jeffcortez23.vibez shuffle` | Toggle shuffle mode |
| `quickshell -p /usr/share/omarchy/shell ipc call io.github.jeffcortez23.vibez repeat` | Cycle repeat mode |
| `quickshell -p /usr/share/omarchy/shell ipc call io.github.jeffcortez23.vibez lyrics` | Toggle lyrics view |
| `quickshell -p /usr/share/omarchy/shell ipc call io.github.jeffcortez23.vibez launch` | Open / attach to `vibez` TUI |
| `quickshell -p /usr/share/omarchy/shell ipc call io.github.jeffcortez23.vibez status` | Output playback state (`playing`, `paused`, `stopped`) |
| `quickshell -p /usr/share/omarchy/shell ipc call io.github.jeffcortez23.vibez track` | Output current track title and artist |

---

## ⚙️ Configuration

You can customize the widget behavior in `~/.config/omarchy/shell.json` or via `omarchy bar set`:

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `showTitle` | `boolean` | `true` | Show track title in tooltip and panel |
| `showArtist` | `boolean` | `true` | Show artist in tooltip and panel |
| `showLabelOnBar` | `boolean` | `false` | Display track title & artist directly on the status bar |
| `maxLabelWidth` | `number` | `180` | Maximum pixel width for in-bar text label |
| `animatedIcon` | `boolean` | `true` | Show animated equalizer bars when playing |
| `notifyOnTrackChange` | `boolean` | `true` | Show toast notification when track changes |
| `hideWhenClosed` | `boolean` | `false` | Hide widget when `vibez` is not running |
| `leftClick` | `string` | `"Open panel"` | Left click action (`"Open panel"` or `"Play/pause"`) |
| `scrollAction` | `string` | `"Previous/next track"` | Scroll action (`"Previous/next track"` or `"Disabled"`) |

### Configuration Examples

```bash
# Show track label directly on the status bar:
omarchy bar set io.github.jeffcortez23.vibez showLabelOnBar true --json

# Set left-click to immediately toggle play/pause:
omarchy bar set io.github.jeffcortez23.vibez leftClick '"Play/pause"' --json

# Hide the widget when vibez is not playing:
omarchy bar set io.github.jeffcortez23.vibez hideWhenClosed true --json
```

---

## 🔁 Persistent Playback & Architecture

`vibez` runs audio playback and its MPRIS D-Bus service inside its terminal process. To guarantee playback never terminates when closing your terminal emulator window, this plugin runs `vibez` inside an isolated user systemd session managing a persistent `tmux` session:

```bash
# Attach to the running session from any terminal:
tmux -L omarchy-vibez attach-session -t vibez

# Or launch it directly from the widget or IPC:
quickshell -p /usr/share/omarchy/shell ipc call io.github.jeffcortez23.vibez launch
```

- **Dedicated `tmux` Socket**: Runs on its own isolated socket (`-L omarchy-vibez`) so it never collides with or terminates sessions on your default `tmux` server.
- **Systemd Session Isolation**: The background session is launched via `systemd-run --user --unit=omarchy-vibez-session`. Closing terminal windows (Ghostty, Alacritty, Kitty, Foot) only detaches from the session without killing the process tree or stopping music.
- **Supervisor & Auto-Recovery**: The `scripts/vibez-supervisor.sh` process runs `vibez` with automatic recovery on unexpected exits while logging output cleanly to `~/.local/state/vibez/vibez.log`.
- **Exiting**: To completely exit `vibez`, press `:q` inside the TUI or stop the background session:
  ```bash
  systemctl --user stop omarchy-vibez-session
  # or
  tmux -L omarchy-vibez kill-session -t vibez
  ```

---

## 🔄 Updating

```bash
omarchy plugin update io.github.jeffcortez23.vibez
omarchy restart shell
```

---

## 🗑️ Removal & Uninstallation

To remove the plugin from your Omarchy setup:

```bash
# 1. Disable the widget from the bar
omarchy plugin disable io.github.jeffcortez23.vibez

# 2. Remove the plugin
omarchy plugin remove io.github.jeffcortez23.vibez --yes

# 3. Reload shell
omarchy restart shell
```

Removing the plugin deletes its checkout from `~/.config/omarchy/plugins/` and removes its widget placement from your bar configuration. No background services, temporary files, or credentials remain on disk.

---

## 🛠️ Troubleshooting

- **Widget says "vibez is not running"**: Start `vibez` in your terminal and begin playback once. The plugin attaches as soon as the MPRIS player becomes active.
- **Check MPRIS status**:
  ```bash
  busctl --user list | grep -i vibez
  ```
- **Check active tmux session**:
  ```bash
  tmux -L omarchy-vibez ls
  tmux -L omarchy-vibez attach -t vibez
  ```
- **Reload shell plugins cache**:
  ```bash
  omarchy-shell shell rescanPlugins
  omarchy restart shell
  ```

---

## 📄 License & Changelog
 
- Full release notes and version history: [CHANGELOG.md](CHANGELOG.md).
- Distributed under the [MIT License](LICENSE). Copyright (c) 2026 Jeff Cortez.
