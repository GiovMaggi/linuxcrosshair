# linuxcrosshair

A simple, pixel-perfect **red crosshair overlay** for Linux gaming, with a system-tray icon.

![crosshair](crosshair-preview.png)

- Red `+`: 3 px thick, red edges with a lighter middle line, no gap, no outline
- Exactly centered on your screen's center pixel (e.g. 960,540 on 1920×1080)
- Tray icon: **left-click** = show/hide, **right-click → Quit**
- Separate overlay window: it never touches the game, so it's safe with anti-cheat
- Built on [wlcrosshair](https://github.com/marzeq/wlcrosshair) (MIT)

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/GiovMaggi/linuxcrosshair/main/install-crosshair.sh | bash
```

Then open **Crosshair** from your app menu.

Options:

```bash
# choose the monitor yourself (e.g. DP-1, HDMI-A-1, eDP-1)
curl -fsSL https://raw.githubusercontent.com/GiovMaggi/linuxcrosshair/main/install-crosshair.sh | bash -s -- --output DP-1

# uninstall
curl -fsSL https://raw.githubusercontent.com/GiovMaggi/linuxcrosshair/main/install-crosshair.sh | bash -s -- --uninstall
```

## Requirements

- **Distro:** Arch, Fedora or Debian/Ubuntu based, with GCC 14+
  (Debian 13+, Ubuntu 24.04+, current Fedora/Arch). Debian 12 is too old.
- **Desktop:** a Wayland desktop with layer-shell support: KDE Plasma, Hyprland, Sway, COSMIC, niri, Wayfire…
  **GNOME is not supported** (it has no layer-shell, even on Wayland), and neither are X11 sessions.
- Pixel-perfect centering assumes 100% display scaling and an even resolution.

Tested on Arch, Fedora 45, Debian 13 and Ubuntu 24.04.
