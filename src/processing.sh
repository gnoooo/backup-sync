#!/bin/bash

# Script to process sync operations based on parsed configurations

# Sources
source "$HOME/Documents/coding/backup-sync/bsync.conf" # to change to ~/.config/bsync/bsync.conf later
source "$SRC_PATH/conf_parsing.sh"
source "$SRC_PATH/args_parsing.sh"

source "$SRC_PATH/processing/list_labels_process.sh"
source "$SRC_PATH/processing/all_labels_process.sh"
source "$SRC_PATH/processing/label_process.sh"
source "$SRC_PATH/processing/add_sync_process.sh"
source "$SRC_PATH/processing/edit_syncs_process.sh"
source "$SRC_PATH/processing/parse_conf_process.sh"

# main process 
main_process() {
    if [[ $LIST_LABELS -eq 1 ]]; then
        # List all labels
        list_labels

        if [[ $ADD_SYNC -eq 1 ]]; then
            echo ""
            add_sync
        fi
        exit 0
        
    elif [[ $ALL_LABELS -eq 1 ]]; then
        # Process sync for all labels
        all_labels_process
        exit 0

    elif [[ -n "$LABEL" ]]; then
        # Process sync for the given label
        label_process
        exit 0

    elif [[ $ADD_SYNC -eq 1 ]]; then
        # Add a new sync configuration
        add_sync

    elif [[ $EDIT_SYNCS -eq 1 ]]; then
        # Edit existing sync configurations
        edit_syncs

    elif [[ $PARSE_CONF -eq 1 ]]; then
        # Just parse the configuration file and print its contents
        parse_conf_process
    fi
}