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
[[ "$(source "$T/ex/main" help)" == *"link"* ]]; check "scaffold help lists cmds" 0 $?

rm -rf "$T"
echo "passed: $PASS, failed: $FAIL"
[[ $FAIL -eq 0 ]]
