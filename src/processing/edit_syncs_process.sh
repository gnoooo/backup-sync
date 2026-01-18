#!/bin/bash

# To edit the sync configurations (basically just open the config file into the editor)

# Sources
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$PROJECT_ROOT/src/print_format.sh"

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