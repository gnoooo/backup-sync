#!/bin/bash

# Installation script for backup-sync

set -e  # Exit on error

# Always run from the project root (where this script lives)
cd "$(dirname "${BASH_SOURCE[0]}")"

echo "Installing backup-sync..."

# Installation paths: PREFIX=/usr/local by default (needs sudo),
# PREFIX=~/.local for a user install without sudo
PREFIX="${PREFIX:-/usr/local}"
INSTALL_BIN="$PREFIX/bin"
INSTALL_SHARE="$PREFIX/share/backup-sync"
INSTALL_DOC="$PREFIX/share/doc/backup-sync"
# Through sudo, the configuration belongs to the user who ran sudo, not root
if [[ -n "${SUDO_USER:-}" ]]; then
    TARGET_USER="$SUDO_USER"
    TARGET_HOME="$(getent passwd "$SUDO_USER" | cut -d: -f6)"
else
    TARGET_USER="$(id -un)"
    TARGET_HOME="$HOME"
fi
USER_CONF_DIR="$TARGET_HOME/.config/bsync"

# Check that the prefix can be written
mkdir -p "$INSTALL_BIN" 2>/dev/null || true
if [[ ! -w "$INSTALL_BIN" ]]; then
    echo "Error: Cannot write to $INSTALL_BIN. Run with sudo, or choose another prefix: PREFIX=~/.local ./install.sh" >&2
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
case ":$PATH:" in
    *":$INSTALL_BIN:"*) echo "You can now run: bsync --help" ;;
    *) echo "Add $INSTALL_BIN to your PATH, then run: bsync --help" ;;
esac

