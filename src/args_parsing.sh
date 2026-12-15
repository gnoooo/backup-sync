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
ALL_LABELS=0    # set by check_args when no action is given (full backup)

# translate long options to short ones for getopts, and reorder a grouped
# "-lnv coding" into "-l coding -nv" (getopts would read "nv" as the label)
pre_parse() {
    local -n out=$1
    shift
    while [[ $# -gt 0 ]]; do
        case $1 in
            --label=*)     out+=(-l "${1#*=}") ;;
            --label)       [[ $# -gt 1 ]] || { error "--label requires an argument"; return 1; }
                           out+=(-l "$2"); shift ;;
            --list-labels) out+=(-L) ;;
            --parse-conf)  out+=(-C) ;;
            --add-sync)    out+=(-a) ;;
            --edit-syncs)  out+=(-e) ;;
            --dry-run)     out+=(-n) ;;
            --verbose)     out+=(-v) ;;
            --help)        out+=(-h) ;;
            --?*)          error "Unknown option: $1"; return 1 ;;
            *)
                if [[ $1 =~ ^-l[LCaevnh]+$ && $# -gt 1 ]]; then
                    out+=(-l "$2" "-${1:2}"); shift
                else
                    out+=("$1")
                fi ;;
        esac
        shift
    done
}

parse_args() {
    local -a args=()
    pre_parse args "$@" || return 1
    set -- "${args[@]}"

    local opt OPTIND=1
    while getopts ":l:LCaevnh" opt; do
        case $opt in
            l)
                [[ -z "$LABEL" ]] || { error "Only one --label can be given"; return 1; }
                [[ -n "$OPTARG" ]] || { error "The label must not be empty"; return 1; }
                LABEL=$OPTARG ;;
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
    (( HELP )) && return 0

    local -a actions=()
    [[ -n "$LABEL" ]] && actions+=(--label)
    (( LIST_LABELS )) && actions+=(--list-labels)
    (( PARSE_CONF ))  && actions+=(--parse-conf)
    (( ADD_SYNC ))    && actions+=(--add-sync)
    (( EDIT_SYNCS ))  && actions+=(--edit-syncs)

    if [[ ${#actions[@]} -gt 1 && "${actions[*]}" != "--list-labels --add-sync" ]]; then
        error "${actions[0]} cannot be used with ${actions[1]}"
        return 1
    fi
    if [[ "$LABEL" == -* ]]; then
        error "Label must not start with a dash ($LABEL)"
        return 1
    fi

    [[ ${#actions[@]} -eq 0 ]] && ALL_LABELS=1
    return 0
}
