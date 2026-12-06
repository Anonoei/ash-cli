#!/bin/bash
# Scaffold for an ash extra's `ash/main`.
#
#   EXTRA_NAME=anomux              # repo name, used for function prefix + URLs
#   EXTRA_TITLE=AnoMUX             # display name
#   EXTRA_DEST="${XDG_CONFIG_HOME:-$HOME/.config}/tmux"
#   EXTRA_CMDS=("l|link;link_plugins")   # optional extra commands
#   function _extra_anomux_deps { ... }  # optional, run by `deps`
#   function _extra_anomux_link { ... }  # one per EXTRA_CMDS entry
#   source "$ASH_ROOT/lib/extra.sh" "$@"
#
# Provides help, install, uninstall, update and deps.

source "${ASH_ROOT}/lib/common.sh"

function _ash_scaffold_hook {
    # run _extra_<name>_<cmd> if defined
    local fn="_extra_${EXTRA_NAME}_$1"
    shift
    declare -F "$fn" &>/dev/null && "$fn" "$@"
}

function _ash_scaffold_help {
    echo "Usage:  anonoei/${EXTRA_NAME} COMMAND"
    echo ""
    echo "Helper for ${EXTRA_TITLE}"
    echo ""
    echo "Commands:"
    local items=(
        "h|help;show_this_message"
        "i|install;install_${EXTRA_TITLE}"
        "U|uninstall;uninstall_${EXTRA_TITLE}"
        "u|update;update_${EXTRA_TITLE}"
        "d|deps;install_dependencies"
        "${EXTRA_CMDS[@]}"
    )
    _ash_fmt_help_items "${items[@]}"
    echo ""
}

function _ash_scaffold_run {
    if [[ $# -eq 0 ]]; then
        _ash_scaffold_help
        return
    fi
    local cmd=$1
    shift
    case $cmd in
        h|help)
            _ash_scaffold_help
            ;;
        i|install)
            $SHELL <(curl -sS "$(ash_gh_raw "$EXTRA_NAME" install.sh)") "$@"
            ;;
        U|uninstall)
            echo "Uninstalling..."
            command rm -rf "$EXTRA_DEST"
            echo "${EXTRA_TITLE} has been uninstalled!"
            ;;
        u|update)
            ash git_update "$EXTRA_DEST"
            ;;
        d|deps)
            if declare -F "_extra_${EXTRA_NAME}_deps" &>/dev/null; then
                "_extra_${EXTRA_NAME}_deps"
            else
                echo "${EXTRA_TITLE} has no dependencies"
            fi
            ;;
        *)
            local entry short long
            for entry in "${EXTRA_CMDS[@]}"; do
                IFS='|;' read -r short long _ <<<"$entry"
                if [[ "$cmd" == "$short" || "$cmd" == "$long" ]]; then
                    "_extra_${EXTRA_NAME}_${long}" "$@"
                    return
                fi
            done
            _ash_fmt_help_unk "$EXTRA_NAME" "$cmd" "$@"
            ;;
    esac
}

_ash_scaffold_run "$@"
