#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_RAW_URL="${REPO_RAW_URL:-https://raw.githubusercontent.com/7291/macos-glass-alttab/main}"
QS_DIR="${QS_DIR:-$HOME/.config/hypr/scripts/quickshell}"
HYPR_DIR="${HYPR_DIR:-$HOME/.config/hypr}"
SHELL_QML="$QS_DIR/Shell.qml"
ALT_TAB_QML="$QS_DIR/AltTabSwitcher.qml"
RULES_CONF="$HYPR_DIR/config/rules.conf"
KEYBINDINGS_CONF="$HYPR_DIR/config/keybindings.conf"
STAMP="$(date +%Y%m%d_%H%M%S)"

backup_file() {
    local path="$1"
    if [[ -f "$path" ]]; then
        cp -a "$path" "$path.bak.$STAMP"
        printf 'Backed up %s -> %s\n' "$path" "$path.bak.$STAMP"
    fi
}

require_cmd() {
    if ! command -v "$1" >/dev/null 2>&1; then
        printf 'Missing required command: %s\n' "$1" >&2
        exit 1
    fi
}

require_cmd python3
require_cmd quickshell
require_cmd hyprctl

mkdir -p "$QS_DIR" "$HYPR_DIR/config"

backup_file "$ALT_TAB_QML"
if [[ -f "$ROOT_DIR/src/AltTabSwitcher.qml" ]]; then
    install -m 0644 "$ROOT_DIR/src/AltTabSwitcher.qml" "$ALT_TAB_QML"
else
    require_cmd curl
    tmp_qml="$(mktemp)"
    trap 'rm -f "$tmp_qml"' EXIT
    curl -fsSL "$REPO_RAW_URL/src/AltTabSwitcher.qml" -o "$tmp_qml"
    install -m 0644 "$tmp_qml" "$ALT_TAB_QML"
fi
printf 'Installed %s\n' "$ALT_TAB_QML"

if [[ -f "$SHELL_QML" ]]; then
    backup_file "$SHELL_QML"
    python3 - "$SHELL_QML" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
if "AltTabSwitcher" not in text:
    idx = text.rfind("}")
    if idx == -1:
        raise SystemExit(f"Could not find final closing brace in {path}")
    text = text[:idx].rstrip() + "\n    AltTabSwitcher {}\n" + text[idx:]
    path.write_text(text)
PY
else
    cat > "$SHELL_QML" <<'EOF'
//@ pragma UseQApplication
import QtQuick
import Quickshell

ShellRoot {
    AltTabSwitcher {}
}
EOF
    printf 'Created %s\n' "$SHELL_QML"
fi

touch "$RULES_CONF"
if ! grep -q 'alt_tab_switcher_glass' "$RULES_CONF"; then
    backup_file "$RULES_CONF"
    cat >> "$RULES_CONF" <<'EOF'

# macos_glass_alttab: frosted background for the Quickshell Alt-Tab layer
layerrule {
    name = "alt_tab_switcher_glass"
    match:namespace = ^(qs-alttab)$
    blur = on
    ignore_alpha = 0.06
}
EOF
    printf 'Added qs-alttab blur layer rule\n'
else
    printf 'qs-alttab blur layer rule already exists\n'
fi

touch "$KEYBINDINGS_CONF"
if ! grep -q 'macos_glass_alttab' "$KEYBINDINGS_CONF"; then
    backup_file "$KEYBINDINGS_CONF"
    cat >> "$KEYBINDINGS_CONF" <<'EOF'

# macos_glass_alttab: compact Quickshell Alt-Tab switcher
bind = ALT, TAB, exec, quickshell -p ~/.config/hypr/scripts/quickshell/Shell.qml ipc call alttab cycle
bind = ALT SHIFT, TAB, exec, quickshell -p ~/.config/hypr/scripts/quickshell/Shell.qml ipc call alttab cycleBack
bind = ALT, Escape, exec, quickshell -p ~/.config/hypr/scripts/quickshell/Shell.qml ipc call alttab cancel
bindr = ALT, Alt_L, exec, quickshell -p ~/.config/hypr/scripts/quickshell/Shell.qml ipc call alttab commit
bindr = ALT SHIFT, Alt_L, exec, quickshell -p ~/.config/hypr/scripts/quickshell/Shell.qml ipc call alttab commit
EOF
    printf 'Added Alt-Tab keybindings\n'
else
    printf 'Alt-Tab keybindings block already exists\n'
fi

hyprctl reload >/dev/null || true

if quickshell list --all 2>/dev/null | grep -Fq "$SHELL_QML"; then
    quickshell kill -p "$SHELL_QML" >/dev/null || true
    quickshell -p "$SHELL_QML" -d >/dev/null || true
fi

printf 'macOS Glass Alt-Tab installed. Press Alt+Tab to test it.\n'
