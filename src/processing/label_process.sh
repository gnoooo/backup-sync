#!/bin/bash

# Synchronization: execute_sync (one indexed label), label_process (-l) and
# all_labels_process (full backup)

# rsync command as an array (no eval: any path is safe)
# Sources are sent with --relative and without trailing slash, so each one
# keeps its absolute path under dest and two sources can never be merged:
#   ~/Pictures/Wallpapers -> dest/home/user/Pictures/Wallpapers
# Usage: build_rsync_command cmd_array excludes_array dirs_array dest [link_dest]
build_rsync_command() {
    local -n _cmd=$1 _excludes=$2 _dirs=$3
    local dest=$4 link_dest=${5:-}
    local -a opts=()
    read -ra opts <<< "$RSYNC_OPT"

    # --info=progress2 feeds the progress bar, --outbuf=L makes it live
    _cmd=(rsync "${opts[@]}" --relative --info=progress2 --outbuf=L)
    (( DRY_RUN )) && _cmd+=(-n)
    (( VERBOSE )) && _cmd+=(--verbose)
    [[ -n "$link_dest" ]] && _cmd+=("--link-dest=$link_dest")

    local item src
    for item in "${_excludes[@]}"; do
        _cmd+=("--exclude=${item##*/}")   # last path component only
    done
    for item in "${_dirs[@]}"; do
        src=${item%/}
        _cmd+=("${src:-/}")
    done
    _cmd+=("${dest%/}/")
}

# show a command, one argument per line, shell-quoted
print_command() {
    local -n _shown=$1
    printf '%s(dry-run)%s %s' "$YELLOW$BOLD" "$RESET" "${_shown[0]}"
    printf ' \\\n    %q' "${_shown[@]:1}"
    printf '\n%sDRY-RUN: nothing will be copied or deleted%s\n' "$YELLOW$BOLD" "$RESET"
}

# draw the progress bar on stderr (no subprocess)
draw_progress() {
    local percent=$1 width=40 bar
    local filled=$(( percent * width / 100 ))
    printf -v bar '%*s' "$filled" ''
    bar=${bar// /=}
    (( filled > 0 )) && bar="${bar%=}>"
    printf '\r[%-*s] %3d%% / %s / %s / %s  ' "$width" "$bar" "$percent" "$2" "$3" "$4" >&2
}

# run rsync, show its progress, report its errors
# Usage: run_rsync cmd_array ; returns the rsync exit code (24 counts as 0)
run_rsync() {
    local -n _run=$1
    local err_file="${BSYNC_TMP:-/tmp}/rsync.err"
    local show_progress=0
    [[ -t 2 ]] && show_progress=1
    (( show_progress )) && printf '\033[?25l' >&2   # hide cursor

    # progress2 lines end with \r: turn them into real lines
    "${_run[@]}" 2>"$err_file" | tr '\r' '\n' | {
        local line last=-1
        while IFS= read -r line; do
            # "70.99M 99% 377.28MB/s 0:00:14 (xfr#18, to-chk=5/28)"
            if [[ $line =~ ([0-9.,]+[KMGT]?B?)[[:space:]]+([0-9]+)%[[:space:]]+([0-9.,]+[KMGT]?B/s)[[:space:]]+([0-9]+:[0-9]{2}:[0-9]{2}) ]]; then
                if (( show_progress && BASH_REMATCH[2] != last )); then
                    last=${BASH_REMATCH[2]}
                    draw_progress "$last" "${BASH_REMATCH[1]}" "${BASH_REMATCH[3]}" "${BASH_REMATCH[4]}"
                fi
            elif [[ -n "${line//[[:space:]]/}" ]] && (( VERBOSE || DRY_RUN )); then
                (( show_progress )) && printf '\r\033[K' >&2   # clear the bar
                printf '%s\n' "$line"
            fi
        done
    }
    local rc=${PIPESTATUS[0]}
    (( show_progress )) && printf '\n\033[?25h' >&2   # show cursor

    if (( rc == 24 )); then
        warning "some files vanished during the transfer (rsync code 24)"
        rc=0
    elif (( rc != 0 )); then
        error "rsync failed (exit code $rc)"
        tail -n 20 "$err_file" | sed 's/^/  /' >&2
    elif (( VERBOSE )) && [[ -s "$err_file" ]]; then
        sed 's/^/(verbose) rsync: /' "$err_file" >&2
    fi
    rm -f -- "$err_file"
    return "$rc"
}

# synchronize one indexed label
# Usage: execute_sync "coding:0" [full] ; full=1 writes into a snapshot
execute_sync() {
    local il=$1 full=${2:-0}
    local base
    base=$(get_dest "$il")
    base=${base%/}
    local -a dirs=() excludes=() cmd=()
    get_dirs "$il" dirs
    get_excludes "$il" excludes

    verbose "[$il] destination: ${base:-none}"
    verbose "[$il] directories: ${dirs[*]}"
    verbose "[$il] exclusions: ${excludes[*]}"

    if [[ -z "$base" ]]; then
        error "No destination for '$il' (no 'dest' key and DEFAULT_DEST is empty)"
        return 1
    fi
    if (( ${#dirs[@]} == 0 )); then
        error "No 'dir' defined for '$il'"
        return 1
    fi
    # never create the base destination: if it is missing, the NAS is
    # probably not mounted and we would silently fill the local disk
    if [[ ! -d "$base" ]]; then
        error "Destination '$base' does not exist (is the NAS mounted?)"
        printf '       If it is a new destination, create it once by hand: mkdir -p %q\n' "$base" >&2
        return 1
    fi

    local target=$base link_dest=""
    if snapshots_enabled; then
        print_snapshots "$base"
        if (( full )); then
            target="$base/snapshots/$SNAPSHOT_DATETIME$INCOMPLETE_SUFFIX"
            # hard-link unchanged files to the newest complete snapshot
            local -a previous=()
            list_snapshots "$base/snapshots" previous
            if (( ${SNAPSHOT_HARDLINKS:-1} )) && [[ -n "${previous[0]:-}" ]]; then
                if (( DRY_RUN )) || supports_hardlinks "$base/snapshots"; then
                    link_dest="$base/snapshots/${previous[0]}"
                else
                    warning "hard links not supported on '$base', snapshots will be full copies"
                fi
            fi
        else
            target="$base/latest"
        fi
    fi
    verbose "[$il] target: $target${link_dest:+ (hard links to $link_dest)}"

    build_rsync_command cmd excludes dirs "$target" "$link_dest"
    local rc=0
    if (( DRY_RUN )); then
        print_command cmd
    else
        mkdir -p -- "$target" || rc=1
    fi
    (( rc == 0 )) && { run_rsync cmd || rc=$?; }

    (( full )) && snapshots_enabled && record_snapshot_result "$base" "$rc"
    return "$rc"
}

# bsync -l <label>: every configuration of that label, into latest/
label_process() {
    parse_conf "$SYNC_FILE" || return 1
    local -a ils=()
    get_labels_by_name "$LABEL" ils
    if (( ${#ils[@]} == 0 )); then
        error "Label '$LABEL' not found in configuration (see bsync -L)"
        return 1
    fi

    local il failures=0
    for il in "${ils[@]}"; do
        execute_sync "$il" 0 || failures=$((failures + 1))
    done

    if (( failures )); then
        printf '%s> Sync of %s finished with %d error(s).%s\n' "$RED$BOLD" "$LABEL" "$failures" "$RESET" >&2
        return 1
    fi
    printf '%s> Sync of %s completed!%s\n' "$GREEN$BOLD" "$LABEL" "$RESET"
}

# bsync: every label, into one timestamped snapshot per destination
all_labels_process() {
    parse_conf "$SYNC_FILE" || return 1
    if (( ${#LABELS[@]} == 0 )); then
        printf '%sNo labels found in %s%s\n' "$YELLOW" "$SYNC_FILE" "$RESET"
        return 0
    fi
    SNAPSHOT_DATETIME=$(date +%Y-%m-%d_%H-%M-%S)

    local -a names=() ils=() failed=()
    local name il base rc=0
    get_unique_labels names
    printf '%sFull backup%s of %d label(s): %s\n\n' "$BLUE$BOLD" "$RESET" "${#names[@]}" "${names[*]}"

    for name in "${names[@]}"; do
        printf '%s━━━ Syncing label: %s%s%s ━━━%s\n' "$CYAN" "$BOLD" "$name" "$RESET$CYAN" "$RESET"
        get_labels_by_name "$name" ils
        for il in "${ils[@]}"; do
            execute_sync "$il" 1 || failed+=("$il")
        done
        echo
    done

    # rename + rotation per destination, once all its labels are done
    for base in "${!SNAPSHOT_RESULTS[@]}"; do
        finalize_snapshot "$base" || rc=1
    done

    if (( ${#failed[@]} )); then
        printf '%s> Full backup finished with %d error(s):%s %s\n' "$RED$BOLD" "${#failed[@]}" "$RESET" "${failed[*]}" >&2
        return 1
    fi
    (( rc == 0 )) && printf '%s> Full backup completed!%s\n' "$GREEN$BOLD" "$RESET"
    return "$rc"
}
