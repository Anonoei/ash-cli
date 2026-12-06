#!/bin/bash
# Shared helpers for ash-cli, anosh and the ano* installers.
# Safe to source more than once.
#
# Path conventions (env overrides):
#   XDG_CONFIG_HOME  config root, default $HOME/.config
#   ASH_PREFIX       install prefix for ash/anosh, default $HOME/.local
#   ASH_GH_ORG       GitHub org for clone/raw URLs, default anonoei

# GitHub org used for clone/raw URLs; override to use a fork.
: "${ASH_GH_ORG:=anonoei}"

function ash_gh_url {
    # $1 = repo name -> https clone URL
    echo "https://github.com/${ASH_GH_ORG}/$1"
}

function ash_gh_raw {
    # $1 = repo name, $2 = path in repo, $3 = branch (default main)
    echo "https://raw.githubusercontent.com/${ASH_GH_ORG}/$1/${3:-main}/$2"
}

function ash_has {
    command -v "$1" &>/dev/null
}

function ash_require {
    # ash_require <cmd>... : fail if any command is missing
    local c
    for c in "$@"; do
        if ! ash_has "$c"; then
            echo "Missing required package: $c" >&2
            return 1
        fi
    done
}

function ash_backup_and_link {
    # $1 = source (target of the link), $2 = link path
    # Idempotent: a correct link is left alone, a wrong link is replaced, and a
    # real file/dir is moved to "<path>.bak" (replacing any older backup).
    local src=$1 dest=$2
    if [[ $# -lt 2 ]]; then
        echo "ash_backup_and_link <source> <link path>" >&2
        return 1
    fi
    if [[ -L "$dest" ]]; then
        if [[ "$(readlink "$dest")" == "$src" ]]; then
            return 0
        fi
        rm "$dest"
    elif [[ -e "$dest" ]]; then
        rm -rf "${dest}.bak"
        mv "$dest" "${dest}.bak"
    fi
    mkdir -p "$(dirname "$dest")"
    ln -s "$src" "$dest"
}

function ash_is_git {
    # true if $1 is a git checkout (also submodules, where .git is a file)
    git -C "$1" rev-parse --git-dir &>/dev/null
}

function ash_git_clone_or_update {
    # $1 = url, $2 = destination
    local url=$1 dest=$2
    ash_require git || return 1
    if ash_is_git "$dest"; then
        git -C "$dest" pull --ff-only --quiet
    else
        git clone "$url" "$dest"
    fi
}

function ash_pkgman {
    # Print the first supported package manager found, or "unknown"
    local pkm
    for pkm in apt yum dnf zypper pacman portage slackpkg brew; do
        if ash_has "$pkm"; then
            echo "$pkm"
            return 0
        fi
    done
    echo "unknown"
}

function ash_backup_path {
    # $1 = path. Make room for a fresh install: a symlink is removed, a real
    # file/dir is moved to "<path>.bak" (replacing any older backup).
    local p=$1
    if [[ -L "$p" ]]; then
        rm "$p"
    elif [[ -e "$p" ]]; then
        rm -rf "${p}.bak"
        mv "$p" "${p}.bak"
    fi
}

# ---------------------------------------------------------------------------
# Installer skeleton shared by every ano* installer.
#
#   AINST_NAME=anomux  AINST_TITLE=AnoMUX
#   AINST_SRC="${AINST_SRC:-$(ash_gh_url anomux)}"   # env override for tests/forks
#   AINST_ROOT=...                                   # where it is installed
#   AINST_CLONE=...                                  # optional: git checkout path if not AINST_ROOT
#   AINST_BANNER=(...)                               # optional, lines printed first
#   function anomux_pre  { ash_backup_path "$AINST_ROOT"; }   # fresh installs only
#   function anomux_post { ...; }                             # every run, must be idempotent
#   function anomux_early / anomux_done                       # optional: after arg parsing / at the end
#   function anomux_arg  { case $1 in -x) ...; return 0;; esac; return 1; }  # optional
#   function anomux_help { echo "  -x ...."; }                                # optional
#   if [ "${BASH_SOURCE[0]}" -ef "$0" ]; then ash_installer_main "$@"; fi
#
# A fresh install backs up what is in the way and clones. An existing checkout
# is fast-forwarded in place, keeping local changes.
# ---------------------------------------------------------------------------

function _ash_inst_hook {
    local fn="${AINST_NAME}_$1"
    shift
    declare -F "$fn" &>/dev/null || return 127
    "$fn" "$@"
}

function ash_installer_help {
    echo "${AINST_TITLE} installer"
    echo ""
    echo "Arguments:"
    echo "  -h|--help..................show this message"
    _ash_inst_hook help
}

function ash_installer_parse {
    local arg
    for arg in "$@"; do
        case $arg in
            -h|--help)
                ash_installer_help
                exit 0
                ;;
            *)
                if ! _ash_inst_hook arg "$arg"; then
                    echo "Unknown argument! $arg" >&2
                    exit 1
                fi
                ;;
        esac
    done
}

function ash_installer_main {
    ash_installer_parse "$@"
    _ash_inst_hook early
    local line
    for line in "${AINST_BANNER[@]}"; do
        echo "$line"
    done
    ash_require git || exit 10

    local dest="${AINST_CLONE:-$AINST_ROOT}"

    if ash_is_git "$dest"; then
        echo "Updating ${AINST_TITLE}..."
        ash_git_clone_or_update "$AINST_SRC" "$dest" || exit 1
    else
        local rc=0
        _ash_inst_hook pre || rc=$?
        if [[ $rc -eq 127 ]]; then # no pre hook defined
            ash_backup_path "$dest"
        fi
        echo "Cloning ${AINST_TITLE}..."
        ash_git_clone_or_update "$AINST_SRC" "$dest" || exit 1
    fi
    _ash_inst_hook post
    _ash_inst_hook "done"
    return 0
}
