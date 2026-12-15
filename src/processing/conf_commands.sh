#!/bin/bash

# Configuration commands: -L (list), -C (show), -e (edit), -a (add)

# bsync -L
list_labels() {
    parse_conf "$SYNC_FILE" || return 1
    local -a names=() ils=()
    local name
    get_unique_labels names
    printf '%sAvailable labels:%s\n' "$BOLD" "$RESET"
    (( ${#names[@]} )) || echo "  none (add one with bsync -a)"
    for name in "${names[@]}"; do
        get_labels_by_name "$name" ils
        if (( ${#ils[@]} > 1 )); then
            printf ' %s>>>%s %s (%d)\n' "$CYAN" "$RESET" "$name" "${#ils[@]}"
        else
            printf ' %s>>>%s %s\n' "$CYAN" "$RESET" "$name"
        fi
    done
}

# bsync -C
parse_conf_process() {
    verbose "Parsing $SYNC_FILE"
    parse_conf "$SYNC_FILE" || return 1
    print_config
}

# bsync -e: open the file, then parse it to show warnings right away
edit_syncs() {
    printf '%sOpening %s in %s...%s\n' "$YELLOW$BOLD" "$SYNC_FILE" "${EDITOR:-vi}" "$RESET"
    ${EDITOR:-vi} "$SYNC_FILE" || { error "The editor exited with an error"; return 1; }
    parse_conf "$SYNC_FILE" && printf '%d configuration(s) in %s\n' "${#LABELS[@]}" "$SYNC_FILE"
}

# bsync -a: ask for a configuration, let the user review it in the editor,
# check it, then append it to FileSync.conf
add_sync() {
    printf '%sAdding a new sync...%s\n' "$BOLD" "$RESET"
    [[ -f "$SYNC_FILE" ]] && parse_conf "$SYNC_FILE"

    local label dest item il tmp="${BSYNC_TMP:-/tmp}/new_sync.conf"
    local -a dirs=() excludes=() existing=()

    read -rp "Enter sync label: " label
    get_labels_by_name "$label" existing
    (( ${#existing[@]} )) && warning "Label '$label' already exists, another configuration will be added under the same label."

    echo "Enter directories to sync (empty line to finish):"
    while read -rp "dir=" item && [[ -n "$item" ]]; do dirs+=("$item"); done
    echo "Enter exclusion patterns (empty line to finish):"
    while read -rp "exclude=" item && [[ -n "$item" ]]; do excludes+=("$item"); done
    read -rp "Enter destination path${DEFAULT_DEST:+ (empty = $DEFAULT_DEST)}: " dest

    if [[ -z "$label" || ${#dirs[@]} -eq 0 || ( -z "$dest" && -z "${DEFAULT_DEST:-}" ) ]]; then
        error "Label, at least one directory, and destination (or DEFAULT_DEST) are required."
        return 1
    fi

    {
        echo "[$label]"
        printf 'dir=%s\n' "${dirs[@]}"
        (( ${#excludes[@]} )) && printf 'exclude=%s\n' "${excludes[@]}"
        [[ -n "$dest" ]] && echo "dest=$dest"
        echo
    } > "$tmp"
    printf '%sReview the configuration in the editor:%s %s\n' "$GREEN" "$RESET" "$tmp"
    ${EDITOR:-vi} "$tmp" || { error "The editor exited with an error, nothing added"; return 1; }

    # check what the user left in the file before adding it
    parse_conf "$tmp" || return 1
    if (( ${#LABELS[@]} == 0 )); then
        printf '%sCancelled:%s no section left in the configuration, nothing added.\n' "$YELLOW$BOLD" "$RESET"
        return 0
    fi
    for il in "${LABELS[@]}"; do
        if [[ -z "${CONFIG[$il.dirs]}" ]]; then
            error "[${CONFIG[$il.label]}] has no 'dir', nothing added"
            return 1
        fi
    done

    # make sure the new section starts on its own line
    [[ -s "$SYNC_FILE" && -n "$(tail -c 1 "$SYNC_FILE")" ]] && echo >> "$SYNC_FILE"
    cat "$tmp" >> "$SYNC_FILE" || return 1
    printf '%sAdded to %s%s\n' "$BOLD" "$SYNC_FILE" "$RESET"
}
