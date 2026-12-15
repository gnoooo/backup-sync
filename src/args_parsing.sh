#!/bin/bash

# Command line parsing: parse_args fills the variables below, check_args
# validates them. Both print an error and return 1 on invalid input.

LABEL=""        # -l, --label <label>   sync a single label
LIST_LABELS=0   # -L, --list-labels
PARSE_CONF=0    # -C, --parse-conf
ADD_SYNC=0      # -a, --add-sync
EDIT_SYNCS=0    # -e, --edit-syncs
DRY_RUN=0       # -n, --dry-run
VERBOSE=0       # -v, --verbose
HELP=0          # -h, --help
VERSION=0       # -V, --version
SNAPSHOTS=0     # -S, --snapshots       state of the destinations
RESTORE_LABEL=""  # -r, --restore <label>
RESTORE_FROM=""   # -f, --from <snapshot|latest>
RESTORE_TO=""     # -t, --to <dir>
RESTORE_PATH=""   # -p, --path <path>
ASSUME_YES=0      # -y, --yes            no confirmation
ALL_LABELS=0    # set by check_args when no action is given (full backup)

# translate long options to short ones for getopts, and reorder grouped
# flags before a value ("-lnv coding" -> "-l coding -nv": getopts would read
# "nv" as the label)
pre_parse() {
    local -n out=$1
    shift
    local -A with_value=([--label]=-l [--restore]=-r [--from]=-f [--to]=-t [--path]=-p)
    local -A flags=([--list-labels]=-L [--parse-conf]=-C [--add-sync]=-a [--edit-syncs]=-e
                    [--snapshots]=-S [--dry-run]=-n [--verbose]=-v [--yes]=-y
                    [--help]=-h [--version]=-V)
    while [[ $# -gt 0 ]]; do
        if [[ -n "${flags[$1]:-}" ]]; then
            out+=("${flags[$1]}")
        elif [[ "$1" == --*=* && -n "${with_value[${1%%=*}]:-}" ]]; then
            out+=("${with_value[${1%%=*}]}" "${1#*=}")
        elif [[ -n "${with_value[$1]:-}" ]]; then
            [[ $# -gt 1 ]] || { error "$1 requires an argument"; return 1; }
            out+=("${with_value[$1]}" "$2")
            shift
        elif [[ "$1" == --?* ]]; then
            error "Unknown option: $1"
            return 1
        elif [[ "$1" =~ ^-([lr])([LCaeSnvyhV]+)$ && $# -gt 1 ]]; then
            out+=("-${BASH_REMATCH[1]}" "$2" "-${BASH_REMATCH[2]}")
            shift
        else
            out+=("$1")
        fi
        shift
    done
}

# set a string option once, never empty
# Usage: set_value VAR --option "$OPTARG"
set_value() {
    local -n _var=$1
    [[ -z "$_var" ]] || { error "$2 can only be given once"; return 1; }
    [[ -n "$3" ]] || { error "$2 must not be empty"; return 1; }
    _var=$3
}

parse_args() {
    local -a args=()
    pre_parse args "$@" || return 1
    set -- "${args[@]}"

    local opt OPTIND=1
    while getopts ":l:r:f:t:p:LCaeSnvyhV" opt; do
        case $opt in
            l) set_value LABEL --label "$OPTARG" || return 1 ;;
            r) set_value RESTORE_LABEL --restore "$OPTARG" || return 1 ;;
            f) set_value RESTORE_FROM --from "$OPTARG" || return 1 ;;
            t) set_value RESTORE_TO --to "$OPTARG" || return 1 ;;
            p) set_value RESTORE_PATH --path "$OPTARG" || return 1 ;;
            S) SNAPSHOTS=1 ;;
            y) ASSUME_YES=1 ;;
            V) VERSION=1 ;;
            L) LIST_LABELS=1 ;;
            C) PARSE_CONF=1 ;;
            a) ADD_SYNC=1 ;;
            e) EDIT_SYNCS=1 ;;
            n) DRY_RUN=1 ;;
            v) VERBOSE=1 ;;
            h) HELP=1 ;;
            \?) error "Unknown option: -$OPTARG"; return 1 ;;
            :)  error "Option -$OPTARG requires an argument"; return 1 ;;
        esac
    done
    shift $((OPTIND - 1))

    if [[ $# -gt 0 ]]; then
        error "Unexpected argument: $1"
        return 1
    fi
}

# one action at most (-L -a, list then add, is the only allowed pair);
# no action at all means a full backup
check_args() {
    (( HELP || VERSION )) && return 0

    local -a actions=()
    [[ -n "$LABEL" ]] && actions+=(--label)
    [[ -n "$RESTORE_LABEL" ]] && actions+=(--restore)
    (( SNAPSHOTS ))   && actions+=(--snapshots)
    (( LIST_LABELS )) && actions+=(--list-labels)
    (( PARSE_CONF ))  && actions+=(--parse-conf)
    (( ADD_SYNC ))    && actions+=(--add-sync)
    (( EDIT_SYNCS ))  && actions+=(--edit-syncs)

    if [[ ${#actions[@]} -gt 1 && "${actions[*]}" != "--list-labels --add-sync" ]]; then
        error "${actions[0]} cannot be used with ${actions[1]}"
        return 1
    fi
    if [[ "$LABEL" == -* || "$RESTORE_LABEL" == -* ]]; then
        error "Label must not start with a dash ($LABEL$RESTORE_LABEL)"
        return 1
    fi
    if [[ -z "$RESTORE_LABEL" ]] && { [[ -n "$RESTORE_FROM$RESTORE_TO$RESTORE_PATH" ]] || (( ASSUME_YES )); }; then
        error "--from, --to, --path and --yes can only be used with --restore"
        return 1
    fi

    [[ ${#actions[@]} -eq 0 ]] && ALL_LABELS=1
    return 0
}
