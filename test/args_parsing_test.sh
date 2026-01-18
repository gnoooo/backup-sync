#!/bin/bash

# Test script for argument parsing

# Get the script directory and find the project root
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Source the required scripts
source "$PROJECT_ROOT/src/args_parsing.sh"
source "$PROJECT_ROOT/src/print_format.sh"

# Test counter
TOTAL_TESTS=0
PASSED_TESTS=0
FAILED_TESTS=0

# Function to reset all argument variables
reset_args() {
    LABEL=""
    LIST_LABELS=0
    ADD_SYNC=0
    EDIT_SYNCS=0
    DRY_RUN=0
    VERBOSE=0
    HELP=0
}

# Function to run a test case
run_test() {
    local test_name="$1"
    shift
    local args=("$@")
    
    TOTAL_TESTS=$((TOTAL_TESTS + 1))
    reset_args
    
    echo "$(change_color "$CYAN")Test #$TOTAL_TESTS:$(change_color "$RESET") $test_name"
    echo "  Args: ${args[@]}"
    
    # Parse arguments
    if parse_args "${args[@]}"; then
        if check_args; then
            echo "  $(change_color "$GREEN")OK: PASSED$(change_color "$RESET")"
            echo "    LABEL='$LABEL' LIST_LABELS=$LIST_LABELS ADD_SYNC=$ADD_SYNC"
            echo "    EDIT_SYNCS=$EDIT_SYNCS DRY_RUN=$DRY_RUN VERBOSE=$VERBOSE HELP=$HELP"
            PASSED_TESTS=$((PASSED_TESTS + 1))
        else
            echo "  $(change_color "$RED")KO: FAILED$(change_color "$RESET") (check_args returned error)"
            FAILED_TESTS=$((FAILED_TESTS + 1))
        fi
    else
        echo "  $(change_color "$RED")KO: FAILED$(change_color "$RESET") (parse_args returned error)"
        FAILED_TESTS=$((FAILED_TESTS + 1))
    fi
    echo ""
}

# Function to run a test case that should fail
run_fail_test() {
    local test_name="$1"
    shift
    local args=("$@")
    
    TOTAL_TESTS=$((TOTAL_TESTS + 1))
    reset_args
    
    echo "$(change_color "$CYAN")Test #$TOTAL_TESTS:$(change_color "$RESET") $test_name $(change_color "$YELLOW")(should fail)$(change_color "$RESET")"
    echo "  Args: ${args[@]}"
    
    # Parse arguments
    parse_args "${args[@]}" 2>/dev/null
    if ! check_args 2>/dev/null; then
        echo "  $(change_color "$GREEN")OK: PASSED$(change_color "$RESET") (Failed as expected)"
        PASSED_TESTS=$((PASSED_TESTS + 1))
    else
        echo "  $(change_color "$RED")KO: FAILED$(change_color "$RESET") (Should have failed but didn't)"
        FAILED_TESTS=$((FAILED_TESTS + 1))
    fi
    echo ""
}

# Print header
change_color "$YELLOW$BOLD"
print_header "ARGUMENTS PARSING TEST SUITE"
change_color "$RESET"
echo ""

echo "$(change_color "$BOLD")--- VALID ARGUMENT TESTS ---$(change_color "$RESET")"
echo ""

# Test 1: No arguments (should sync all)
run_test "No arguments" 

# Test 2: Help flag (short)
run_test "Help flag (short)" -h

# Test 3: Help flag (long)
run_test "Help flag (long)" --help

# Test 4: Specific label (short)
run_test "Specific label (short)" -l "coding"

# Test 5: Specific label (long)
run_test "Specific label (long)" --label "photos"

# Test 6: Label with verbose
run_test "Label with verbose" -l "coding" -v

# Test 7: Label with dry-run
run_test "Label with dry-run" -l "coding" -n

# Test 8: Label with verbose and dry-run
run_test "Label with verbose and dry-run" -l "coding" -v -n

# Test 9: List labels (short)
run_test "List labels (short)" -L

# Test 10: List labels (long)
run_test "List labels (long)" --list-labels

# Test 11: Add sync (short)
run_test "Add sync (short)" -a

# Test 12: Add sync (long)
run_test "Add sync (long)" --add-sync

# Test 13: Edit syncs (short)
run_test "Edit syncs (short)" -e

# Test 14: Edit syncs (long)
run_test "Edit syncs (long)" --edit-syncs

# Test 15: Verbose only
run_test "Verbose only" -v

# Test 16: Dry-run only
run_test "Dry-run only" -n

# Test 17: Verbose and dry-run
run_test "Verbose and dry-run" -v -n

echo ""
echo "$(change_color "$BOLD")--- INVALID ARGUMENT TESTS (Conflicts) ---$(change_color "$RESET")"
echo ""

# Test 18: Label with list-labels (conflict)
run_fail_test "Label with list-labels" -l "coding" -L

# Test 19: Label with add-sync (conflict)
run_fail_test "Label with add-sync" -l "coding" -a

# Test 20: Label with edit-syncs (conflict)
run_fail_test "Label with edit-syncs" -l "coding" -e

# Test 21: List-labels with add-sync (conflict)
run_fail_test "List-labels with add-sync" -L -a

# Test 22: List-labels with edit-syncs (conflict)
run_fail_test "List-labels with edit-syncs" -L -e

# Test 23: Add-sync with edit-syncs (conflict)
run_fail_test "Add-sync with edit-syncs" -a -e

# Test 24: Triple conflict
run_fail_test "Label + list-labels + add-sync" -l "coding" -L -a

echo ""
echo "$(change_color "$BOLD")--- MIXED ORDER TESTS ---$(change_color "$RESET")"
echo ""

# Test 25: Arguments in different order
run_test "Dry-run before label" -n -l "coding" -v

# Test 26: Verbose at the end
run_test "Label, dry-run, then verbose" -l "photos" -n -v

# Test 27: All flags before label
run_test "Flags before label" -v -n -l "documents"

echo ""
echo "$(change_color "$BOLD")--- TEST SUMMARY ---$(change_color "$RESET")"
echo ""

# Summary
if [[ $FAILED_TESTS -eq 0 ]]; then
    change_color "$GREEN$BOLD"
    echo "OK: ALL TESTS PASSED"
else
    change_color "$RED$BOLD"
    echo "KO: SOME TESTS FAILED"
fi
change_color "$RESET"

echo ""
echo "Total tests: $TOTAL_TESTS"
echo "$(change_color "$GREEN")Passed: $PASSED_TESTS$(change_color "$RESET")"
if [[ $FAILED_TESTS -gt 0 ]]; then
    echo "$(change_color "$RED")Failed: $FAILED_TESTS$(change_color "$RESET")"
fi
echo ""

# Exit with appropriate code
if [[ $FAILED_TESTS -eq 0 ]]; then
    exit 0
else
    exit 1
fi
