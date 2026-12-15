#!/bin/bash

# Uninstallation script for backup-sync

set -e  # Exit on error

echo "Uninstalling backup-sync..."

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
    echo "Error: Cannot write to $INSTALL_BIN. Run with sudo, or choose another prefix: PREFIX=~/.local ./uninstall.sh" >&2
    exit 1
fi

# Remove binary
if [[ -f "$INSTALL_BIN/bsync" ]]; then
    echo "Removing binary from $INSTALL_BIN..."
    rm -f "$INSTALL_BIN/bsync"
fi

# Remove source files
if [[ -d "$INSTALL_SHARE" ]]; then
    echo "Removing source files from $INSTALL_SHARE..."
    rm -rf "$INSTALL_SHARE"
fi

# Remove documentation
if [[ -d "$INSTALL_DOC" ]]; then
    echo "Removing documentation from $INSTALL_DOC..."
    rm -rf "$INSTALL_DOC"
fi

# Ask before removing user configuration
if [[ -d "$USER_CONF_DIR" ]]; then
    echo ""
    read -p "Remove user configuration in $USER_CONF_DIR? [y/N] " -n 1 -r
    echo ""
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        echo "Removing user configuration..."
        rm -rf "$USER_CONF_DIR"
    else
        echo "Keeping user configuration in $USER_CONF_DIR"
    fi
fi

echo ""
echo "Uninstallation complete!"
