#!/bin/bash

# Uninstallation script for backup-sync

set -e  # Exit on error

echo "Uninstalling backup-sync..."

# Installation paths
INSTALL_BIN="/usr/local/bin"
INSTALL_SHARE="/usr/local/share/backup-sync"
INSTALL_DOC="/usr/local/share/doc/backup-sync"
# When run through sudo, target the invoking user's home, not /root
TARGET_USER="${SUDO_USER:-$USER}"
TARGET_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
TARGET_HOME="${TARGET_HOME:-$HOME}"
USER_CONF_DIR="$TARGET_HOME/.config/bsync"

# Check if running with appropriate privileges for system uninstall
if [[ ! -w "$INSTALL_BIN" ]]; then
    echo "Error: Cannot write to $INSTALL_BIN. Please run with sudo." >&2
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
