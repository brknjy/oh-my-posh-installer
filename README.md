oh-my-posh installer helper

This script installs the JanDeDobbeleer/oh-my-posh binary and themes for your shell.

Location
- Script: ./oh-my-posh-installer.sh

Quick usage
- Dry-run (download + verify only):
  DRY_RUN=1 OMP_TAG=v27.5.2 bash oh-my-posh-installer.sh

- Real install (interactive if replacing):
  OMP_TAG=v27.5.2 bash oh-my-posh-installer.sh

- Force overwrite (automatic backup created):
  FORCE=1 OMP_TAG=v27.5.2 bash oh-my-posh-installer.sh

- Opt-in restart (attempt to source ~/.bashrc in the current shell when sourced, or in the running script if executed with --restart/RESTART=1):
  bash oh-my-posh-installer.sh --restart
  or: RESTART=1 OMP_TAG=v27.5.2 bash oh-my-posh-installer.sh

Notes
- The script installs the platform binary to ~/.local/bin/oh-my-posh and downloads themes to ~/.ohmyposh.
- It verifies the binary against the release's checksums.txt.
- When replacing an existing installation, the script creates a timestamped backup at ~/.local/bin/oh-my-posh.bak.<timestamp>.
- The script appends an init line to ~/.bashrc to load the default theme (configurable via OMP_THEME). Appending is done safely only if the line does not already exist.
- Sourcing behavior: by default the script does NOT auto-source ~/.bashrc unless you pass --restart or set RESTART=1. This is safer for most users. If you run the script with `source ./oh-my-posh-installer.sh --restart`, it will apply changes to your current shell.

Safety
- The installer supports DRY_RUN=1 to test downloads and checksum verification without making changes.



