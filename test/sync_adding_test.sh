#!/bin/bash

# Test script for sync_adding.sh

# Get the script directory and find the project root
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Source the required scripts
source "$PROJECT_ROOT/src/conf_parsing.sh"
source "$PROJECT_ROOT/src/print_format.sh"
source "$PROJECT_ROOT/src/processing/add_sync_process.sh"

# Load existing config for label checking
SYNC_FILE="$PROJECT_ROOT/test/FileSyncTest.conf"
parse_conf "$SYNC_FILE"

# Print header
change_color "$YELLOW$BOLD"
print_header "SYNC ADDING TEST"
change_color "$RESET"

echo ""
echo "This test will simulate adding a new sync configuration."
echo "We'll create a test configuration and display it."
echo ""

# Test 1: New label
echo "$(change_color "$CYAN")═══ Test 1: Adding a new label$(change_color "$RESET")"
echo ""

# Simulate user input using stdin
{
    echo "test_label"           # label
    echo "~/test/dir1"          # first dir
    echo "~/test/dir2"          # second dir
    echo ""                     # end dirs
    echo "*.tmp"                # first exclusion
    echo "node_modules/"        # second exclusion
    echo ""                     # end exclusions
    echo "/mnt/backup/test/"    # destination
} | {
    # Override EDITOR to just cat the file instead of opening it
    export EDITOR="cat"
    add_sync
}

echo ""
echo "$(change_color "$GREEN")OK: Test 1 completed$(change_color "$RESET")"
echo ""

# Test 2: Duplicate label
echo "$(change_color "$CYAN")═══ Test 2: Adding a duplicate label (should warn)$(change_color "$RESET")"
echo ""

{
    echo "coding"               # existing label
    echo "~/another/dir"        # dir
    echo ""                     # end dirs
    echo ""                     # no exclusions
    echo "/mnt/backup/coding2/" # destination
} | {
    export EDITOR="cat"
    add_sync
}

echo ""
echo "$(change_color "$GREEN")OK: Test 2 completed$(change_color "$RESET")"
echo ""

# Test 3: Minimal config (no exclusions)
echo "$(change_color "$CYAN")═══ Test 3: Minimal configuration (no exclusions)$(change_color "$RESET")"
echo ""

{
    echo "minimal"              # label
    echo "~/minimal/dir"        # single dir
    echo ""                     # end dirs
    echo ""                     # no exclusions
    echo "/mnt/backup/minimal/" # destination
} | {
    export EDITOR="cat"
    add_sync
}

echo ""
echo "$(change_color "$GREEN")OK: Test 3 completed$(change_color "$RESET")"
echo ""

# Summary
echo "$(change_color "$BOLD")═══════════════════════════$(change_color "$RESET")"
echo "$(change_color "$GREEN$BOLD")All tests completed!$(change_color "$RESET")"
echo ""
echo "Note: In real usage, \$EDITOR would open the config file for review/editing."
echo "The temporary files created during this test are in /tmp/bsync/"
echo ""

add_sync