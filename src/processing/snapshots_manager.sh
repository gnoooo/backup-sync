#!/bin/bash

# Roll backup management system
# Creates timestamped snapshots with rotation

# Sources
source "$HOME/Documents/coding/backup-sync/bsync.conf" # to change to ~/.config/bsync/bsync.conf later
source "$SRC_PATH/print_format.sh"

# global variable to store the current snapshot datetime (shared across all labels in a session)
SNAPSHOT_DATETIME=""

# get or create snapshot datetime for this session
get_snapshot_datetime() {
    # Use existing SNAPSHOT_DATETIME if already set (by all_labels_process)
    if [[ -z "$SNAPSHOT_DATETIME" ]]; then
        export SNAPSHOT_DATETIME=$(date +"%Y-%m-%d_%H-%M-%S")
        [[ $VERBOSE -eq 1 ]] && echo "(verbose) Created snapshot datetime: $SNAPSHOT_DATETIME" >&2
    fi
    echo "$SNAPSHOT_DATETIME"
}

# clean old snapshots, keeping only the N most recent
cleanup_old_snapshots() {
    local dest_base=$1
    local nb_snapshots=$2
    
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Cleaning old snapshots in $dest_base" >&2
    
    # find all snapshot directories (format: YYYY-MM-DD_HH-MM-SS)
    local -a snapshots=()
    while IFS= read -r dir; do
        [[ -n "$dir" ]] && snapshots+=("$(basename "$dir")")
    done < <(find "$dest_base" -maxdepth 1 -type d -name "[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]_*" 2>/dev/null | sort -r)
    
    local snapshot_count=${#snapshots[@]}
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Found $snapshot_count existing snapshots" >&2
    
    # remove snapshots beyond NB_SNAPSHOTS limit
    if [[ $snapshot_count -ge $nb_snapshots ]]; then
        for (( i = nb_snapshots - 1; i < snapshot_count; i++ )); do
            local old_snapshot="${dest_base}/${snapshots[$i]}"
            [[ $VERBOSE -eq 1 ]] && echo "(verbose) Removing old snapshot: ${snapshots[$i]}" >&2
            if [[ $DRY_RUN -eq 1 ]]; then
                echo -e "${YELLOW}[dry-run]${RESET} Would remove: $old_snapshot"
            else
                rm -rf "$old_snapshot"
            fi
        done
    fi
}

# get the destination path for snapshot-based backups
# for bsync all: creates a timestamped directory
# for individual syncs: uses "latest" directory
get_snapshot_dest() {
    local original_dest=$1
    local nb_snapshots=$2
    local is_full_backup=${3:-0}  # future: will be 1 for "bsync all"
    
    # remove trailing slash
    original_dest="${original_dest%/}"
    
    # if NB_SNAPSHOTS is not set or is 0/1, use simple sync (no rotation)
    if [[ -z "$nb_snapshots" ]] || [[ "$nb_snapshots" -le 1 ]]; then
        echo "$original_dest"
        return 0
    fi
    
    # for individual label sync: use "latest" directory (oversync/overwrite)
    if [[ $is_full_backup -eq 0 ]]; then
        local latest_dir="${original_dest}/latest"
        [[ $VERBOSE -eq 1 ]] && echo "(verbose) Using latest directory for individual sync: $latest_dir" >&2
        echo "$latest_dir"
        return 0
    fi
    
    # for full backup (bsync all): create timestamped snapshot
    local snapshot=$(get_snapshot_datetime)
    local snapshot_dir="${original_dest}/snapshots/${snapshot}"
    
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Creating snapshot directory: $snapshot_dir" >&2
    
    if [[ $DRY_RUN -eq 0 ]]; then
        mkdir -p "$snapshot_dir"
    fi
    
    # clean old snapshots
    cleanup_old_snapshots "$original_dest/snapshots" "$nb_snapshots"
    
    echo "$snapshot_dir"
}

# display roll system information
display_roll_info() {
    local dest_base=$1
    local nb_snapshots=$2
    local is_full_backup=${3:-0}
    
    echo -e "${BLUE}${BOLD}Backup Snapshot System:${RESET}"
    echo -e "  Base destination: ${CYAN}$dest_base${RESET}"
    echo -e "  Keeping: ${GREEN}$nb_snapshots${RESET} snapshots"
    
    if [[ $is_full_backup -eq 1 ]]; then
        echo -e "  Mode: ${GREEN}Full backup (timestamped snapshot)${RESET}"
    else
        echo -e "  Mode: ${YELLOW}Individual sync (latest/)${RESET}"
    fi
    echo ""
    
    # list existing snapshots
    local -a snapshots=()
    while IFS= read -r dir; do
        [[ -n "$dir" ]] && snapshots+=("$(basename "$dir")")
    done < <(find "$dest_base" -maxdepth 1 -type d -name "[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]_*" 2>/dev/null | sort -r)
    
    if [[ ${#snapshots[@]} -gt 0 ]]; then
        echo -e "${BLUE}Existing snapshots:${RESET}"
        for snapshot in "${snapshots[@]}"; do
            local snapshot_path="${dest_base}/${snapshot}"
            if [[ -d "$snapshot_path" ]]; then
                local size=$(du -sh "$snapshot_path" 2>/dev/null | cut -f1)
                echo -e "  ${GREEN}>>>${RESET} $snapshot  ($size)"
            fi
        done
    else
        echo -e "${YELLOW}No existing snapshots found${RESET}"
    fi
    
    # show latest directory if it exists
    if [[ -d "${dest_base}/latest" ]]; then
        local latest_size=$(du -sh "${dest_base}/latest" 2>/dev/null | cut -f1)
        echo ""
        echo -e "${BLUE}Individual sync directory:${RESET}"
        echo -e "  ${GREEN}>>>${RESET} latest/  ($latest_size)"
    fi
    
    echo ""
}
