# Antigravity Installer

Installer for **Antigravity** on CachyOS / Arch-based distributions.

## Features

- ✅ Auto-detect Wayland/X11
- ✅ GPU acceleration & VA-API hardware decode
- ✅ Interactive menu (Install/Update/Uninstall)

## Usage

### Double-click (GUI)
Double-click `Install Antigravity.desktop` → select option from menu.

### Terminal
```bash
./antigravity-installer.sh           # Interactive menu
./antigravity-installer.sh --install # Direct install/update
./antigravity-installer.sh --uninstall
./antigravity-installer.sh --help
```

## Requirements

- `curl`
- `bsdtar` (libarchive)
- `sha256sum` (coreutils)
- `awk` (gawk)

Install with:
```bash
sudo pacman -S curl libarchive coreutils gawk
```

## Install Locations

| Item | Path |
|------|------|
| App | `/opt/antigravity/` |
| Binary | `/usr/local/bin/antigravity` |
| Desktop files | `/usr/share/applications/` |
| Icon | `/usr/share/pixmaps/antigravity.png` |
