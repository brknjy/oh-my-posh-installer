#!/usr/bin/env bash
# Oh My Posh Installer Script
# Downloads, verifies, and installs the oh-my-posh binary and themes.
# Supports dry-run mode, existing installation detection, and optional sourcing of ~/.bashrc.

#######################################################################################################################


# How to use the script:
#
# Dry-run (download + verify only; shows detection info and cleans up tmpdir):
#   DRY_RUN=1 OMP_TAG=v27.5.2 bash oh-my-posh-installer.sh
#
# Real install for tag v27.5.2 (interactive if replacing):
#   OMP_TAG=v27.5.2 bash oh-my-posh-installer.sh
#
# Real install, skip automatic sourcing of ~/.bashrc (safer):
#   bash oh-my-posh-installer.sh --no-restart
#   or: NO_RESTART=1 OMP_TAG=v27.5.2 bash oh-my-posh-installer.sh
#
# Opt-in restart (source ~/.bashrc) after install:
#   bash oh-my-posh-installer.sh --restart
#   or: RESTART=1 OMP_TAG=v27.5.2 bash oh-my-posh-installer.sh
#
# Behavior summary (existing install present):
#   DRY_RUN=1: shows detected version, does not replace, removes tmpdir.
#   No flags: prints detected version, prompts "Overwrite existing installation? [y/N]".
#     - Answer Y: creates backup at ~/.local/bin/oh-my-posh.bak.<timestamp>, replaces binary, removes tmpdir.
#     - Answer N: aborts and cleans the temp directory.
#   --restart or RESTART=1: after successful install the script will attempt to source ~/.bashrc.

# For a dry run (download and verify only), set DRY_RUN=1 in the environment:
# DRY_RUN=1 OMP_TAG=v27.5.2 bash /home/breakinjay/.brknjay/scripts/bash/oh-my-posh-installer/oh-my-posh-installer.sh

# To run the real install script and not a dry run, execute:
# OMP_TAG=v27.5.2 bash /home/breakinjay/.brknjay/scripts/bash/oh-my-posh-installer/oh-my-posh-installer.sh

######################################################################################################################


# Create local bin if missing
mkdir -p ~/.local/bin

# detect platform/arch as in your script
OS=$(uname -s | tr '[:upper:]' '[:lower:]')
ARCH=$(uname -m)
case "$ARCH" in
  x86_64) ARCH="amd64" ;;
  aarch64) ARCH="arm64" ;;
esac

# --- Download / verify / install (DRY_RUN-friendly) ---
# TAG can be provided via env OMP_TAG, or a script variable OMP_VER; default to 'latest'
TAG="${OMP_VER:-${OMP_TAG:-latest}}"

# Detect if the script is being sourced. If so, use 'return' instead of 'exit'.
if [ "${BASH_SOURCE[0]}" != "${0}" ]; then
  IS_SOURCED=1
else
  IS_SOURCED=0
fi

quit() {
  code=${1:-0}
  if [ "$IS_SOURCED" -eq 1 ]; then
    return "$code"
  else
    exit "$code"
  fi
}

# Logging setup
LOG_DIR="$HOME/.brknjay/logs"
mkdir -p "$LOG_DIR"
LOGFILE="$LOG_DIR/oh-my-posh-installer.log"
log() {
  level=${2:-INFO}
  printf '%s [%s] %s\n' "$(date -u +"%Y-%m-%dT%H:%M:%SZ")" "$level" "$1" >> "$LOGFILE"
}
log "Starting oh-my-posh installer (TAG=${TAG})"
# Parse simple CLI flags: --force to overwrite without prompt (also honor FORCE=1 env)
FORCE=${FORCE:-}
RESTART=${RESTART:-}
NO_RESTART=${NO_RESTART:-}
while [ "$#" -gt 0 ]; do
  case "$1" in
    --force) FORCE=1; shift ;;
    --restart) RESTART=1; shift ;;
    --no-restart) NO_RESTART=1; shift ;;
  --help) echo "Usage: $0 [--force] [--restart] (or set FORCE=1 RESTART=1)"; quit 0 ;;
    *) shift ;;
  esac
done

# Asset names in releases are plain executables like 'posh-linux-amd64' (no .tar.gz)
ASSET_NAME="posh-${OS}-${ARCH}"
ASSET_URL="https://github.com/JanDeDobbeleer/oh-my-posh/releases/download/${TAG}/${ASSET_NAME}"
CHECKSUM_URL="https://github.com/JanDeDobbeleer/oh-my-posh/releases/download/${TAG}/checksums.txt"

TMPDIR="/tmp/omp-install"
mkdir -p "$TMPDIR"

echo "⬇️  Downloading ${ASSET_NAME} from ${TAG}..."
log "Downloading ${ASSET_NAME} from ${ASSET_URL}"
if curl -fsSL -o "$TMPDIR/${ASSET_NAME}" "$ASSET_URL"; then
  log "Downloaded ${ASSET_NAME} to ${TMPDIR}/${ASSET_NAME}"
else
  echo "❌ Failed to download ${ASSET_URL}"
  log "Failed to download ${ASSET_URL}" ERROR
  quit 1
fi

echo "⬇️  Downloading checksums.txt (if available)..."
log "Downloading checksums from ${CHECKSUM_URL}"
curl -fsSL -o "$TMPDIR/checksums.txt" "$CHECKSUM_URL" || { log "No checksums.txt found at ${CHECKSUM_URL}" INFO; }

# Verify checksum by comparing expected value from checksums.txt to the downloaded file
if [ -s "$TMPDIR/checksums.txt" ] && grep -q "${ASSET_NAME}" "$TMPDIR/checksums.txt"; then
  EXPECTED=$(grep " ${ASSET_NAME}$" "$TMPDIR/checksums.txt" | awk '{print $1}')
  if [ -z "$EXPECTED" ]; then
    echo "⚠️ Could not parse expected checksum for ${ASSET_NAME}."
    VERIFY_STATUS=1
  else
    ACTUAL=$(sha256sum "$TMPDIR/${ASSET_NAME}" | awk '{print $1}')
    if [ "$EXPECTED" = "$ACTUAL" ]; then
      echo "✅ Checksum matched for ${ASSET_NAME}"
      log "Checksum matched for ${ASSET_NAME}"
      VERIFY_STATUS=0
    else
      echo "❌ Checksum mismatch for ${ASSET_NAME}" >&2
      echo "expected: $EXPECTED" >&2
      echo "actual:   $ACTUAL" >&2
      log "Checksum mismatch for ${ASSET_NAME}: expected $EXPECTED actual $ACTUAL" ERROR
      VERIFY_STATUS=2
    fi
  fi
else
  echo "⚠️ No checksums.txt entry found for ${ASSET_NAME} — skipping checksum verification."
  VERIFY_STATUS=0
fi

if [ $VERIFY_STATUS -ne 0 ]; then
  echo "❌ Checksum verification failed. Aborting."
  log "Checksum verification failed for ${ASSET_NAME}" ERROR
  rm -rf "$TMPDIR"
  quit 1
fi

# Installation path
INSTALL_PATH="$HOME/.local/bin/oh-my-posh"

# If an existing installation is present, print its version
if [ -f "$INSTALL_PATH" ]; then
  CURRENT_VERSION=$("$INSTALL_PATH" --version 2>/dev/null || true)
  if [ -z "$CURRENT_VERSION" ]; then
    CURRENT_VERSION=$("$INSTALL_PATH" version 2>/dev/null || true)
  fi
  CURRENT_VERSION=${CURRENT_VERSION:-"(unknown)"}
  echo "ℹ️  Detected existing installation at ${INSTALL_PATH}: ${CURRENT_VERSION}"
  if [ -n "$DRY_RUN" ] && [ "$DRY_RUN" != "0" ]; then
    echo "ℹ️  DRY_RUN set — not replacing existing installation. Temporary files are in ${TMPDIR}."
    log "DRY_RUN active — skipping replacement of existing installation" INFO
    rm -rf "$TMPDIR"
    quit 0
  fi

    if [ -n "$FORCE" ]; then
      BACKUP_PATH="${INSTALL_PATH}.bak.$(date +%s)"
      mv "$INSTALL_PATH" "$BACKUP_PATH" || { echo "❌ Failed to back up existing installation."; rm -rf "$TMPDIR"; log "Failed to back up existing installation" ERROR; quit 1; }
      echo "📦 Existing installation backed up to ${BACKUP_PATH}"
      log "Backed up existing installation to ${BACKUP_PATH}"
    else
    # Ask user for confirmation
    read -r -p "Overwrite existing installation? [y/N]: " yn
    case "$yn" in
      [Yy]*)
  BACKUP_PATH="${INSTALL_PATH}.bak.$(date +%s)"
  mv "$INSTALL_PATH" "$BACKUP_PATH" || { echo "❌ Failed to back up existing installation."; rm -rf "$TMPDIR"; log "Failed to back up existing installation" ERROR; quit 1; }
  echo "📦 Existing installation backed up to ${BACKUP_PATH}"
  log "Backed up existing installation to ${BACKUP_PATH}"
        ;;
      *)
        echo "Aborting — existing installation not replaced. Temporary files are in ${TMPDIR}."
        exit 0
        ;;
    esac
  fi
fi

# Install: if DRY_RUN is set we only download and verify. Otherwise move into place.
if [ -n "$DRY_RUN" ] && [ "$DRY_RUN" != "0" ]; then
  echo "ℹ️  DRY_RUN set — downloaded to $TMPDIR/${ASSET_NAME}. Installation skipped."
  log "DRY_RUN active — installation skipped after download" INFO
  rm -rf "$TMPDIR"
  quit 0
fi

echo "📦 Installing to ${INSTALL_PATH}"
log "Installing ${ASSET_NAME} to ${INSTALL_PATH}"
mv "$TMPDIR/${ASSET_NAME}" "$INSTALL_PATH" || { echo "❌ Failed to move binary to ${INSTALL_PATH}"; rm -rf "$TMPDIR"; log "Failed to move binary to ${INSTALL_PATH}" ERROR; quit 1; }
chmod +x "$INSTALL_PATH"
echo "✅ Installed ${INSTALL_PATH}"
log "Installed ${INSTALL_PATH}"

# Clean up temporary files
rm -rf "$TMPDIR"

# --- Themes installation ---
# Create themes dir
THEMES_DIR="$HOME/.ohmyposh"
mkdir -p "$THEMES_DIR"

# Download themes.zip from the same release tag
THEMES_ZIP_URL="https://github.com/JanDeDobbeleer/oh-my-posh/releases/download/${TAG}/themes.zip"
THEMES_TMP="$THEMES_DIR/themes.zip"

echo "⬇️  Downloading themes.zip from ${TAG}..."
if curl -fsSL -o "$THEMES_TMP" "$THEMES_ZIP_URL"; then
  echo "⬇️  Extracting themes to ${THEMES_DIR}..."
  # prefer unzip, fall back to python if unzip missing
  if command -v unzip >/dev/null 2>&1; then
    unzip -o "$THEMES_TMP" -d "$THEMES_DIR" >/dev/null 2>&1 || { echo "❌ Failed to unzip themes.zip"; rm -f "$THEMES_TMP"; }
  else
    # python fallback
  # pass zip path and dest as argv to python
  python3 - "$THEMES_TMP" "$THEMES_DIR" <<'PY' || true
import zipfile,sys
try:
  with zipfile.ZipFile(sys.argv[1],'r') as z:
    z.extractall(sys.argv[2])
except Exception as e:
  print('unzip failed:',e,file=sys.stderr); sys.exit(1)
PY
  fi
  # remove the downloaded zip
  rm -f "$THEMES_TMP"
else
  echo "⚠️ Failed to download themes.zip from ${THEMES_ZIP_URL}. Skipping themes installation."
fi

# Theme selection (configurable via env OMP_THEME)
OMP_THEME="${OMP_THEME:-jandedobbeleer.omp.json}"

# Add eval line to ~/.bashrc if missing and not in DRY_RUN
# Theme selection (configurable via env OMP_THEME)
OMP_THEME="${OMP_THEME:-jandedobbeleer.omp.json}"

# Add eval line to ~/.bashrc if missing and not in DRY_RUN
# Note: themes.zip extracts directly into ~/.ohmyposh (not nested in ~/.ohmyposh/themes/)
INIT_LINE="eval \"\$(oh-my-posh init bash --config ~/.ohmyposh/${OMP_THEME})\""
if [ -n "$DRY_RUN" ] && [ "$DRY_RUN" != "0" ]; then
  echo "ℹ️  DRY_RUN set — skipping modification of ~/.bashrc and restart/sourcing."
  exit 0
fi

if ! grep -Fxq "$INIT_LINE" "$HOME/.bashrc" 2>/dev/null; then
  echo "$INIT_LINE" >> "$HOME/.bashrc"
  echo "✅ Added oh-my-posh init line to ~/.bashrc"
else
  echo "ℹ️  ~/.bashrc already contains oh-my-posh init line."
fi

# Restart/sourcing behavior: opt-in via --restart / RESTART=1; opt-out via --no-restart / NO_RESTART=1
if [ -n "$NO_RESTART" ] && [ "$NO_RESTART" != "0" ]; then
  echo "ℹ️  NO_RESTART set — skipping automatic sourcing of ~/.bashrc."
  echo "To apply the changes now, run: source ~/.bashrc"
  echo "Or open a new shell to pick up the changes."
  exit 0
fi

if [ -n "$RESTART" ] && [ "$RESTART" != "0" ]; then
  echo "🔁 Sourcing ~/.bashrc to apply oh-my-posh (or open a new shell to pick changes up)..."
  if source "$HOME/.bashrc"; then
    echo "✅ Sourced ~/.bashrc"
  else
    echo "⚠️ Failed to source ~/.bashrc — you may need to start a new shell or run: source ~/.bashrc"
  fi
else
  echo "ℹ️  Installation complete. To apply oh-my-posh, run: source ~/.bashrc or start a new shell."
fi

exit 0