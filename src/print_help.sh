#!/bin/bash

# Sources
source "$HOME/Documents/coding/backup-sync/bsync.conf" # to change to ~/.config/bsync/bsync.conf later
source "$SRC_PATH/print_format.sh"

# Script to print help messages

# Main help message
print_main_help() {
    echo -e "${BOLD}${BLUE}Usage:${RESET} bsync ${MAGENTA}[OPTIONS]
${BOLD}${MAGENTA}Options:${RESET}
  ${CYAN}-l, --label <label>        ${YELLOW}Specify the label of the sync to perform
  ${CYAN}-L, --list-labels          ${YELLOW}List all available sync labels
  ${CYAN}-a, --add-sync             ${YELLOW}Add a new sync configuration
  ${CYAN}-e, --edit-syncs           ${YELLOW}Edit existing sync configurations
  ${CYAN}-n, --dry-run              ${YELLOW}Show the commands that would be executed without running them
  ${CYAN}-v, --verbose              ${YELLOW}Enable verbose output
  ${CYAN}-h, --help                 ${YELLOW}Display this help message
"
}

# Help message for label-specific sync
print_label_help() {
    echo -e "${BOLD}${BLUE}Usage:${RESET} bsync ${CYAN}-l <label> ${MAGENTA}[OPTIONS]
${BOLD}${MAGENTA}Options:${RESET}
    ${CYAN}-n, --dry-run              ${YELLOW}Show the commands that would be executed without running them
    ${CYAN}-v, --verbose              ${YELLOW}Enable verbose output
${BOLD}Note:${RESET}
    If no label is provided, all syncs will be performed (be careful, a prompt will ask if you're sure).
"
}

# Help message for adding a new sync
print_add_sync_help() {
    echo -e "${BOLD}${BLUE}Usage:${RESET} bsync ${CYAN}-a ${MAGENTA}<label> (optionnal)
${BOLD}${MAGENTA}Options:${RESET}
    ${CYAN}-n, --dry-run              ${YELLOW}Show the commands that would be executed
    ${CYAN}-v, --verbose              ${YELLOW}Enable verbose output
${BOLD}Note:${RESET}
    If no label is provided, you will be prompted to enter one during the add sync process.
"
}

# Help message for editing syncs (no arguments needed)
print_edit_syncs_help() {
    echo -e "${BOLD}${BLUE}Usage:${RESET} bsync ${CYAN}-e
${BOLD}${MAGENTA}Options:${RESET}
    No additional options.
${BOLD}Note:${RESET}
    This will open the configuration file in an editor for modification.
"
}