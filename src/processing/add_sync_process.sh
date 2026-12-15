#!/bin/bash

# Script to add a sync (label, directories to synchronize, exclusions, destination)

# Sources
source "$SRC_PATH/conf_parsing.sh"
source "$SRC_PATH/print_format.sh"

# SYNC_FILE is exported from main bsync script

# get directories
get_directories() {
    local -n dirs_ref=$1
    echo "Enter directory to sync (leave empty to finish): "
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Getting directories to sync"
    while true; do
        read -rp "dir=" dir
        if [[ -z "$dir" ]]; then
            break
        fi
        dirs_ref+=("$dir")
    done
}

# get exclusions
get_exclusions() {
    local -n excludes_ref=$1
    echo "Enter exclusion pattern (leave empty to finish): "
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Getting exclusion patterns"
    while true; do
        read -rp "exclude=" exclude
        if [[ -z "$exclude" ]]; then
            break
        fi
        excludes_ref+=("$exclude")
    done
}

# check all input if everything is blank
check_unfilled() {
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Checking input completeness"
    if [[ -z "$label" || ${#dirs[@]} -eq 0 || ( -z "$dest" && -z "$DEFAULT_DEST" ) ]]; then
        echo -e "${RED}${BOLD}Error:${RESET} ${RED}Label, at least one directory, and destination (or DEFAULT_DEST) are required.${RESET}"
        [[ $VERBOSE -eq 1 ]] && echo "(verbose) Input incomplete. Exiting."
        exit 1
    fi
}

# check before adding it into the config file
check_input() {
    # add all the info into a temporary conf file
    TEMP_CONF_FILE=$(mktemp -t bsync.XXXXXX.conf) || {
        echo -e "${RED}${BOLD}Error:${RESET} ${RED}Cannot create a temporary file.${RESET}" >&2
        exit 1
    }
    {
        echo "[$label]"
        for dir in "${dirs[@]}"; do
            echo "dir=$dir"
        done
        for excl in "${excludes[@]}"; do
            echo "exclude=$excl"
        done
        [[ -n "$dest" ]] && echo "dest=$dest"
        echo ""
    } > "$TEMP_CONF_FILE"
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Temporary configuration created at: $TEMP_CONF_FILE"
    echo -e "${GREEN}Configuration created in: $TEMP_CONF_FILE${RESET}"
    
    ${EDITOR:-vi} "$TEMP_CONF_FILE"

    # the user may have emptied the file in the editor to cancel
    if ! grep -q '^[[:space:]]*\[' "$TEMP_CONF_FILE"; then
        echo -e "${YELLOW}${BOLD}Cancelled:${RESET} ${YELLOW}no section left in the configuration, nothing added.${RESET}"
        rm -f "$TEMP_CONF_FILE"
        exit 0
    fi
}

add_into_config() {
    local -n temp_file=$1
    echo -e "${BOLD}Adding configuration into main sync file: $SYNC_FILE${RESET}"
    # append the temporary conf file into the main conf file
    {
        cat "$temp_file"
    } >> "$SYNC_FILE"
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Configuration added to main sync file: $SYNC_FILE"
    rm -f "$temp_file"
}

# Main function to add a sync
add_sync() {
    echo -e "${BOLD}Adding a new sync...${RESET}"
    # load existing labels to detect duplicates
    [[ -f "$SYNC_FILE" ]] && parse_conf "$SYNC_FILE"
    # prompt for label
    read -rp "Enter sync label: " label
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Entered label: $label"
    # check if label already exists
    declare -a unique_labels
    get_unique_labels unique_labels
    local existing
    for existing in "${unique_labels[@]}"; do
        [[ -n "$label" && "$existing" == "$label" ]] || continue
        echo -e "${YELLOW}${BOLD}Warning:${RESET} ${YELLOW}Label '$label' already exists. Adding another indexed label.${RESET}"
        break
    done
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Proceeding to get directories, exclusions, and destination."
    # prompt for directories (loop until empty input)
    declare -a dirs
    get_directories dirs
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Collected ${#dirs[@]} directories."

    # prompt for exclusions (loop until empty input)
    declare -a excludes
    get_exclusions excludes
    [[ $VERBOSE -eq 1 ]] && echo "(verbose) Collected ${#excludes[@]} exclusions."

    # prompt for destination
    read -rp "Enter destination path${DEFAULT_DEST:+ (empty = $DEFAULT_DEST)}: " dest

    # check input and edit before adding
    check_unfilled
    check_input

    # add into config
    add_into_config TEMP_CONF_FILE
}    
