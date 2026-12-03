#!/usr/bin/env bash
# install-crosshair.sh — red "+" crosshair overlay (3 px, red edges + pink middle line,
# no gap/outline, pixel-perfect centered) with a system-tray icon to show/hide/quit.
#
# Works on Arch, Fedora and Debian/Ubuntu based distros (and their derivatives)
# that have GCC 14+ (Debian 13+, Ubuntu 24.04+, current Fedora/Arch; Debian 12 is too old),
# on Wayland desktops that support wlr-layer-shell: KDE Plasma, Hyprland, Sway,
# COSMIC, niri, Wayfire... NOT GNOME (it lacks layer-shell, even on Wayland) and not X11.
#
#   ./install-crosshair.sh                 install (asks which monitor if you have several)
#   ./install-crosshair.sh --output DP-1   install for a specific monitor
#   ./install-crosshair.sh --uninstall     remove everything it installed
#
# One-liner (from GitHub):
#   curl -fsSL https://raw.githubusercontent.com/GiovMaggi/linuxcrosshair/main/install-crosshair.sh | bash
#   (options: ... | bash -s -- --output DP-1   or   ... | bash -s -- --uninstall)
#
# Run it as your normal user (it uses sudo only to install packages and the program).
set -euo pipefail

WLCROSSHAIR_TAG="1.3"
WLCROSSHAIR_REPO="https://github.com/marzeq/wlcrosshair.git"
PREFIX="/usr/local"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/wlcrosshair"
BIN_DIR="$HOME/.local/bin"
APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
ICON_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/128x128/apps"

say()  { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -ne 0 ] || die "Run this as your normal user, not as root (it calls sudo itself)."

OUTPUT=""; MODE=install
while [ $# -gt 0 ]; do
    case "$1" in
        --output) OUTPUT="${2:-}"; [ -n "$OUTPUT" ] || die "--output needs a name, e.g. DP-1"; shift 2 ;;
        --uninstall) MODE=uninstall; shift ;;
        -h|--help) echo "Usage: install-crosshair.sh [--output NAME] [--uninstall]"; exit 0 ;;
        *) die "Unknown option: $1 (see --help)" ;;
    esac
done

# ---------------------------------------------------------------- uninstall
if [ "$MODE" = uninstall ]; then
    pkill -f "$BIN_DIR/crosshair-tray" 2>/dev/null || true
    command -v wlcrosshairctl >/dev/null && wlcrosshairctl quit 2>/dev/null || true
    rm -f "$BIN_DIR/crosshair-tray" "$APP_DIR/crosshair-tray.desktop" "$ICON_DIR/crosshair-overlay-red.png"
    rm -rf "$CONF_DIR"
    if [ -x "$PREFIX/bin/wlcrosshair" ]; then
        sudo rm -f "$PREFIX/bin/wlcrosshair" "$PREFIX/bin/wlcrosshairctl"
    fi
    say "Removed. (Packages installed as dependencies were left in place.)"
    exit 0
fi

# ---------------------------------------------------------------- checks
if [ "${XDG_SESSION_TYPE:-}" != "wayland" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
    warn "You don't seem to be in a Wayland session. The overlay only works on Wayland."
fi
case "${XDG_CURRENT_DESKTOP:-}" in
    *GNOME*) warn "GNOME doesn't support the layer-shell overlay this uses (not even on Wayland); the crosshair won't appear there." ;;
esac

# ---------------------------------------------------------------- distro + packages
. /etc/os-release
family=""
for id in $ID ${ID_LIKE:-}; do
    case "$id" in
        arch|archlinux|manjaro|endeavouros|cachyos) family=arch; break ;;
        fedora|rhel|centos|nobara|bazzite|ultramarine) family=fedora; break ;;
        debian|ubuntu|linuxmint|pop|elementary|zorin) family=debian; break ;;
    esac
done
[ -n "$family" ] || die "Unsupported distro ($ID). Supported: Arch, Fedora and Debian/Ubuntu based."
say "Detected: ${PRETTY_NAME:-$ID} ($family family)"

case "$family" in
    arch)   sudo pacman -S --needed --noconfirm base-devel git pkgconf wayland libpng python-pyqt6 ;;
    fedora) sudo dnf install -y gcc make git pkgconf-pkg-config wayland-devel libpng-devel python3-pyqt6 ;;
    debian) sudo apt-get update
            sudo apt-get install -y build-essential git pkg-config libwayland-dev libpng-dev python3-pyqt6 ;;
esac

# wlcrosshair is written in C23 and needs GCC 14 or newer
CC=gcc
gcc_major=$(gcc -dumpversion 2>/dev/null | cut -d. -f1)
if [ "${gcc_major:-0}" -lt 14 ] && ! command -v wlcrosshair >/dev/null 2>&1; then
    if [ "$family" = debian ] && apt-cache show gcc-14 >/dev/null 2>&1; then
        say "Your default GCC is $gcc_major; installing gcc-14 (needed to build wlcrosshair)..."
        sudo apt-get install -y gcc-14
        CC=gcc-14
    else
        die "wlcrosshair needs GCC 14+ (C23) but this system has GCC ${gcc_major:-?} and no gcc-14 package.
   Use a newer release (e.g. Debian 13, Ubuntu 24.04+, any current Fedora/Arch)."
    fi
fi

# ---------------------------------------------------------------- wlcrosshair
if command -v wlcrosshair >/dev/null 2>&1; then
    say "wlcrosshair is already installed ($(command -v wlcrosshair)), using it."
else
    say "Building wlcrosshair $WLCROSSHAIR_TAG from source..."
    build=$(mktemp -d); trap 'rm -rf "$build"' EXIT
    git clone -q --depth 1 --branch "$WLCROSSHAIR_TAG" "$WLCROSSHAIR_REPO" "$build/src"
    # GCC 14 supports the C23 features used but reports the provisional C23 version
    # number (202000L), which wlcrosshair's header rejects: accept it on GCC 14.
    if [ "$("$CC" -dumpversion | cut -d. -f1)" = 14 ]; then
        sed -i 's/__STDC_VERSION__ < 202311L/__STDC_VERSION__ < 202000L/' "$build/src/vendor/utils.h"
    fi
    # -lm: some distros (Debian/Ubuntu) don't pull in libm through libpng
    make -C "$build/src" -s CC="$CC" LDFLAGS=-lm || die "Building wlcrosshair failed (see the errors above)."
    sudo make -C "$build/src" -s CC="$CC" LDFLAGS=-lm PREFIX="$PREFIX" install-bin
    say "Installed wlcrosshair to $PREFIX/bin"
fi

# ---------------------------------------------------------------- monitor
if [ -z "$OUTPUT" ]; then
    mapfile -t outs < <(for s in /sys/class/drm/card*-*/status; do
        [ "$(cat "$s" 2>/dev/null)" = connected ] && basename "$(dirname "$s")" | sed 's/^card[0-9]*-//'
    done | sort -u)
    if [ ${#outs[@]} -eq 0 ]; then
        die "Couldn't detect your monitor. Re-run with --output NAME (e.g. DP-1, HDMI-A-1, eDP-1)."
    elif [ ${#outs[@]} -eq 1 ]; then
        OUTPUT=${outs[0]}
    else
        echo "Which monitor should show the crosshair?"
        # read the answer from the terminal (stdin may be the script itself with curl | bash)
        [ -r /dev/tty ] || die "Several monitors found (${outs[*]}); re-run with --output NAME."
        select o in "${outs[@]}"; do [ -n "${o:-}" ] && OUTPUT=$o && break; done < /dev/tty
    fi
fi
say "Monitor: $OUTPUT"

# ---------------------------------------------------------------- files
mkdir -p "$CONF_DIR" "$BIN_DIR" "$APP_DIR" "$ICON_DIR"

# exact crosshair: 20x20 PNG drawn 1:1; its middle pixel lands on the screen's
# center pixel (e.g. 960,540 on 1920x1080) because the canvas size is even.
base64 -d > "$CONF_DIR/crosshair.png" <<'B64'
iVBORw0KGgoAAAANSUhEUgAAABQAAAAUCAYAAACNiR0NAAAAgUlEQVR4nO2SsQ2EQAwExwgRXBXX1VVBNTR4VWxAYoLjpU8w99ILCNjEyWpkywN3xMG9FHfws+7QRUwJcm7zL8Af8gIfCByhedajBICndOyihAF4KU7OMWmaYF3jTq07sGfDeYZliTtSO9nAkA5732eaZBHz+V9+gVcBJaiVSK1PNvxDJXcti1oRAAAAAElFTkSuQmCC
B64
base64 -d > "$ICON_DIR/crosshair-overlay-red.png" <<'B64'
iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAB4klEQVR4nO3dwWkCQRiA0d0gHqwiXVmF1ViFXVmFBy/mmmhWgkFX/d676TDwIx8DywozDm/qNAynycX1enrjbje5NA7D+J+ZntHH3AMwLwHECSBOAHGLuQe4m9Vqeu3z87Z9h8PN4zwrJ0CcAOIEECeAOAHECSBOAHECiBNAnADiBBAngDgBxAkgTgBxAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBOAHECiBNAnADiBBAngDgBxAkgTgBxAogTQJwA4gQQJ4A4AcQJIE4AcQKIW/x6u9a1SxPCTqvV9E1kr+Ls0gsnQJwA4gQQJ4A4AcQJIG48rdeXjzbX7tV7B8vl9Nrx+Lg55rDf//joBIgTQJwA4gQQJ4A4AcSNybeBm8302nb7uDnm4G0g3wkgTgBxAogTQJwA4hbjMIwX3549Kryie/yBczwcLn+rF+cEiBNAnADiBBAngDgBxAkgTgBxAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBOAHECiBNAnADiBBAngDgBxAkgTgBxAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBOAHGLuQe4m2uXXpxdof7nfW/ICRAngDgBxH0BX+glmjeb2FEAAAAASUVORK5CYII=
B64

cat > "$CONF_DIR/config.toml" <<EOF
# wlcrosshair config — edit, then run: wlcrosshairctl reload
path = "$CONF_DIR/crosshair.png"
output = "$OUTPUT"
size = 20        # 1:1 with the image: don't change, or the crosshair gets scaled/blurred
opacity = 1.0
EOF

cat > "$BIN_DIR/crosshair-tray" <<'PY'
#!/usr/bin/env python3
"""Crosshair: runs the wlcrosshair overlay with a KDE system-tray icon.
Left-click the tray icon = show/hide. Right-click = Show/Hide, Quit.
Quit (or closing this app) removes the crosshair."""
import os, signal, subprocess, sys, time, shutil
from PyQt6.QtWidgets import QApplication, QSystemTrayIcon, QMenu
from PyQt6.QtGui import QIcon, QAction
from PyQt6.QtCore import QTimer

ICON = os.path.expanduser("~/.local/share/icons/hicolor/128x128/apps/crosshair-overlay-red.png")

def ctl(cmd):
    return subprocess.run(["wlcrosshairctl", cmd], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0

app = QApplication(sys.argv)
app.setQuitOnLastWindowClosed(False)
app.setApplicationName("Crosshair")
app.setDesktopFileName("crosshair-tray")

# only one instance: if the overlay is already running under another tray, just show it
if ctl("show") and subprocess.run(["pgrep", "-f", "crosshair-tray"], capture_output=True).stdout.count(b"\n") > 1:
    sys.exit(0)

if ctl("show"):                          # leftover overlay without a tray icon: replace it
    ctl("quit"); time.sleep(0.5)
daemon = subprocess.Popen(["wlcrosshair"])
for _ in range(30):                      # wait for its control socket
    if ctl("show"): break
    time.sleep(0.1)
visible = True

tray = QSystemTrayIcon(QIcon(ICON))
tray.setToolTip("Crosshair")
menu = QMenu()
toggle_act = QAction("Hide crosshair")
quit_act = QAction(QIcon.fromTheme("application-exit"), "Quit")

def toggle():
    global visible
    visible = not visible
    ctl("show" if visible else "hide")
    toggle_act.setText("Hide crosshair" if visible else "Show crosshair")

def quit_all(*_):
    ctl("quit")
    try: daemon.wait(timeout=2)
    except Exception: daemon.kill()
    app.quit()

toggle_act.triggered.connect(toggle)
quit_act.triggered.connect(quit_all)
menu.addAction(toggle_act); menu.addSeparator(); menu.addAction(quit_act)
tray.setContextMenu(menu)
tray.activated.connect(lambda r: toggle() if r == QSystemTrayIcon.ActivationReason.Trigger else None)
tray.show()
signal.signal(signal.SIGTERM, quit_all)
signal.signal(signal.SIGINT, quit_all)
# let Python handle SIGTERM/SIGINT (e.g. on logout) while Qt's loop runs
_tick = QTimer(); _tick.timeout.connect(lambda: None); _tick.start(200)
# if the overlay daemon dies on its own, close the tray icon too
_watch = QTimer(); _watch.timeout.connect(lambda: app.quit() if daemon.poll() is not None else None); _watch.start(1000)
sys.exit(app.exec())
PY
chmod +x "$BIN_DIR/crosshair-tray"

cat > "$APP_DIR/crosshair-tray.desktop" <<EOF
[Desktop Entry]
Name=Crosshair
Comment=Red crosshair overlay (quit from the system tray)
Exec=$BIN_DIR/crosshair-tray
Icon=crosshair-overlay-red
Terminal=false
Type=Application
Categories=Game;Utility;
StartupNotify=false
EOF
command -v gtk-update-icon-cache >/dev/null && gtk-update-icon-cache -f -t "${ICON_DIR%/128x128/apps}" >/dev/null 2>&1 || true
command -v update-desktop-database >/dev/null && update-desktop-database "$APP_DIR" >/dev/null 2>&1 || true
command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true

say "Done! Open \"Crosshair\" from your app menu."
echo "    Tray icon: left-click = show/hide, right-click > Quit."
echo "    Centering is pixel-perfect at display scaling 100% on an even resolution (1920x1080, 2560x1440...)."
