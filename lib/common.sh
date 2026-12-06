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

function ash_git_clone_or_update {
    # $1 = url, $2 = destination
    local url=$1 dest=$2
    ash_require git || return 1
    if [[ -d "$dest/.git" ]]; then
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
