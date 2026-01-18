#!/bin/bash

# List all labels from the sync configuration file

# Sources
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$PROJECT_ROOT/src/conf_parsing.sh"
source "$PROJECT_ROOT/src/print_format.sh"

list_labels() {
    # List all labels from the configuration
    parse_conf "$SYNC_FILE"
    change_color "$BOLD"
    echo "Available labels:"
    change_color "$RESET"
    
    declare -a unique_labels
    get_unique_labels unique_labels
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Found ${#unique_labels[@]} unique labels."

    for label in "${unique_labels[@]}"; do
        # Count how many times this label appears
        declare -a matching_labels
        get_labels_by_name "$label" matching_labels
        [[ $VERBOSE -eq 1 ]] && echo "(verbose) Found ${#matching_labels[@]} matching labels for '$label'."
        
        if [[ ${#matching_labels[@]} -gt 1 ]]; then
            echo -e " ${CYAN}>>>${RESET} $label (${#matching_labels[@]})"
        else
            echo -e " ${CYAN}>>>${RESET} $label"
        fi
    done
}