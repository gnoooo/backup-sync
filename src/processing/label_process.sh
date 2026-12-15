#!/bin/bash

# Process sync for a given label

# Sources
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

# build rsync command as an array (no eval: paths with spaces/quotes are safe)
# Usage: build_rsync_command cmd_array excludes_array dirs_array dest [link_dest]
# Sources are sent with --relative, so each one keeps its full absolute path
# under dest (ex: ~/Pictures/Wallpapers -> dest/home/user/Pictures/Wallpapers)
build_rsync_command() {
    local -n cmd_ref=$1
    local -n excludes_ref=$2
    local -n dirs_ref=$3
    local dest=$4
    local link_dest=$5   # previous snapshot: unchanged files become hard links

    local -a opts=()
    read -ra opts <<< "$RSYNC_OPT"

    # don't remove progress2, needed for progress monitoring
    cmd_ref=(rsync "${opts[@]}" --relative --info=progress2 --outbuf=L)
    [[ $DRY_RUN -eq 1 ]] && cmd_ref+=(-n)
    [[ $VERBOSE -eq 1 ]] && cmd_ref+=(--verbose)
    [[ -n "$link_dest" ]] && cmd_ref+=("--link-dest=$link_dest")

    local exc dir src
    for exc in "${excludes_ref[@]}"; do
        cmd_ref+=("--exclude=$(basename "$exc")")
    done

    for dir in "${dirs_ref[@]}"; do
        # strip the trailing slash so the directory itself (not only its
        # content) is copied: two sources can no longer be merged together
        src="${dir%/}"
        cmd_ref+=("${src:-/}")
    done

    cmd_ref+=("${dest%/}/")
}

# display dry-run information
display_dry_run_info() {
    local -n excludes_ref=$1
    local -n dirs_ref=$2
    local dest=$3
    local link_dest=$4

    echo -e "${YELLOW}${BOLD}(dry-run)${RESET} ${BLUE}rsync ${GREEN}$RSYNC_OPT --relative -n${RESET} \\"
    [[ -n "$link_dest" ]] && echo -e "  ${GREEN}--link-dest='$link_dest'${RESET} \\"

    local exc dir
    for exc in "${excludes_ref[@]}"; do
        echo -e "  ${RED}--exclude='$(basename "$exc")'${RESET} \\"
    done

    for dir in "${dirs_ref[@]}"; do
        echo -e "  ${CYAN}'${dir%/}'${RESET} \\"
    done

    echo -e "  ${MAGENTA}'${dest%/}/'${RESET}"
    echo ""
    echo -e "${YELLOW}${BOLD}EXECUTING IN DRY-RUN MODE!!! NOTHING WILL BE SENT${RESET}"
}

# draw the progress bar on stderr
draw_progress() {
    local percent=$1 size=$2 speed=$3 time=$4
    local width=40
    local filled=$(( percent * width / 100 ))
    local empty=$(( width - filled ))

    printf '\r[' >&2
    if (( filled > 0 )); then
        printf '%*s' "$((filled - 1))" '' | tr ' ' '=' >&2
        printf '>' >&2
    fi
    printf '%*s] %3d%% / %s / %s / %s  ' "$empty" "" "$percent" "$size" "$speed" "$time" >&2
}

# run rsync, show its progress and report its errors
# Usage: run_rsync cmd_array ; returns rsync exit code
run_rsync() {
    local -n run_cmd_ref=$1
    local err_file
    err_file=$(mktemp -t bsync_err.XXXXXX) || return 1

    # only draw the bar when stderr is a terminal
    local show_progress=0
    [[ -t 2 ]] && show_progress=1
    (( show_progress )) && printf '\033[?25l' >&2  # Hide cursor

    # progress2 lines are separated by \r: turn them into real lines
    "${run_cmd_ref[@]}" 2>"$err_file" | tr '\r' '\n' | {
        local line last_percent=-1
        while IFS= read -r line; do
            # parse: "70.99M 99% 377.28MB/s 0:00:14 (xfr#18, to-chk=5/28)"
            if [[ $line =~ ([0-9.,]+[KMGT]?B?)[[:space:]]+([0-9]+)%[[:space:]]+([0-9.,]+[KMGT]?B/s)[[:space:]]+([0-9]+:[0-9]{2}:[0-9]{2}) ]]; then
                local percent="${BASH_REMATCH[2]}"
                if (( show_progress )) && [[ $percent -ne $last_percent ]]; then
                    last_percent=$percent
                    draw_progress "$percent" "${BASH_REMATCH[1]}" "${BASH_REMATCH[3]}" "${BASH_REMATCH[4]}"
                fi
            elif [[ -n "${line//[[:space:]]/}" ]] && (( VERBOSE || DRY_RUN )); then
                (( show_progress )) && printf '\r\033[K' >&2  # clear the bar line
                echo "$line"
            fi
        done
    }
    local rc=${PIPESTATUS[0]}

    (( show_progress )) && printf '\n\033[?25h' >&2  # Newline + Show cursor

    if [[ $rc -ne 0 ]]; then
        if [[ $rc -eq 24 ]]; then
            # 24 = some source files vanished during the transfer: not fatal
            echo -e "${YELLOW}${BOLD}Warning:${RESET} ${YELLOW}some files vanished during the transfer (rsync code 24)${RESET}" >&2
            rc=0
        else
            echo -e "${RED}${BOLD}Error:${RESET} ${RED}rsync failed (exit code $rc)${RESET}" >&2
            tail -n 20 "$err_file" | sed 's/^/  /' >&2
        fi
    elif [[ -s "$err_file" && $VERBOSE -eq 1 ]]; then
        sed 's/^/(verbose) rsync: /' "$err_file" >&2
    fi

    rm -f "$err_file"
    return "$rc"
}

# execute synchronization for a given indexed label
# returns 0 on success, non-zero on failure
execute_sync() {
    local indexed_label=$1

    local dest
    dest=$(get_dest "$indexed_label")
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

    # sanity checks
    if [[ -z "$dest" ]]; then
        echo -e "${RED}${BOLD}Error:${RESET} ${RED}No destination for '$indexed_label' (no 'dest' key and DEFAULT_DEST is empty).${RESET}" >&2
        return 1
    fi
    if [[ ${#dirs[@]} -eq 0 ]]; then
        echo -e "${RED}${BOLD}Error:${RESET} ${RED}No 'dir' defined for '$indexed_label'.${RESET}" >&2
        return 1
    fi

    # never create the base destination ourselves: if it is missing, the NAS
    # is probably not mounted and we would silently fill the local disk
    if [[ ! -d "$dest" ]]; then
        echo -e "${RED}${BOLD}Error:${RESET} ${RED}Destination '$dest' does not exist (is the NAS mounted?).${RESET}" >&2
        echo -e "       ${RED}If it is a new destination, create it once by hand: mkdir -p '$dest'${RESET}" >&2
        return 1
    fi

    # handle backup snapshot system if NB_SNAPSHOTS is set and > 1
    local link_dest=""
    local snapshot_base=""   # set when writing into a full backup snapshot
    local is_full_backup=${IS_FULL_BACKUP:-0}  # Set by all_labels_process, default 0

    # use global NB_SNAPSHOTS configuration
    if [[ -n "$NB_SNAPSHOTS" ]] && [[ "$NB_SNAPSHOTS" -gt 1 ]]; then
        [[ $VERBOSE -eq 1 ]] && echo "(verbose) Snapshot system enabled with NB_SNAPSHOTS=$NB_SNAPSHOTS"

        # display snapshot info if not in dry-run
        if [[ $DRY_RUN -eq 0 ]]; then
            display_roll_info "$dest" "$NB_SNAPSHOTS" "$is_full_backup"
        fi

        # get snapshot destination (latest/ for individual sync, snapshots/datetime/ for full backup)
        local base_dest="${dest%/}"
        [[ $is_full_backup -eq 1 ]] && snapshot_base="$base_dest"
        if ! dest=$(get_snapshot_dest "$dest" "$NB_SNAPSHOTS" "$is_full_backup"); then
            [[ -n "$snapshot_base" ]] && record_snapshot_result "$snapshot_base" 1
            return 1
        fi

        # full backup: hard-link unchanged files to the previous snapshot,
        # so each snapshot only costs the space of what changed
        if [[ $is_full_backup -eq 1 && "${SNAPSHOT_HARDLINKS:-1}" -eq 1 ]]; then
            link_dest=$(get_previous_snapshot "$base_dest" "")
            if [[ -n "$link_dest" ]] && ! supports_hardlinks "$base_dest/snapshots"; then
                echo -e "${YELLOW}${BOLD}Warning:${RESET} ${YELLOW}hard links not supported on '$base_dest', snapshots will be full copies.${RESET}" >&2
                link_dest=""
            fi
            [[ $VERBOSE -eq 1 && -n "$link_dest" ]] && echo "(verbose) Hard-linking unchanged files to: $link_dest"
        fi

        [[ $VERBOSE -eq 1 ]] && echo "(verbose) Destination adjusted to: $dest"
    fi

    local -a cmd=()
    build_rsync_command cmd excludes dirs "$dest" "$link_dest"

    if [[ $DRY_RUN -eq 1 ]]; then
        display_dry_run_info excludes dirs "$dest" "$link_dest"
    else
        # latest/ or snapshot dir (inside an existing base destination)
        if ! mkdir -p "$dest"; then
            [[ -n "$snapshot_base" ]] && record_snapshot_result "$snapshot_base" 1
            return 1
        fi
        [[ $VERBOSE -eq 1 ]] && echo "(verbose) Executing: ${cmd[*]}"
    fi

    local rc=0
    run_rsync cmd || rc=$?
    [[ -n "$snapshot_base" ]] && record_snapshot_result "$snapshot_base" "$rc"
    return "$rc"
}

# main label processing function
label_process() {
    parse_conf "$SYNC_FILE"
    validate_label "$LABEL"
    
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Starting sync for label: $LABEL"
    
    declare -a matching_labels
    get_labels_by_name "$LABEL" matching_labels
    
    local failures=0
    for indexed_label in "${matching_labels[@]}"; do
        execute_sync "$indexed_label" || ((failures++))
    done

    if [[ $failures -gt 0 ]]; then
        echo -e "${RED}${BOLD}> Sync of '$LABEL' finished with $failures error(s).${RESET}" >&2
        return 1
    fi
    echo -e "${GREEN}${BOLD}> Sync of '$LABEL' completed!${RESET}"
}