#!/bin/bash
# ash-cli test runner (plain bash, no dependencies).
#   tests/run.sh
# Runs against the checkout it lives in, with a throwaway HOME.

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1
HOME="$(mktemp -d)"
export HOME
trap 'rm -rf "$HOME"' EXIT

PASS=0
FAIL=0
function check {
    # check <name> <expected> <actual>
    if [[ "$2" == "$3" ]]; then
        PASS=$((PASS + 1))
    else
        FAIL=$((FAIL + 1))
        echo "FAIL: $1 (expected '$2', got '$3')"
    fi
}

source "$ROOT/a.sh" >/dev/null
source "$ROOT/lib/common.sh"
source "$ROOT/ash.d/installation" import

git_q() { git -c user.name=t -c user.email=t@t "$@"; }

# --- syntax / lint ---
for f in a.sh install ash.d/* extras.d/* extras.d/pkg.d/* lib/*.sh utils.d/*; do
    [[ -f "$ROOT/$f" ]] || continue
    bash -n "$ROOT/$f" 2>/dev/null; check "syntax $f" 0 $?
done
if command -v shellcheck &>/dev/null; then
    shellcheck -S warning "$ROOT"/lib/*.sh "$ROOT"/a.sh "$ROOT"/install >/dev/null; check "shellcheck" 0 $?
fi

# --- is_updated: 0 = update available ---
check "is_updated newer patch" 0 "$(_ash_is_updated 0.4.1 0.4.2)"
check "is_updated newer minor" 0 "$(_ash_is_updated 0.4.9 0.5.0)"
check "is_updated multi-digit" 0 "$(_ash_is_updated 0.9.0 0.10.0)"
check "is_updated equal" 1 "$(_ash_is_updated 0.4.1 0.4.1)"
check "is_updated older remote" 1 "$(_ash_is_updated 0.5.0 0.4.9)"
check "is_updated empty remote" 1 "$(_ash_is_updated 0.4.1 '')"

# --- git_update ---
T="$(mktemp -d)"
git_q init -q -b main "$T/up"
git_q -C "$T/up" commit -q --allow-empty -m a
git_q clone -q "$T/up" "$T/co"

_ash_update_git "$T/co" >/dev/null 2>&1; check "git_update up to date" 0 $?
git_q -C "$T/up" commit -q --allow-empty -m b
_ash_update_git "$T/co" >/dev/null 2>&1; check "git_update pulls" 2 $?
check "git_update on branch" main "$(git -C "$T/co" rev-parse --abbrev-ref HEAD)"
git_q -C "$T/up" commit -q --allow-empty -m c
echo x > "$T/co/f"; git -C "$T/co" add f
_ash_update_git "$T/co" >/dev/null 2>&1; check "git_update dirty skipped" 1 $?
ln -s "$T/co" "$T/lnk"
_ash_update_git "$T/lnk" >/dev/null 2>&1; check "git_update symlink skipped" 0 $?
_ash_update_git "$T/nope" >/dev/null 2>&1; check "git_update non-repo" 1 $?

# --- ash_backup_and_link ---
mkdir -p "$T/src" "$T/dest"
ash_backup_and_link "$T/src" "$T/dest"
check "link replaces dir" "$T/src" "$(readlink "$T/dest")"
check "dir backed up" 1 "$([[ -d "$T/dest.bak" ]] && echo 1 || echo 0)"
ash_backup_and_link "$T/src" "$T/dest"; check "link idempotent" 0 $?
mkdir -p "$T/src2"
ash_backup_and_link "$T/src2" "$T/dest"
check "link retargeted" "$T/src2" "$(readlink "$T/dest")"

# --- ash_backup_path ---
mkdir -p "$T/p"; ash_backup_path "$T/p"
check "backup_path moves" "01" "$([[ -e "$T/p" ]] && echo 1 || echo 0)$([[ -d "$T/p.bak" ]] && echo 1 || echo 0)"
ln -s "$T/src" "$T/pl"; ash_backup_path "$T/pl"
check "backup_path removes link" 0 "$([[ -L "$T/pl" ]] && echo 1 || echo 0)"

# --- XDG ---
check "ASH_CONFIG follows XDG_CONFIG_HOME" "$T/xdg/ash" "$(unset ASH_VERSION; XDG_CONFIG_HOME="$T/xdg" source "$ROOT/a.sh" >/dev/null; echo "$ASH_CONFIG")"
check "ASH_CONFIG default" "$HOME/.config/ash" "$(unset ASH_VERSION XDG_CONFIG_HOME; source "$ROOT/a.sh" >/dev/null; echo "$ASH_CONFIG")"

# --- pkgman / urls ---
pm="$(ash_pkgman)"
check "pkgman non-empty" 1 "$([[ -n "$pm" ]] && echo 1 || echo 0)"
check "gh_url" "https://github.com/anonoei/anosh" "$(ash_gh_url anosh)"
check "gh_raw" "https://raw.githubusercontent.com/anonoei/anosh/main/nix/install" "$(ash_gh_raw anosh nix/install)"

# --- extra scaffold ---
mkdir -p "$T/ex"
cat > "$T/ex/main" <<EOX
EXTRA_NAME=demo
EXTRA_TITLE=Demo
EXTRA_DEST="$T/demo-dest"
EXTRA_CMDS=("l|link;link_demo")
function _extra_demo_link { echo linked; }
function _extra_demo_deps { echo deps-ran; }
source "$ROOT/lib/extra.sh" "\$@"
EOX
check "scaffold custom cmd" linked "$(source "$T/ex/main" l)"
check "scaffold deps" deps-ran "$(source "$T/ex/main" deps)"
mkdir -p "$T/demo-dest"; source "$T/ex/main" U >/dev/null
check "scaffold uninstall" 0 "$([[ -e "$T/demo-dest" ]] && echo 1 || echo 0)"
out="$(source "$T/ex/main" help)"
check "scaffold help lists cmds" 1 "$([[ "$out" == *"link"* ]] && echo 1 || echo 0)"

# --- installers (offline: AINST_SRC points at local repos) ---
SUPER="$(cd "$ROOT/.." && pwd)"
function mkrepo {
    # mkrepo <dir> [file...]: repo with the given (relative) files
    local d=$1; shift
    git_q init -q -b main "$d"
    local f
    for f in "$@"; do mkdir -p "$d/$(dirname "$f")"; echo x > "$d/$f"; done
    [[ $# -eq 0 ]] && echo x > "$d/README"
    git -C "$d" add -A; git_q -C "$d" commit -q -m init
}
function inst {
    # inst <home> <installer> <src> [args]: run an installer in a throwaway HOME
    local h=$1 i=$2 src=$3; shift 3
    HOME=$h XDG_CONFIG_HOME="" ASH_ROOT="$ROOT" AINST_SRC="$src" bash "$i" "$@" </dev/null >/dev/null 2>&1
}

if [[ -f "$SUPER/anomux/install.sh" ]]; then
    mkrepo "$T/r-mux"
    H="$T/h1"; mkdir -p "$H"
    unset XDG_CONFIG_HOME
    inst "$H" "$SUPER/anomux/install.sh" "$T/r-mux"; check "anomux fresh install" 0 $?
    check "anomux cloned" 1 "$([[ -d "$H/.config/tmux/.git" ]] && echo 1 || echo 0)"
    echo local > "$H/.config/tmux/mine"
    git_q -C "$T/r-mux" commit -q --allow-empty -m two
    inst "$H" "$SUPER/anomux/install.sh" "$T/r-mux"; check "anomux rerun" 0 $?
    check "anomux rerun keeps local file" 1 "$([[ -f "$H/.config/tmux/mine" ]] && echo 1 || echo 0)"
    check "anomux rerun pulled" 2 "$(git -C "$H/.config/tmux" rev-list --count HEAD)"
    check "anomux rerun no backup" 0 "$([[ -e "$H/.config/tmux.bak" ]] && echo 1 || echo 0)"

    H="$T/h2"; mkdir -p "$H/.config/tmux"; echo old > "$H/.config/tmux/old"
    inst "$H" "$SUPER/anomux/install.sh" "$T/r-mux"
    check "anomux backs up existing dir" 1 "$([[ -f "$H/.config/tmux.bak/old" ]] && echo 1 || echo 0)"

    H="$T/h3"; mkdir -p "$H"
    inst "$H" "$SUPER/anomux/install.sh" "$T/r-mux" --bogus; check "installer rejects unknown arg" 1 $?
    inst "$H" "$SUPER/anomux/install.sh" "$T/r-mux" -h; check "installer -h" 0 $?

    H="$T/h4"; mkdir -p "$H"
    HOME=$H XDG_CONFIG_HOME="$T/xdgc" ASH_ROOT="$ROOT" AINST_SRC="$T/r-mux" bash "$SUPER/anomux/install.sh" </dev/null >/dev/null 2>&1
    check "installer honors XDG_CONFIG_HOME" 1 "$([[ -d "$T/xdgc/tmux/.git" ]] && echo 1 || echo 0)"
fi

if [[ -f "$SUPER/anonv/install.sh" ]]; then
    mkrepo "$T/r-nv"
    H="$T/h5"; mkdir -p "$H"
    inst "$H" "$SUPER/anonv/install.sh" "$T/r-nv"; check "anonv fresh install" 0 $?
    check "anonv init.lua" "require('anonv')" "$(cat "$H/.config/nvim/init.lua")"
    inst "$H" "$SUPER/anonv/install.sh" "$T/r-nv"
    check "anonv rerun leaves no init.lua-bak" 0 "$([[ -e "$H/.config/nvim/init.lua-bak" ]] && echo 1 || echo 0)"
    H="$T/h6"; mkdir -p "$H/.config/nvim"; echo "foreign" > "$H/.config/nvim/init.lua"
    inst "$H" "$SUPER/anonv/install.sh" "$T/r-nv"
    check "anonv backs up foreign init.lua" foreign "$(cat "$H/.config/nvim/init.lua-bak")"
fi

if [[ -f "$SUPER/anosway/install.sh" ]]; then
    mkrepo "$T/r-sway" plugins/waybar/c plugins/swaylock/c plugins/swaync/c
    H="$T/h7"; mkdir -p "$H"
    inst "$H" "$SUPER/anosway/install.sh" "$T/r-sway"; check "anosway fresh install" 0 $?
    check "anosway waybar link" "$H/.config/sway/plugins/waybar" "$(readlink "$H/.config/waybar")"
    check "anosway swaylock link" "$H/.config/sway/plugins/swaylock" "$(readlink "$H/.swaylock")"
    inst "$H" "$SUPER/anosway/install.sh" "$T/r-sway"; check "anosway rerun" 0 $?
    check "anosway rerun no link backups" 0 "$([[ -e "$H/.config/waybar.bak" ]] && echo 1 || echo 0)"
fi

mkrepo "$T/r-ash" ash.conf.defaults
H="$T/h8"; mkdir -p "$H"
inst "$H" "$ROOT/install" "$T/r-ash"; check "ash fresh install" 0 $?
check "ash conf copied" 1 "$([[ -f "$H/.config/ash/ash.conf" ]] && echo 1 || echo 0)"
check "ash plugins dir" 1 "$([[ -d "$H/.config/ash/plugins" ]] && echo 1 || echo 0)"
echo custom > "$H/.config/ash/ash.conf"
inst "$H" "$ROOT/install" "$T/r-ash"
check "ash rerun keeps conf" custom "$(cat "$H/.config/ash/ash.conf")"
inst "$H" "$ROOT/install" "$T/r-ash" -c
check "ash -c resets conf" 1 "$([[ "$(cat "$H/.config/ash/ash.conf")" == x ]] && echo 1 || echo 0)"

rm -rf "$T"
echo "passed: $PASS, failed: $FAIL"
[[ $FAIL -eq 0 ]]
