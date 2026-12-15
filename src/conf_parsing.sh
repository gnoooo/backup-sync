#!/bin/bash

# FileSync.conf parsing (INI-like: sections can be repeated, keys too)
#
# Each section gets an "indexed label" <label>:<n>, n being the occurrence
# of that label (coding:0, coding:1, photos:0). Results:
#   LABELS                   indexed labels, in file order
#   CONFIG[<il>.label]       label name
#   CONFIG[<il>.dirs]        newline-separated paths
#   CONFIG[<il>.excludes]    newline-separated patterns
#   CONFIG[<il>.dest]        destination (may be empty: see get_dest)
#
# Values are read literally: only a leading ~ is expanded (no eval).

declare -g -A CONFIG=()
declare -g -a LABELS=()

# trim leading/trailing whitespace of a variable, in place (no subshell)
# Usage: trim_var varname
trim_var() {
    local -n _trim=$1
    _trim="${_trim#"${_trim%%[![:space:]]*}"}"
    _trim="${_trim%"${_trim##*[![:space:]]}"}"
}

# Expand a leading "~" or "~/" to $HOME, leave everything else untouched
# Usage: path=$(expand_tilde "~/Documents")
expand_tilde() {
    local value=$1
    [[ "$value" == "~" || "$value" == "~/"* ]] && value="$HOME${value:1}"
    printf '%s\n' "$value"
}

# Usage: parse_conf "FileSync.conf" ; returns 1 if the file does not exist
parse_conf() {
    local conf_file=$1
    [[ -f "$conf_file" ]] || { error "File $conf_file not found"; return 1; }

    CONFIG=()
    LABELS=()
    local -A count=()
    local line key value label="" il="" n=0

    while IFS= read -r line || [[ -n "$line" ]]; do
        n=$((n + 1))
        trim_var line
        [[ -z "$line" || "$line" == "#"* ]] && continue

        # section header: [label]
        if [[ "$line" =~ ^\[(.+)\]$ ]]; then
            label=${BASH_REMATCH[1]}
            trim_var label
            local occurrence=${count[$label]:-0}
            count[$label]=$((occurrence + 1))
            il="$label:$occurrence"
            LABELS+=("$il")
            CONFIG[$il.label]=$label
            CONFIG[$il.dirs]=""
            CONFIG[$il.excludes]=""
            CONFIG[$il.dest]=""
            continue
        fi

        # key = value
        if [[ "$line" != *=* ]]; then
            warning "$conf_file:$n: invalid line ignored: $line"
            continue
        fi
        key=${line%%=*}
        value=${line#*=}
        trim_var key
        trim_var value
        if [[ -z "$il" ]]; then
            warning "$conf_file:$n: '$key' outside of any [section], ignored"
            continue
        fi
        if [[ -z "$value" ]]; then
            warning "$conf_file:$n: empty value for '$key', ignored"
            continue
        fi
        [[ "$value" == "~" || "$value" == "~/"* ]] && value="$HOME${value:1}"

        case $key in
            dir|exclude)
                local list_key="$il.${key}s"   # dirs / excludes
                CONFIG[$list_key]+="${CONFIG[$list_key]:+$'\n'}$value" ;;
            dest)
                CONFIG[$il.dest]=$value ;;
            *)
                warning "$conf_file:$n: Unknown key '$key' in [$label], ignored" ;;
        esac
    done < "$conf_file"
}

# copy a newline-separated CONFIG value into an array
# Usage: get_list "coding:0.dirs" output_array
get_list() {
    local -n _list=$2
    _list=()
    local item
    while IFS= read -r item; do
        [[ -n "$item" ]] && _list+=("$item")
    done <<< "${CONFIG[$1]}"
}
get_dirs()     { get_list "$1.dirs" "$2"; }
get_excludes() { get_list "$1.excludes" "$2"; }

# destination of an indexed label, DEFAULT_DEST (bsync.conf) if none
# Usage: dest=$(get_dest "coding:0")
get_dest() {
    local dest=${CONFIG[$1.dest]}
    [[ -z "$dest" ]] && dest=$(expand_tilde "${DEFAULT_DEST:-}")
    printf '%s\n' "$dest"
}

# indexed labels of a label name
# Usage: get_labels_by_name "coding" output_array
get_labels_by_name() {
    local -n _matching=$2
    _matching=()
    local il
    for il in "${LABELS[@]}"; do
        [[ "${CONFIG[$il.label]}" == "$1" ]] && _matching+=("$il")
    done
    return 0
}

# label names, without duplicates, in file order
# Usage: get_unique_labels output_array
get_unique_labels() {
    local -n _unique=$1
    _unique=()
    local -A seen=()
    local il name
    for il in "${LABELS[@]}"; do
        name=${CONFIG[$il.label]}
        [[ -n "${seen[$name]:-}" ]] && continue
        seen[$name]=1
        _unique+=("$name")
    done
}

# display the parsed configuration (bsync -C)
print_config() {
    local il
    local -a items=()
    for il in "${LABELS[@]}"; do
        printf '%s>>>%s %sProcessing label:%s %s %s(#%s)%s\n' \
            "$CYAN" "$RESET" "$BOLD" "$RESET" "${CONFIG[$il.label]}" "$DIM" "${il##*:}" "$RESET"
        printf '    %sIndexed Label:%s %s\n' "$BOLD" "$RESET" "$il"
        printf '    %sDest:%s %s\n' "$BOLD" "$RESET" "$(get_dest "$il")"
        get_dirs "$il" items
        printf '    %sDirectories (%d):%s\n' "$BOLD" "${#items[@]}" "$RESET"
        (( ${#items[@]} )) && printf '      - %s\n' "${items[@]}"
        get_excludes "$il" items
        printf '    %sExclusions (%d):%s\n' "$BOLD" "${#items[@]}" "$RESET"
        (( ${#items[@]} )) && printf '      - %s\n' "${items[@]}"
        echo
    done
}
