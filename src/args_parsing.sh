#!/bin/bash

# Script to manage all the arguments parsing for the project
# Only handle parsing, helpers will be in another file

# Arguments variables
LABEL=""       # specific label to process
ALL_LABELS=0          # bool to indicate if we want to process all labels
LIST_LABELS=0  # bool to indicate if we just want to list labels
ADD_SYNC=0     # bool to indicate if we are adding a sync (so launch the add_sync flow)
EDIT_SYNCS=0   # bool to indicate if we are editing syncs (so open the config YAML in editor)
PARSE_CONF=0   # bool to indicate if we want to parse the config file
DRY_RUN=0      # bool to indicate if we are in dry-run mode (only show the command)
VERBOSE=0      # bool to indicate if we are in verbose mode
HELP=0         # bool to indicate if we want help
# respectively:
#   --label <label>, -l <label>
#   --list-labels, -L
#   --add-sync, -a
#   --edit-syncs, -e
#   --dry-run, -n
#   --verbose, -v
#   --help, -h

# preparsing
pre_parse() {
    local -n args=$1
    shift # shift to get the rest of the args

    while [[ $# -gt 0 ]]; do
        case $1 in
            --label) args+=("-l" "$2"); shift ;;
            --list-labels) args+=("-L") ;;
            --parse-conf) args+=("-C") ;;
            --add-sync) args+=("-a") ;;
            --edit-syncs) args+=("-e") ;;
            --dry-run) args+=("-n") ;;
            --verbose) args+=("-v") ;;
            --help) args+=("-h") ;;
            -l?*)
                # -l followed by another letter (ex: -ln, -lnv) -> extract and reorder
                [[ $# -gt 1 ]] && args+=("-l" "$2" "-${1:2}") && shift || args+=("$1")
                ;; # -l must be at the end to have its argument <label>
            *) args+=("$1") ;;
        esac
        shift
    done
}

# Function to parse command line arguments
# Hierarchy or args:
#   --sync/-s <label>
#      --verbose/-v
#      --dry-run/-n
#   --list-labels/-L
#   --add-sync/-a
#   --edit-syncs/-e
#   --help/-h
# if bsync is alone -> synchronize all config (sync all labels)
parse_args() {
    # pre-parse long options
    local pre_args=() # array to hold pre-parsed args
    pre_parse pre_args "$@" # pre-parse the args
    OPTIND=1 # reset in case getopts has been used previously in the shell
    set -- "${pre_args[@]}" # set the positional parameters to the pre-parsed args
    # : means no error if alone, but requires argument if followed by -l
    while getopts ":l:LCaevnh" opt; do
        case $opt in
            l) LABEL=$OPTARG ;;
            L) LIST_LABELS=1 ;;
            C) PARSE_CONF=1 ;;
            a) ADD_SYNC=1 ;;
            e) EDIT_SYNCS=1 ;;
            n) DRY_RUN=1 ;;
            v) VERBOSE=1 ;;
            h) HELP=1 ;;
            \?) echo "Unknown option: -$OPTARG" >&2; exit 1 ;;
            :) echo "Option -$OPTARG requires an argument." >&2; exit 1 ;;
        esac
    done
    return 0
}

# Conflict definitions
declare -A CONFLICTS=(
    [LABEL]="LIST_LABELS ADD_SYNC EDIT_SYNCS PARSE_CONF"
    [ALL_LABELS]="LABEL LIST_LABELS ADD_SYNC EDIT_SYNCS PARSE_CONF"
    [LIST_LABELS]="EDIT_SYNCS PARSE_CONF"
    [ADD_SYNC]="EDIT_SYNCS PARSE_CONF"
    [EDIT_SYNCS]="PARSE_CONF"
)

# true if an option is set: non-empty and not 0 (works for LABEL, a string,
# and for the 0/1 flags; (( $LABEL )) would evaluate the label as arithmetic)
is_set() {
    local value="${!1}"
    [[ -n "$value" && "$value" != 0 ]]
}

# Check arguments (conflicts, required args, etc.)
check_args() {
    # If help is requested, no need to check further
    (( HELP )) && return 0

    # Check for conflicts
    local opt conflict
    for opt in "${!CONFLICTS[@]}"; do
        is_set "$opt" || continue

        for conflict in ${CONFLICTS[$opt]}; do
            if is_set "$conflict"; then
                local opt_name="${opt,,}" conflict_name="${conflict,,}"
                printf '%bError:%b --%s cannot be used with --%s\n' \
                    "$RED$BOLD" "$RESET" \
                    "${opt_name//_/-}" "${conflict_name//_/-}" >&2
                return 1
            fi
        done
    done

    if [[ -n $LABEL && $LABEL == -* ]]; then
        printf '%bError:%b Label must not start with a dash (%s)\n' \
            "$RED$BOLD" "$RESET" "$LABEL" >&2
        return 1
    fi

    if [[ -z $LABEL && \
        $LIST_LABELS -eq 0 && \
        $ADD_SYNC -eq 0 && \
        $EDIT_SYNCS -eq 0 && \
        $PARSE_CONF -eq 0 \
    ]]; then
        ALL_LABELS=1
    fi

    return 0
}
