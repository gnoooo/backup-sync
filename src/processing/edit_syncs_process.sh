#!/bin/bash

# To edit the sync configurations (basically just open the config file into the editor)

# Sources
source "$HOME/Documents/coding/backup-sync/bsync.conf" # to change to ~/.config/bsync/bsync.conf later
source "$SRC_PATH/print_format.sh"

# open the config file in the editor
edit_syncs() {
    local editor="${EDITOR:-vi}"  
    change_color "$YELLOW$BOLD"
    echo "Opening sync configuration file in editor ($editor)..."
    change_color "$RESET"

    $editor "$SYNC_FILE"
    if [[ $? -ne 0 ]]; then
        echo -e "${RED}${BOLD}Error:${RESET} ${RED}Failed to open the configuration file in the editor.${RESET}"
        exit 1
    fi
}