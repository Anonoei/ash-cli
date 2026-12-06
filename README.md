# ASH
 *nix CLI helper

```
        ___  _____ __  __
       /   |/ ___// / / /
      / /| |\__ \/ /_/ /
     / ___ |__/ / __  /
    /_/  |_|___/_/ /_/
```

# Install
 1. Ensure you have `curl` and `git` installed
 2. Run `$SHELL <(curl -sS https://raw.githubusercontent.com/anonoei/ash-cli/main/install)`
 3. Add ASH to your shell's RC file

## Install modes
- **Dotfiles checkout** (`./install.sh`): symlinks each submodule into place (`~/.local/ash`, `~/.local/anosh/src`, `~/.config/sway`, ...). `ash update` skips these and tells you to run `./update.sh`.
- **Standalone**: each repo has its own installer (`curl -sS <raw install> | bash`) that clones it. The installers share helpers from `ash-cli/lib/common.sh`, using the installed copy or fetching it.

## Shared pieces (ash-cli)
- `lib/common.sh`: `ash_backup_and_link`, `ash_backup_path`, `ash_git_clone_or_update`, `ash_require`, `ash_pkgman`, `ash_gh_url`/`ash_gh_raw` (set `ASH_GH_ORG` to use a fork).
- `lib/extra.sh`: scaffold for an extra's `ash/main` (help/install/uninstall/update/deps).
- `ash update [--all]`: fast-forward only; skips dirty trees and dotfiles-managed checkouts.
- `ash-cli/tests/run.sh`: dependency-free test runner.

## anosh dependencies
Shell startup no longer installs anything. Run `ash x anonoei/anosh deps` (the installer does this) to fetch starship, zoxide, atuin, navi and base packages. Set `ANOSH_NAVI_VERSION` to pick a navi release.
