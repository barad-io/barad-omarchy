# Barad for Omarchy

Monitor and drive your [Barad](https://barad.io) cloud coding-agent sessions directly from the Omarchy bar (Omarchy 4.5 / 4.6+) — persistent cloud Linux VMs (4 vCPU, 8 GiB RAM, 160 GiB disk, <5s wake, $0/hr while asleep) running unmodified Claude Code, Codex, Antigravity, Grok, GitHub Copilot, OpenCode, and Muse Code. New accounts include $10 in early-adopter credits at [barad.io](https://barad.io).

![Barad for Omarchy demo](preview.gif)

## Features

- **Live bar indicator** — Crisp vector Barad monolith mark that adapts to dark, light, vertical, and transparent bars, with an active count badge when agents are running or waiting for sign-in.
- **Native themed popup panel** — Groups sessions into `NEEDS YOU`, `RUNNING`, and `RESTING` (`SIGN-IN`, `ERROR`, `UNREAD`, `RUNNING`, `WAKING`, `IDLE`, `SAVING`, `ASLEEP`) with real harness marks, project, model, context usage, and credits balance.
- **One-click / keyboard actions** — Attach to any session's TUI (`barad <id>`), open an interactive VM shell (`barad shell`), forward dev-server ports (`barad tunnel`), wake or stop workspace VMs, or jump to the web app.
- **Native desktop notifications** — Optional clickable Omarchy notifications (`omarchy-notification-send`) when a cloud agent finishes a turn or blocks on harness authentication — clicking the toast attaches straight to the session.
- **Zero stored secrets** — Delegates all authentication and API calls to the signed-in `barad` CLI.

## Dependencies

- **Omarchy 4.5 / 4.6+** (`omarchy-shell` / Quickshell)
- **[Barad CLI](https://github.com/barad-io/barad)** (`>= v0.8.45`, `barad` in `PATH`, installed in user space at `~/.local/bin/barad`)
  - Signed installer (verifies `SHA256SUMS` + Sigstore build provenance):
    ```bash
    curl -fsSL https://github.com/barad-io/barad/releases/latest/download/install.sh | sh
    ```
  - Direct binaries & source build instructions: [GitHub Releases](https://github.com/barad-io/barad/releases/latest)
  - Sign in once with `barad login` (and keep up to date with `barad update`)
- Native Omarchy notifications (`omarchy-notification-send`) and Wayland clipboard (`wl-copy`), both preinstalled on Omarchy.

Runs entirely in user space — no elevated privileges required.

## Install

```bash
omarchy plugin add https://github.com/barad-io/barad-omarchy --enable
```

## Usage

- **Left-click** bar icon (or press `SUPER + CTRL + 1..9` for its right-section slot) to toggle the panel.
- **Right-click** bar icon to force-refresh sessions and credits.
- **Middle-click** bar icon to open `barad` in your terminal.
- **Optional dedicated hotkey** in `~/.config/hypr/bindings.lua`:
  ```lua
  o.bind("SUPER + B", "Barad", { panel = "io.barad.omarchy" })
  ```

### Keyboard shortcuts inside the panel

| Key | Action |
|---|---|
| `↑` / `↓` or `j` / `k` | Navigate sessions |
| `Enter` | Attach to selected session in terminal (`barad <session>`) |
| `s` | Open interactive shell in workspace VM (`barad shell <session>`) |
| `t` | Forward loopback port(s) locally (`barad tunnel <session> <port>`) |
| `w` | Open selected session in the web app |
| `n` | Open Barad picker / start a new session |
| `l` | Sign in to Barad (`barad login`) |
| `m` | Mark all unread sessions read (`barad sessions read --all`) |
| `/` | Filter sessions by title, project, harness, model, or state |
| `r` | Refresh now |
| `Tab` / `Shift+Tab` | Switch to adjacent Omarchy bar panels |
| `Esc` | Close tunnel prompt or panel |

## Settings

Configure per-widget settings via Omarchy Bar settings or `shell.json`:

- `refreshIntervalSec` (default `20`): Background polling interval in seconds while idle (polls every `4s` while open or while an agent is running).
- `showCount` (default `true`): Show active running/auth count beside the icon on horizontal bars.
- `notifyOnComplete` (default `true`): Send a desktop notification when a running session finishes or requires sign-in.
- `baradBinary` (default `""`): Optional explicit path to the `barad` binary.
- `webBaseUrl` (default `"https://app.barad.io"`): Web app base URL.

## Remove

```bash
omarchy plugin remove io.barad.omarchy
```

## License

[MIT](LICENSE)
