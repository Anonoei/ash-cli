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

## Shared pieces 
- `lib/common.sh`: `ash_backup_and_link`, `ash_backup_path`, `ash_git_clone_or_update`, `ash_require`, `ash_pkgman`, `ash_gh_url`/`ash_gh_raw` (set `ASH_GH_ORG` to use a fork).
- `lib/extra.sh`: scaffold for an extra's `ash/main` (help/install/uninstall/update/deps).
- `ash update [--all]`: fast-forward only; skips dirty trees and dotfiles-managed checkouts.
- `tests/run.sh`: dependency-free test runner.
