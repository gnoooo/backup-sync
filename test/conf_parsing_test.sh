#!/bin/bash

# Test script for .conf parsing

# Get the script directory and find the project root
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Source the required scripts
source "$PROJECT_ROOT/src/conf_parsing.sh"
source "$PROJECT_ROOT/src/print_format.sh"

CONF_FILE="$PROJECT_ROOT/test/FileSyncTest.conf"

# Print header
change_color "$YELLOW$BOLD"
print_header "CONF PARSING TEST"
change_color "$RESET"

# Measure parsing time
start_time=$(date +%s.%N)

# Parse CONF
parse_conf "$CONF_FILE"

end_time=$(date +%s.%N)
parsing_time=$(echo "$end_time - $start_time" | bc)

echo "$(change_color "$GREEN")OK: Parsing completed in ${parsing_time}s$(change_color "$RESET")"
echo "Found labels: ${LABELS[@]}"
echo ""

# Iterate over each label
print_config
