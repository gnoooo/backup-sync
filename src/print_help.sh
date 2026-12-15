#!/bin/bash

# Sources
source "$SRC_PATH/print_format.sh"

# Script to print help messages

# Main help message
print_main_help() {
    echo -e "${BOLD}${BLUE}Usage:${RESET} bsync ${MAGENTA}[OPTIONS]${RESET}
       Without option, all labels are synced (full backup, timestamped snapshot).

${BOLD}${MAGENTA}Options:${RESET}
  ${CYAN}-l, --label <label>        ${RESET}Sync only this label (into dest/latest/)
  ${CYAN}-L, --list-labels          ${RESET}List all available sync labels
  ${CYAN}-C, --parse-conf           ${RESET}Show the parsed sync configuration
  ${CYAN}-a, --add-sync             ${RESET}Add a new sync configuration interactively
  ${CYAN}-e, --edit-syncs           ${RESET}Edit the sync configuration file
  ${CYAN}-n, --dry-run              ${RESET}Show what would be done without doing it
  ${CYAN}-v, --verbose              ${RESET}Enable verbose output
  ${CYAN}-h, --help                 ${RESET}Display this help message

${BOLD}${MAGENTA}Files:${RESET}
  Global settings: ${CONF_DIR:-~/.config/bsync}/bsync.conf
  Sync definitions: ${SYNC_FILE:-~/.config/bsync/FileSync.conf}

${BOLD}${MAGENTA}Exit status:${RESET}
  0 if every sync succeeded, 1 otherwise."
}
