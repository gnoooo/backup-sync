#!/bin/bash

# Help message (bsync -h)
print_main_help() {
    echo "${BOLD}${BLUE}Usage:${RESET} bsync ${MAGENTA}[OPTIONS]${RESET}
       Without option, all labels are synced (full backup, timestamped snapshot).

${BOLD}${MAGENTA}Options:${RESET}
  ${CYAN}-l, --label <label>        ${RESET}Sync only this label (into dest/latest/)
  ${CYAN}-r, --restore <label>      ${RESET}Restore a label (asks for confirmation, never deletes)
      ${CYAN}-f, --from <snapshot>  ${RESET}  from this snapshot, or \"latest\" (default: newest snapshot)
      ${CYAN}-t, --to <dir>         ${RESET}  into this folder (default: the original locations)
      ${CYAN}-p, --path <path>      ${RESET}  only this file or folder
      ${CYAN}-y, --yes              ${RESET}  no confirmation
  ${CYAN}-S, --snapshots            ${RESET}Show the destinations and their snapshots
  ${CYAN}-L, --list-labels          ${RESET}List all available sync labels
  ${CYAN}-C, --parse-conf           ${RESET}Show the parsed sync configuration
  ${CYAN}-a, --add-sync             ${RESET}Add a new sync configuration interactively
  ${CYAN}-e, --edit-syncs           ${RESET}Edit the sync configuration file
  ${CYAN}-n, --dry-run              ${RESET}Show what would be done without doing it
  ${CYAN}-v, --verbose              ${RESET}Enable verbose output
  ${CYAN}-h, --help                 ${RESET}Display this help message
  ${CYAN}-V, --version              ${RESET}Display the version

${BOLD}${MAGENTA}Files:${RESET}
  Global settings: ${CONF_DIR:-~/.config/bsync}/bsync.conf
  Sync definitions: ${SYNC_FILE:-~/.config/bsync/FileSync.conf}

${BOLD}${MAGENTA}Exit status:${RESET}
  0 if everything succeeded, 1 otherwise."
}
