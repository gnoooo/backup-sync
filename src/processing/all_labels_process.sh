#!/bin/bash

# Process sync for all labels (full backup mode)

# Sources
source "$SRC_PATH/processing/label_process.sh"

# main sync all processing function
all_labels_process() {
    parse_conf "$SYNC_FILE"
    
    # Initialize snapshot datetime ONCE for the entire session
    export SNAPSHOT_DATETIME=$(date +"%Y-%m-%d_%H-%M-%S")
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Initialized snapshot datetime: $SNAPSHOT_DATETIME"
    
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Starting full backup (all labels)"
    
    # Get all unique labels
    declare -a unique_labels
    get_unique_labels unique_labels
    
    if [[ ${#unique_labels[@]} -eq 0 ]]; then
        echo -e "${YELLOW}No labels found in configuration${RESET}"
        return 0
    fi
    
    echo -e "${BLUE}${BOLD}Full Backup Mode${RESET}"
    echo -e "Syncing ${GREEN}${#unique_labels[@]}${RESET} labels: ${unique_labels[*]}"
    echo ""
    
    # Sync each label with is_full_backup=1
    local -a failed_labels=()
    for label_name in "${unique_labels[@]}"; do
        echo -e "${CYAN}━━━ Syncing label: ${BOLD}$label_name${RESET} ${CYAN}━━━${RESET}"
        
        declare -a matching_labels
        get_labels_by_name "$label_name" matching_labels
        
        for indexed_label in "${matching_labels[@]}"; do
            # Call execute_sync from label_process.sh but with full backup mode
            IS_FULL_BACKUP=1 execute_sync "$indexed_label" || failed_labels+=("$indexed_label")
        done
        echo ""
    done

    # finalize the snapshot of each destination (rename + rotation), only
    # once all its labels are done: a failure never removes a good snapshot
    local base
    for base in "${!SNAPSHOT_RESULTS[@]}"; do
        finalize_snapshot "$base" "$NB_SNAPSHOTS" || true
    done
    [[ ${#SNAPSHOT_RESULTS[@]} -gt 0 ]] && echo ""

    if [[ ${#failed_labels[@]} -gt 0 ]]; then
        echo -e "${RED}${BOLD}> Full backup finished with ${#failed_labels[@]} error(s):${RESET} ${failed_labels[*]}" >&2
        return 1
    fi
    echo -e "${GREEN}${BOLD}> Full backup completed!${RESET}"
}