#!/bin/bash

# bsync -S (state of the destinations) and bsync -r (restore)

# bsync -S: for each destination, whether it is available and its snapshots
snapshots_status() {
    parse_conf "$SYNC_FILE" || return 1
    local -A labels_of=()
    local -a bases=()
    local il base name
    for il in "${LABELS[@]}"; do
        base=$(get_dest "$il")
        base=${base%/}
        [[ -z "$base" ]] && continue
        [[ -z "${labels_of[$base]:-}" ]] && bases+=("$base")
        name=${CONFIG[$il.label]}
        [[ " ${labels_of[$base]:-} " == *" $name "* ]] || labels_of[$base]+="${labels_of[$base]:+ }$name"
    done
    (( ${#bases[@]} )) || { echo "No destination configured (see bsync -a)"; return 0; }

    local -a snaps=()
    for base in "${bases[@]}"; do
        printf '%sDestination:%s %s  %s(labels: %s)%s\n' "$BOLD" "$RESET" "$base" "$DIM" "${labels_of[$base]}" "$RESET"
        if [[ ! -d "$base" ]]; then
            printf '  %snot available (is the NAS mounted?)%s\n\n' "$RED" "$RESET"
        elif snapshots_enabled; then
            list_snapshots "$base/snapshots" snaps
            printf '  Last complete full backup: %s\n' "${snaps[0]:-never}"
            print_snapshots "$base"
        else
            printf '  Snapshots disabled (NB_SNAPSHOTS <= 1): files are synced directly here\n\n'
        fi
    done
}

# folder holding the backed-up absolute paths, for a destination
#   --from <snapshot>: that complete snapshot      --from latest: latest/
#   default: newest complete snapshot, else latest/
#   snapshots disabled: the destination itself
# Usage: root=$(restore_root "/dest" "$RESTORE_FROM")
restore_root() {
    local base=$1 from=$2
    if ! snapshots_enabled; then
        [[ -z "$from" ]] || { error "--from needs snapshots (NB_SNAPSHOTS > 1)"; return 1; }
        printf '%s\n' "$base"
        return 0
    fi
    if [[ "$from" == latest ]]; then
        [[ -d "$base/latest" ]] || { error "No latest/ in $base"; return 1; }
        printf '%s\n' "$base/latest"
    elif [[ -n "$from" ]]; then
        if [[ ! "$from" == $SNAPSHOT_GLOB || ! -d "$base/snapshots/$from" ]]; then
            error "No complete snapshot '$from' in $base (see bsync -S)"
            return 1
        fi
        printf '%s\n' "$base/snapshots/$from"
    else
        local -a snaps=()
        list_snapshots "$base/snapshots" snaps
        if [[ -n "${snaps[0]:-}" ]]; then
            printf '%s\n' "$base/snapshots/${snaps[0]}"
        elif [[ -d "$base/latest" ]]; then
            printf '%s\n' "$base/latest"
        else
            error "Nothing to restore from in $base (no snapshot, no latest/)"
            return 1
        fi
    fi
}

# restore one indexed label; sets RESTORE_FOUND=1 if something was found
# Usage: restore_one "coding:0" target suffix
restore_one() {
    local il=$1 target=$2 suffix=$3
    local base root item rel
    base=$(get_dest "$il")
    base=${base%/}
    if [[ -z "$base" || ! -d "$base" ]]; then
        error "Destination '${base:-none}' of $il is not available (is the NAS mounted?)"
        return 1
    fi
    root=$(restore_root "$base" "$RESTORE_FROM") || return 1

    # what to restore: --path, or every dir of the label
    local -a wanted=() sources=()
    if [[ -n "$RESTORE_PATH" ]]; then
        wanted=("$(expand_tilde "$RESTORE_PATH")")
    else
        get_dirs "$il" wanted
    fi
    for item in "${wanted[@]}"; do
        rel=${item%/}
        rel=${rel#/}
        if [[ -e "$root/$rel" || -L "$root/$rel" ]]; then
            sources+=("$root/./$rel")   # "/./": --relative keeps what follows
        elif [[ -z "$RESTORE_PATH" ]]; then
            warning "/$rel is not in $root, skipped"
        fi
    done
    (( ${#sources[@]} )) || return 0
    RESTORE_FOUND=1

    # preview: what would be created or overwritten
    local -a preview=(rsync -a --checksum --relative --no-implied-dirs -n -i "${sources[@]}" "${target%/}/")
    local changes created=0 updated=0
    changes=$("${preview[@]}" 2>"$BSYNC_TMP/restore.err") || {
        error "Cannot read the backup"; sed 's/^/  /' "$BSYNC_TMP/restore.err" >&2; return 1
    }
    created=$(grep -c '^>f+++' <<< "$changes")
    updated=$(grep -c '^>f' <<< "$changes")
    updated=$((updated - created))

    printf '%sRestore %s%s from %s\n' "$BOLD" "${CONFIG[$il.label]}" "$RESET" "$root"
    printf '  into: %s\n' "$( [[ "$target" == / ]] && echo "original locations" || echo "$target" )"
    printf '  %d new file(s), %d file(s) replaced (current versions kept as <name>%s)\n' "$created" "$updated" "$suffix"
    (( VERBOSE || DRY_RUN )) && grep '^>f' <<< "$changes" | sed 's/^/    /'

    if (( created + updated == 0 )); then
        echo "  Nothing to do: already identical."
        return 0
    fi
    if (( DRY_RUN )); then
        printf '%sDRY-RUN: nothing was restored%s\n' "$YELLOW$BOLD" "$RESET"
        return 0
    fi
    if (( ! ASSUME_YES )); then
        if [[ ! -t 0 ]]; then
            error "Not a terminal: add --yes to confirm the restore"
            return 1
        fi
        local answer
        read -rp "Proceed? [y/N] " answer
        [[ "$answer" =~ ^[yY] ]] || { echo "Cancelled, nothing restored."; return 0; }
    fi

    # never delete anything; files that would be replaced are renamed first;
    # --checksum compares contents (size + date can match by chance) and
    # --no-implied-dirs leaves existing parent folders (/home...) untouched
    local -a cmd=(rsync -a -h --checksum --relative --no-implied-dirs --backup "--suffix=$suffix" --info=progress2 --outbuf=L)
    (( VERBOSE )) && cmd+=(--verbose)
    cmd+=("${sources[@]}" "${target%/}/")
    run_rsync cmd || return 1
    printf '%sRestored.%s' "$GREEN$BOLD" "$RESET"
    (( updated )) && printf ' Previous versions of replaced files end with %s' "$suffix"
    echo
}

# bsync -r <label> [--from <snapshot|latest>] [--to <dir>] [--path <path>]
restore_process() {
    parse_conf "$SYNC_FILE" || return 1
    local -a ils=()
    get_labels_by_name "$RESTORE_LABEL" ils
    if (( ${#ils[@]} == 0 )); then
        error "Label '$RESTORE_LABEL' not found in configuration (see bsync -L)"
        return 1
    fi

    local target
    target=$(expand_tilde "${RESTORE_TO:-/}")
    if [[ ! -d "$target" ]]; then
        error "Restore folder '$target' does not exist"
        return 1
    fi
    local suffix=".bsync-$(date +%Y-%m-%d_%H-%M-%S)"

    local il rc=0
    RESTORE_FOUND=0
    for il in "${ils[@]}"; do
        restore_one "$il" "$target" "$suffix" || rc=1
    done
    if (( rc == 0 && ! RESTORE_FOUND )); then
        error "Nothing found to restore${RESTORE_PATH:+ for $RESTORE_PATH} in the backups of '$RESTORE_LABEL'"
        rc=1
    fi
    return "$rc"
}
