# macOS Glass Alt-Tab for Hyprland

A compact macOS-style Alt-Tab switcher for Hyprland, built with Quickshell.

It provides a flat colorless blurred glass background, rounded corners, compact app icons and labels, smooth appear/disappear animation, and a darker borderless selected app state.

## Requirements

- Hyprland with blur enabled
- Quickshell
- `hyprctl`
- `python3` for the installer
- A Quickshell shell at `~/.config/hypr/scripts/quickshell/Shell.qml`, or let the installer create a minimal one

## Quick Install

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/7291/macos-glass-alttab/main/install.sh)"
```

## Manual Install

1. Copy `src/AltTabSwitcher.qml` to `~/.config/hypr/scripts/quickshell/AltTabSwitcher.qml`.
2. Add this inside your `ShellRoot` in `Shell.qml`:

```qml
AltTabSwitcher {}
```

3. Add the Hyprland layer rule from `snippets/hypr-rules.conf`.
4. Add the keybindings from `snippets/hypr-keybindings.conf`.
5. Run `hyprctl reload` and restart Quickshell.

## What The Installer Does

- Backs up touched files with `.bak.<timestamp>` suffixes.
- Installs `AltTabSwitcher.qml` into your Quickshell folder.
- Adds `AltTabSwitcher {}` to `Shell.qml` if missing.
- Appends a `qs-alttab` blur layer rule if missing.
- Appends Alt-Tab keybinds if missing.
- Reloads Hyprland and restarts the matching Quickshell instance when possible.

## Files Modified By Installer

- `~/.config/hypr/scripts/quickshell/AltTabSwitcher.qml`
- `~/.config/hypr/scripts/quickshell/Shell.qml`
- `~/.config/hypr/config/rules.conf`
- `~/.config/hypr/config/keybindings.conf`

## Uninstall

Restore the `.bak.<timestamp>` files created by the installer, or manually remove:

- `AltTabSwitcher {}` from `Shell.qml`
- The `alt_tab_switcher_glass` block from `rules.conf`
- The `macos_glass_alttab` block from `keybindings.conf`
- `~/.config/hypr/scripts/quickshell/AltTabSwitcher.qml`

Then run:

```bash
hyprctl reload
quickshell kill -p ~/.config/hypr/scripts/quickshell/Shell.qml
quickshell -p ~/.config/hypr/scripts/quickshell/Shell.qml -d
```
