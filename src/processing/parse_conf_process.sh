#!/bin/bash

# Script to parse the configuration file and print its contents

# Sources
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$PROJECT_ROOT/src/conf_parsing.sh"
source "$PROJECT_ROOT/src/print_format.sh"

parse_conf_process() {
    # Just parse the configuration file to check for errors
    [[ $VERBOSE -eq 1 ]] && echo "Parsing configuration file: $SYNC_FILE"
    if ! parse_conf "$SYNC_FILE"; then
        [[ $VERBOSE -eq 1 ]] && echo "(verbose) Error: Parsing configuration file." >&2
        exit 1
    else
        if [[ $VERBOSE -eq 1 ]]; then 
            echo "(verbose) Success: Configuration file parsed successfully."
            echo
        fi
        print_config
    fi
}