# Integration Notes

The switcher is a Quickshell `Scope` that exposes an IPC target named `alttab`.

Hyprland keybindings call that IPC target:

- `cycle` moves forward.
- `cycleBack` moves backward.
- `cancel` closes the switcher.
- `commit` focuses the selected window when Alt is released.

The visible panel uses the layer-shell namespace `qs-alttab`. Hyprland applies real compositor blur to that namespace through the `alt_tab_switcher_glass` layer rule.

The QML deliberately keeps the background colorless. It uses only neutral translucent fills so wallpaper and window colors are blurred by Hyprland instead of tinted by the widget.
