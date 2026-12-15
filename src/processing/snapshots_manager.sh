#!/bin/bash

# Roll backup management system
# Creates timestamped snapshots with rotation

# Sources
source "$SRC_PATH/print_format.sh"

# get or create snapshot datetime for this session
get_snapshot_datetime() {
    # Use existing SNAPSHOT_DATETIME if already set (by all_labels_process)
    if [[ -z "$SNAPSHOT_DATETIME" ]]; then
        export SNAPSHOT_DATETIME=$(date +"%Y-%m-%d_%H-%M-%S")
        [[ $VERBOSE -eq 1 ]] && echo "(verbose) Created snapshot datetime: $SNAPSHOT_DATETIME" >&2
    fi
    echo "$SNAPSHOT_DATETIME"
}

# list snapshot directory names (format: YYYY-MM-DD_HH-MM-SS), newest first
# Usage: list_snapshots "/dest/snapshots" output_array
list_snapshots() {
    local snapshots_dir=$1
    local -n list_ref=$2
    list_ref=()
    local dir
    while IFS= read -r dir; do
        [[ -n "$dir" ]] && list_ref+=("$(basename "$dir")")
    done < <(find "$snapshots_dir" -mindepth 1 -maxdepth 1 -type d -name "[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]_*" 2>/dev/null | sort -r)
}

# clean old snapshots, keeping only the N most recent (current one included)
# All messages go to stderr: this runs inside $(get_snapshot_dest ...)
cleanup_old_snapshots() {
    local dest_base=$1
    local nb_snapshots=$2
    local current=$3   # snapshot being created (may not exist yet in dry-run)
    
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Cleaning old snapshots in $dest_base" >&2
    
    # previous snapshots only (the current one is always kept)
    local -a all_snapshots=() snapshots=()
    list_snapshots "$dest_base" all_snapshots
    local snap
    for snap in "${all_snapshots[@]}"; do
        [[ "$snap" != "$current" ]] && snapshots+=("$snap")
    done

    local snapshot_count=${#snapshots[@]}
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Found $snapshot_count previous snapshots" >&2

    # keep nb_snapshots - 1 previous snapshots + the current one
    local i
    for (( i = nb_snapshots - 1; i < snapshot_count; i++ )); do
        local old_snapshot="${dest_base}/${snapshots[$i]}"
        [[ $VERBOSE -eq 1 ]] && echo "(verbose) Removing old snapshot: ${snapshots[$i]}" >&2
        if [[ $DRY_RUN -eq 1 ]]; then
            echo -e "${YELLOW}[dry-run]${RESET} Would remove: $old_snapshot" >&2
        else
            rm -rf -- "$old_snapshot"
        fi
    done
}

# print the absolute path of the newest snapshot other than the current one
# (empty if there is none)
# Usage: prev=$(get_previous_snapshot "/dest" "2026-01-22_14-30-45")
get_previous_snapshot() {
    local original_dest="${1%/}"
    local current=$2
    local -a snapshots=()
    list_snapshots "$original_dest/snapshots" snapshots
    local snap
    for snap in "${snapshots[@]}"; do
        if [[ "$snap" != "$current" ]]; then
            echo "$original_dest/snapshots/$snap"
            return 0
        fi
    done
}

# check that hard links can be created in a directory (not the case on
# some SMB/CIFS shares); the result is cached per directory
declare -g -A HARDLINK_SUPPORT=()
supports_hardlinks() {
    local dir=$1
    if [[ -z "${HARDLINK_SUPPORT[$dir]}" ]]; then
        local probe="$dir/.bsync_link_probe_$$"
        if touch "$probe" 2>/dev/null && ln "$probe" "$probe.lnk" 2>/dev/null; then
            HARDLINK_SUPPORT[$dir]=1
        else
            HARDLINK_SUPPORT[$dir]=0
        fi
        rm -f -- "$probe" "$probe.lnk"
    fi
    [[ ${HARDLINK_SUPPORT[$dir]} -eq 1 ]]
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
        mkdir -p "$snapshot_dir" || return 1
    fi
    
    # clean old snapshots
    cleanup_old_snapshots "$original_dest/snapshots" "$nb_snapshots" "$snapshot"
    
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
    
    # list existing snapshots (stored in dest/snapshots/)
    local -a snapshots=()
    list_snapshots "${dest_base}/snapshots" snapshots

    if [[ ${#snapshots[@]} -gt 0 ]]; then
        echo -e "${BLUE}Existing snapshots:${RESET}"
        for snapshot in "${snapshots[@]}"; do
            local snapshot_path="${dest_base}/snapshots/${snapshot}"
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
