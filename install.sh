#!/bin/bash

# Installation script for backup-sync

set -e  # Exit on error

# Always run from the project root (where this script lives)
cd "$(dirname "${BASH_SOURCE[0]}")"

echo "Installing backup-sync..."

# Installation paths
INSTALL_BIN="/usr/local/bin"
INSTALL_SHARE="/usr/local/share/backup-sync"
INSTALL_DOC="/usr/local/share/doc/backup-sync"
# When run through sudo, target the invoking user's home, not /root
TARGET_USER="${SUDO_USER:-$USER}"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
TARGET_HOME="${TARGET_HOME:-$HOME}"
USER_CONF_DIR="$TARGET_HOME/.config/bsync"

# Check if running with appropriate privileges for system install
if [[ ! -w "$INSTALL_BIN" ]]; then
    echo "Error: Cannot write to $INSTALL_BIN. Please run with sudo." >&2
    exit 1
fi

# Create installation directories
echo "Creating installation directories..."
mkdir -p "$INSTALL_BIN"
mkdir -p "$INSTALL_SHARE/src"
mkdir -p "$INSTALL_DOC"
mkdir -p "$USER_CONF_DIR"

# Install binary
echo "Installing binary to $INSTALL_BIN..."
install -m 755 bin/bsync "$INSTALL_BIN/bsync"

# Install source files
echo "Installing source files to $INSTALL_SHARE..."
rm -rf "${INSTALL_SHARE:?}/src"   # no stale file from a previous version
mkdir -p "$INSTALL_SHARE/src"
cp -r src/* "$INSTALL_SHARE/src/"
find "$INSTALL_SHARE/src" -type f -exec chmod 644 {} \;
find "$INSTALL_SHARE/src" -type d -exec chmod 755 {} \;

# Install documentation
echo "Installing documentation to $INSTALL_DOC..."
cp -r docs/* "$INSTALL_DOC/"
install -m 644 README.md LICENSE "$INSTALL_DOC/"

# Install configuration templates (only if they don't exist)
if [[ ! -f "$USER_CONF_DIR/bsync.conf" ]]; then
    echo "Installing configuration template to $USER_CONF_DIR..."
    install -m 644 bsync.conf "$USER_CONF_DIR/bsync.conf"
    echo "  -> Created $USER_CONF_DIR/bsync.conf"
else
    echo "  -> Configuration file already exists, skipping"
fi

if [[ ! -f "$USER_CONF_DIR/FileSync.conf" ]]; then
    install -m 644 FileSync.conf.example "$USER_CONF_DIR/FileSync.conf"
    echo "  -> Created $USER_CONF_DIR/FileSync.conf (template)"
else
    echo "  -> FileSync.conf already exists, skipping"
fi

# Config files must belong to the user, not root
chown -R "$TARGET_USER": "$USER_CONF_DIR"

echo ""
echo "Installation complete!"
echo ""
echo "Configuration files:"
echo "  - $USER_CONF_DIR/bsync.conf"
echo "  - $USER_CONF_DIR/FileSync.conf"
echo ""
echo "You can now run: bsync --help"

