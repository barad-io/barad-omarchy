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
- **[Barad CLI](https://github.com/barad-io/barad/releases/tag/v0.9.0)** (`>= v0.9.0`, `barad` in `PATH`)
  - Download the pinned Linux `v0.9.0` binary, verify its SHA-256 digest before installing, and place it at `~/.local/bin/barad` (auto-selects `amd64` or `arm64`):
    ```bash
    (
      set -euo pipefail
      case "$(uname -m)" in
        x86_64|amd64)  bin=barad-linux-amd64; sum=68228aa0648bcbd54a232ad7e45c5c5e580d288cd96d4d405119ae5e4d2414aa ;;
        aarch64|arm64) bin=barad-linux-arm64; sum=739f375c711190624feabf4ff7fbbc0c707b58483211153eadb41e58d6a26011 ;;
        *) echo "Unsupported architecture: $(uname -m)" >&2; exit 1 ;;
      esac
      tmp=$(mktemp -d)
      trap 'rm -rf "$tmp"' EXIT
      curl -fsSL "https://github.com/barad-io/barad/releases/download/v0.9.0/$bin" -o "$tmp/barad"
      printf '%s  %s\n' "$sum" "$tmp/barad" | sha256sum -c -
      install -Dm755 "$tmp/barad" "$HOME/.local/bin/barad"
    )
    ```
  - You can also verify GitHub build provenance with `gh attestation verify ~/.local/bin/barad --repo barad-io/barad --signer-workflow barad-io/barad/.github/workflows/release.yml`, or build from source with `go install github.com/barad-io/barad/cmd/barad@v0.9.0`.
  - Sign in once with `barad login`. Future updates can be installed via `barad update` (which verifies Ed25519-signed release checksums).
- Native Omarchy notifications (`omarchy-notification-send`), preinstalled on Omarchy.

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
