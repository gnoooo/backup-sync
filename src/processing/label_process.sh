#!/bin/bash

# Process sync for a given label

# Sources
source "$HOME/Documents/coding/backup-sync/bsync.conf" # to change to ~/.config/bsync/bsync.conf later
source "$SRC_PATH/conf_parsing.sh"
source "$SRC_PATH/print_format.sh"
source "$SRC_PATH/processing/snapshots_manager.sh"

# validate that the label exists in the configuration
validate_label() {
    local label=$1
    declare -a unique_labels
    get_unique_labels unique_labels

    if [[ ! " ${unique_labels[*]} " =~ " $label " ]]; then
        echo -e "${RED}${BOLD}Error:${RESET} ${RED}Label '$label' not found in configuration.${RESET}" >&2
        exit 1
    fi
}

# build rsync command
build_rsync_command() {
    local -n excludes_ref=$1
    local -n dirs_ref=$2
    local dest=$3
    local common=$4
    local dry_run=$5
    
    local cmd="rsync $RSYNC_OPT --info=progress2" # don't remove progress2, needed for progress monitoring
    [[ $dry_run -eq 1 ]] && cmd+=" -n"
    [[ $VERBOSE -eq 1 ]] && cmd+=" --verbose"
    
    for exc in "${excludes_ref[@]}"; do
        cmd+=" --exclude='$(basename "$exc")'"
    done
    
    for dir in "${dirs_ref[@]}"; do
        cmd+=" '${dir}'"
    done
    
    # Add destination with proper path separator
    local full_dest="${dest}/${common#/}"
    full_dest="${full_dest//\/\//\/}"  # Remove double slashes
    cmd+=" '${full_dest}'"
    echo "$cmd"
}

# display dry-run information
display_dry_run_info() {
    local -n excludes_ref=$1
    local -n dirs_ref=$2
    local dest=$3
    local common=$4
    
    echo -e "${YELLOW}${BOLD}(dry-run)${RESET} ${BLUE}rsync ${GREEN}$RSYNC_OPT -n${RESET} \\"
    
    for exc in "${excludes_ref[@]}"; do
        echo -e "  ${RED}--exclude='$(basename "$exc")'${RESET} \\"
    done
    
    for dir in "${dirs_ref[@]}"; do
        echo -e "  ${CYAN}'${dir}'${RESET} \\"
    done
    
    echo -e "  ${MAGENTA}'${dest}${common#/}'${RESET}"
    echo ""
    echo -e "${YELLOW}${BOLD}EXECUTING IN DRY-RUN MODE!!! NOTHING WILL BE SENT${RESET}"
}

# monitor progress from rsync output
monitor_progress() {
    local tmp_output=$1
    local width=40
    local last_percent=-1
    
    # read output file and parse progress
    while kill -0 $$ 2>/dev/null; do
        [[ ! -f "$tmp_output" ]] && { sleep 0.2; continue; }
        
        # extract last line after final carriage return
        local content=$(tail -c 500 "$tmp_output" 2>/dev/null | tr -d '\0')
        local line="${content##*$'\r'}"
        line="${line%%Script done*}"
        
        # parse: "70.99M 99% 377.28MB/s 0:00:14 (xfr#18, to-chk=5/28)"
        if [[ $line =~ ([0-9.]+[KMGT]?)[[:space:]]+([0-9]+)%[[:space:]]+([0-9.]+[KMGT]?B/s)[[:space:]]+([0-9]{1,2}:[0-9]{2}:[0-9]{2})[[:space:]]+\([[:space:]]*xfr ]]; then
            local size="${BASH_REMATCH[1]}"
            local percent="${BASH_REMATCH[2]}"
            local speed="${BASH_REMATCH[3]}"
            local time="${BASH_REMATCH[4]:0:8}"
            
            if [[ $percent -ne $last_percent ]] && [[ $percent =~ ^[0-9]+$ ]]; then
                last_percent=$percent
                local filled=$(( percent * width / 100 ))
                local empty=$(( width - filled ))
                
                # Build progress bar
                printf '\r[' >&2
                if (( filled > 0 )); then
                    printf '%*s' "$((filled - 1))" | tr ' ' '=' >&2
                    printf '>' >&2
                fi
                printf '%*s] %3d%% / %s / %s / %s  ' "$empty" "" "$percent" "$size" "$speed" "$time" >&2
            fi
        fi
        sleep 0.2
    done
}

# execute synchronization for a given indexed label
execute_sync() {
    local indexed_label=$1
    
    local dest=$(get_dest "$indexed_label")
    declare -a dirs excludes
    get_dirs "$indexed_label" dirs
    get_excludes "$indexed_label" excludes
    
    # verbose output
    if [[ $VERBOSE -eq 1 ]]; then
        echo "(verbose) Found ${#dirs[@]} directories for label '$indexed_label'."
        echo "(verbose) Found ${#excludes[@]} exclusions for label '$indexed_label'."
        echo "(verbose) Syncing to $dest from directories:"
        printf "(verbose)  >>> %s\n" "${dirs[@]}"
        echo "(verbose) With exclusions:"
        printf "(verbose)  >>> %s\n" "${excludes[@]}"
    fi
    
    # handle backup snapshot system if NB_SNAPSHOTS is set and > 1
    local original_dest="$dest"
    local is_full_backup=${IS_FULL_BACKUP:-0}  # Set by sync_all_process, default 0
    
    # use global NB_SNAPSHOTS configuration
    if [[ -n "$NB_SNAPSHOTS" ]] && [[ "$NB_SNAPSHOTS" -gt 1 ]]; then
        [[ $VERBOSE -eq 1 ]] && echo "(verbose) Snapshot system enabled with NB_SNAPSHOTS=$NB_SNAPSHOTS"
        
        # display snapshot info if not in dry-run
        if [[ $DRY_RUN -eq 0 ]]; then
            display_roll_info "$dest" "$NB_SNAPSHOTS" "$is_full_backup"
        fi
        
        # get snapshot destination (latest/ for individual sync, datetime/ for full backup)
        dest=$(get_snapshot_dest "$dest" "$NB_SNAPSHOTS" "$is_full_backup")
        
        [[ $VERBOSE -eq 1 ]] && echo "(verbose) Destination adjusted to: $dest"
    fi
    
    # determine common prefix (eg. two dirs: /home/user/docs/ and /home/user/pics/ -> common: /home/user/)
    local common=$(common_prefix "${dirs[@]}")
    local cmd=$(build_rsync_command excludes dirs "$dest" "$common" $DRY_RUN) # build command

    # execute command in dry-run or actual mode
    if [[ $DRY_RUN -eq 1 ]]; then
        display_dry_run_info excludes dirs "$dest" "$common"
        eval "$cmd"
    else
        # ensure destination directory exists (add / between dest and common)
        local full_dest="${dest}/${common#/}"
        full_dest="${full_dest//\/\//\/}"  # Remove double slashes
        mkdir -p "$full_dest"
        [[ $VERBOSE -eq 1 ]] && echo "Executing: $cmd"
        
        # create temporary file for rsync output
        local tmp_output="/tmp/rsync_output_$$"
        touch "$tmp_output"
        
        printf '\033[?25l' >&2  # Hide cursor
        
        # start progress monitor in background
        monitor_progress "$tmp_output" &
        local monitor_pid=$!
        
        # execute rsync command with output redirected to temporary file
        script -qfc "$cmd" "$tmp_output" >/dev/null 2>&1 # basically, it will capture the output of rsync (so the progress bar)
        
        # give monitor time to process final output
        sleep 0.3
        kill $monitor_pid 2>/dev/null
        wait $monitor_pid 2>/dev/null
        
        printf '\n\033[?25h' >&2  # Newline + Show cursor
        rm -f "$tmp_output"
    fi
}

# main label processing function
label_process() {
    parse_conf "$SYNC_FILE"
    validate_label "$LABEL"
    
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Starting sync for label: $LABEL"
    
    declare -a matching_labels
    get_labels_by_name "$LABEL" matching_labels
    
    for indexed_label in "${matching_labels[@]}"; do
        execute_sync "$indexed_label"
    done
}