#!/bin/sh
# PuffinWatch installer for Linux and macOS. Installs or updates, no Node or Docker needed.
#
#   curl -fsSL https://github.com/Georgesarkis/puffinwatch-releases/releases/latest/download/install.sh | sh
#
# Join a team in the same step (links this computer and starts the background agent):
#   curl -fsSL .../install.sh | sh -s -- --server https://your-team-server
#
# Options: --server URL   --name "Work laptop"   --no-agent   --uninstall
# Puts the binary in ~/.puffinwatch/bin, links it into ~/.local/bin, and adds a PuffinWatch
# launcher with an icon to your app menu (Linux desktop) or ~/Applications (macOS).
set -eu

BASE="${PUFFINWATCH_DOWNLOAD_URL:-https://github.com/Georgesarkis/puffinwatch-releases/releases/latest/download}"
HOME_DIR="${PUFFINWATCH_HOME:-${LIMITCLOCK_HOME:-$HOME/.puffinwatch}}"
BIN_DIR="$HOME_DIR/bin"
BIN="$BIN_DIR/puffinwatch"
LINK_DIR="$HOME/.local/bin"
SERVER="${PUFFINWATCH_SERVER:-${LIMITCLOCK_SERVER:-}}"
# PuffinWatch used to be called LimitClock: an install under the old name is replaced, and `limitclock` keeps working.
OLD_HOME="$HOME/.limitclock"
OLD_BIN="$OLD_HOME/bin/limitclock"
NAME=""
AGENT=1
UNINSTALL=0

while [ $# -gt 0 ]; do
  case "$1" in
    --server) SERVER="${2:?--server needs a URL}"; shift 2 ;;
    --name) NAME="${2:?--name needs a value}"; shift 2 ;;
    --no-agent) AGENT=0; shift ;;
    --uninstall) UNINSTALL=1; shift ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

say() { printf '%s\n' "$*"; }
fail() { printf 'PuffinWatch install failed: %s\n' "$*" >&2; exit 1; }

OS="$(uname -s)"
case "$OS" in
  Linux) os=linux ;;
  Darwin) os=darwin ;;
  *) fail "this script is for Linux and macOS. On Windows run in PowerShell: irm $BASE/install.ps1 | iex" ;;
esac
case "$(uname -m)" in
  x86_64 | amd64) arch=x64 ;;
  aarch64 | arm64) arch=arm64 ;;
  *) fail "unsupported CPU $(uname -m). Supported: x64 and arm64." ;;
esac
# Apple Silicon running this shell under Rosetta still gets the native build.
if [ "$os" = darwin ] && [ "$arch" = x64 ] && [ "$(sysctl -n sysctl.proc_translated 2>/dev/null || echo 0)" = 1 ]; then arch=arm64; fi
# Alpine and other musl systems need the musl build.
if [ "$os" = linux ] && { ldd --version 2>&1 || true; } | grep -qi musl; then arch="$arch-musl"; fi
ASSET="puffinwatch-$os-$arch.gz"

desktop_file="$HOME/.local/share/applications/puffinwatch.desktop"
icon_file="$HOME/.local/share/icons/hicolor/256x256/apps/puffinwatch.png"
mac_app="$HOME/Applications/PuffinWatch.app"

if [ "$UNINSTALL" = 1 ]; then
  # Newer versions remove themselves completely (and ask whether to keep the team link).
  if [ -x "$BIN" ] && "$BIN" --help 2>/dev/null | grep -q 'puffinwatch uninstall'; then
    if [ -r /dev/tty ] && (: </dev/tty) 2>/dev/null; then "$BIN" uninstall </dev/tty; else "$BIN" uninstall --keep-link; fi
    exit $?
  fi
  [ -x "$BIN" ] && "$BIN" agent uninstall >/dev/null 2>&1 || true
  rm -f "$HOME_DIR/tray.py" "$HOME_DIR/tray.js" "$HOME_DIR/status.json" "$HOME/.config/autostart/puffinwatch-tray.desktop"
  rm -f "$BIN" "$LINK_DIR/puffinwatch" "$LINK_DIR/limitclock" "$desktop_file" "$icon_file" "$BIN_DIR/puffinwatch.png"
  rm -rf "$mac_app"
  rmdir "$BIN_DIR" 2>/dev/null || true
  say "PuffinWatch removed. Your team link (if any) is still in $HOME_DIR; delete that folder to remove it too."
  exit 0
fi

need() { command -v "$1" >/dev/null 2>&1 || fail "needs $1"; }
need curl
need gzip

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM

fetch() { curl -fsSL --retry 3 -o "$TMP/$1" "$BASE/$1" || fail "couldn't download $BASE/$1"; }

cat <<'PUFFIN'

      .--.
     ( o  >=
     /|  |\     PuffinWatch
    (_|__|_)    AI coding usage, cost and limits
      ^  ^

PUFFIN
say "Downloading PuffinWatch for $os $arch (about 50 MB)..."
curl -fL --retry 3 --progress-bar -o "$TMP/$ASSET" "$BASE/$ASSET" || fail "couldn't download $BASE/$ASSET"
fetch SHA256SUMS
expected="$(grep " $ASSET\$" "$TMP/SHA256SUMS" | cut -d' ' -f1)"
[ -n "$expected" ] || fail "$ASSET is not in SHA256SUMS"
if command -v sha256sum >/dev/null 2>&1; then actual="$(sha256sum "$TMP/$ASSET" | cut -d' ' -f1)"
else actual="$(shasum -a 256 "$TMP/$ASSET" | cut -d' ' -f1)"; fi
[ "$expected" = "$actual" ] || fail "checksum mismatch for $ASSET (download corrupted?)"
gzip -dc "$TMP/$ASSET" > "$TMP/puffinwatch"
chmod +x "$TMP/puffinwatch"

# Stop a running agent before replacing the binary, and start it again afterwards.
agent_was_running=0
if [ -x "$BIN" ] && "$BIN" agent status 2>/dev/null | grep -Eq 'Agent: (active|running)'; then
  agent_was_running=1
  "$BIN" agent uninstall >/dev/null 2>&1 || true
fi
if [ -x "$OLD_BIN" ]; then
  "$OLD_BIN" agent status 2>/dev/null | grep -Eq 'Agent: (active|running)' && agent_was_running=1
  "$OLD_BIN" agent uninstall >/dev/null 2>&1 || true
  rm -f "$OLD_BIN" "$HOME/.local/share/applications/limitclock.desktop" "$HOME/.local/share/icons/hicolor/256x256/apps/limitclock.png"
  rm -rf "$HOME/Applications/LimitClock.app"
  rmdir "$OLD_HOME/bin" 2>/dev/null || true
  say "Replaced the old LimitClock install."
fi
# Team login saved under the old name: move it over.
if [ ! -f "$HOME_DIR/config.json" ] && [ -f "$OLD_HOME/config.json" ]; then
  mkdir -p "$HOME_DIR" && chmod 700 "$HOME_DIR"
  mv "$OLD_HOME/config.json" "$HOME_DIR/config.json"
fi
# Leftovers of the old name: logs and the empty folder.
if [ -d "$OLD_HOME" ]; then
  rm -f "$OLD_HOME/agent.log" "$OLD_HOME/status.json" "$OLD_HOME"/tray.*
  rmdir "$OLD_HOME/bin" "$OLD_HOME" 2>/dev/null || true
fi

mkdir -p "$BIN_DIR" "$LINK_DIR"
mv -f "$TMP/puffinwatch" "$BIN"
ln -sf "$BIN" "$LINK_DIR/puffinwatch"
ln -sf "$BIN" "$LINK_DIR/limitclock"   # old name, still works
VERSION="$("$BIN" --version 2>/dev/null || echo puffinwatch)"
say "Installed $VERSION to $BIN"
# Icon for the tray / menu bar item.
curl -fsSL -o "$BIN_DIR/puffinwatch.png" "$BASE/puffinwatch.png" 2>/dev/null || true

# Put ~/.local/bin on PATH for new shells if it isn't already.
case ":$PATH:" in
  *":$LINK_DIR:"*) on_path=1 ;;
  *)
    on_path=0
    line='export PATH="$HOME/.local/bin:$PATH"  # added by PuffinWatch'
    for rc in "$HOME/.profile" "$HOME/.bashrc" "$HOME/.zshrc"; do
      if [ -f "$rc" ] || [ "$rc" = "$HOME/.profile" ]; then
        grep -qs 'added by PuffinWatch' "$rc" || printf '\n%s\n' "$line" >> "$rc"
      fi
    done
    ;;
esac

# App menu entry with icon.
if [ "$os" = linux ] && { [ -n "${XDG_CURRENT_DESKTOP:-}" ] || [ -n "${DISPLAY:-}" ] || [ -n "${WAYLAND_DISPLAY:-}" ]; }; then
  mkdir -p "$(dirname "$desktop_file")" "$(dirname "$icon_file")"
  curl -fsSL -o "$icon_file" "$BASE/puffinwatch.png" || true
  cat > "$desktop_file" <<EOF
[Desktop Entry]
Type=Application
Name=PuffinWatch
Comment=AI coding usage, cost and limits
Exec="$BIN" open --pause
Icon=puffinwatch
Terminal=true
Categories=Development;Utility;
EOF
  command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q "$(dirname "$desktop_file")" 2>/dev/null || true
  say "Added PuffinWatch to your app menu."
fi
if [ "$os" = darwin ]; then
  # A tiny app bundle: opens the team dashboard, or status in Terminal when not linked. (Untested by hand.)
  mkdir -p "$mac_app/Contents/MacOS" "$mac_app/Contents/Resources"
  curl -fsSL -o "$mac_app/Contents/Resources/puffinwatch.icns" "$BASE/puffinwatch.icns" || true
  cat > "$mac_app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>PuffinWatch</string>
  <key>CFBundleIdentifier</key><string>app.puffinwatch.launcher</string>
  <key>CFBundleExecutable</key><string>PuffinWatch</string>
  <key>CFBundleIconFile</key><string>puffinwatch</string>
  <key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
EOF
  cat > "$mac_app/Contents/MacOS/PuffinWatch" <<EOF
#!/bin/sh
if [ -f "$HOME_DIR/config.json" ]; then exec "$BIN" open; fi
exec open -a Terminal "$BIN"
EOF
  chmod +x "$mac_app/Contents/MacOS/PuffinWatch"
  say "Added PuffinWatch to ~/Applications."
fi

say ""
if [ -n "$SERVER" ] || [ -f "$HOME_DIR/config.json" ]; then
  # One command does the rest: link (browser opens, click Approve), upload, background agent.
  set -- connect
  [ -n "$SERVER" ] && set -- "$@" --server "$SERVER"
  [ -n "$NAME" ] && set -- "$@" --name "$NAME"
  [ "$AGENT" = 0 ] && [ "$agent_was_running" = 0 ] && set -- "$@" --no-agent
  "$BIN" "$@" || exit 1
  [ "$on_path" = 1 ] || say "(For the puffinwatch command, open a new terminal first.)"
else
  say "Done. Try: puffinwatch"
  [ "$on_path" = 1 ] || say "(Open a new terminal first, or run: export PATH=\"\$HOME/.local/bin:\$PATH\")"
  say "To join a team later: puffinwatch connect --server <URL>"
fi
