#!/bin/bash

# Test script for backup snapshot system

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
RESET='\033[0m'

# Test configuration
TEST_DIR="/tmp/bsync_snapshot_test"
DEST_DIR="$TEST_DIR/backups"
SOURCE_DIR="$TEST_DIR/source"

echo -e "${BLUE}========================================${RESET}"
echo -e "${BLUE}  Backup Snapshot System Test${RESET}"
echo -e "${BLUE}========================================${RESET}"
echo ""

# Clean up previous test
if [[ -d "$TEST_DIR" ]]; then
    echo -e "${YELLOW}Cleaning up previous test...${RESET}"
    rm -rf "$TEST_DIR"
fi

# Create test structure
echo -e "${GREEN}Setting up test environment...${RESET}"
mkdir -p "$SOURCE_DIR"
mkdir -p "$DEST_DIR"

# Create test files
echo "Initial content - version 1" > "$SOURCE_DIR/file1.txt"
echo "Another file - version 1" > "$SOURCE_DIR/file2.txt"
echo "This file won't change" > "$SOURCE_DIR/unchanged.txt"

# Source the roll backup script
SCRIPT_DIR="$(cd "$(dirname "$0")/../src/processing" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
source "$PROJECT_ROOT/src/print_format.sh"
source "$SCRIPT_DIR/../processing/roll_backup.sh"

# Set test variables
export VERBOSE=1
export DRY_RUN=0
NB_SNAPSHOTS=3

echo ""
echo -e "${BLUE}Test 1: Individual sync (should use latest/)${RESET}"
echo "------------------------------------"
dest=$(get_snapshot_dest "$DEST_DIR" "$NB_SNAPSHOTS" 0)  # is_full_backup=0
echo -e "${GREEN}Destination: $dest${RESET}"
rsync -a "$SOURCE_DIR/" "$dest/"
echo -e "${GREEN}OK: Synced to: $dest${RESET}"
ls -la "$DEST_DIR"

echo ""
echo -e "${BLUE}Test 2: Another individual sync (should overwrite latest/)${RESET}"
echo "------------------------------------"
echo "Modified content - version 2" > "$SOURCE_DIR/file1.txt"
sleep 1
dest=$(get_snapshot_dest "$DEST_DIR" "$NB_SNAPSHOTS" 0)  # is_full_backup=0
echo -e "${GREEN}Destination: $dest${RESET}"
rsync -a "$SOURCE_DIR/" "$dest/"
echo -e "${GREEN}OK: Synced to: $dest${RESET}"

echo ""
echo -e "${BLUE}Test 3: First full backup (should create timestamped snapshot)${RESET}"
echo "------------------------------------"
SNAPSHOT_DATETIME=""  # Reset to get new timestamp
dest=$(get_snapshot_dest "$DEST_DIR" "$NB_SNAPSHOTS" 1)  # is_full_backup=1
echo -e "${GREEN}Destination: $dest${RESET}"
rsync -a "$SOURCE_DIR/" "$dest/"
echo -e "${GREEN}OK: Created snapshot: $dest${RESET}"
sleep 2
ls -la "$DEST_DIR"

echo ""
echo -e "${BLUE}Test 4: Second full backup (new timestamp)${RESET}"
echo "------------------------------------"
echo "New file - version 3" > "$SOURCE_DIR/file3.txt"
SNAPSHOT_DATETIME=""  # Reset to get new timestamp
sleep 2
dest=$(get_snapshot_dest "$DEST_DIR" "$NB_SNAPSHOTS" 1)  # is_full_backup=1
echo -e "${GREEN}Destination: $dest${RESET}"
rsync -a "$SOURCE_DIR/" "$dest/"
echo -e "${GREEN}OK: Created snapshot: $dest${RESET}"
ls -la "$DEST_DIR"

echo ""
echo -e "${BLUE}Test 5: Third full backup (new timestamp)${RESET}"
echo "------------------------------------"
echo "Modified again" > "$SOURCE_DIR/file2.txt"
SNAPSHOT_DATETIME=""  # Reset to get new timestamp
sleep 2
dest=$(get_snapshot_dest "$DEST_DIR" "$NB_SNAPSHOTS" 1)  # is_full_backup=1
echo -e "${GREEN}Destination: $dest${RESET}"
rsync -a "$SOURCE_DIR/" "$dest/"
echo -e "${GREEN}OK: Created snapshot: $dest${RESET}"
ls -la "$DEST_DIR"

echo ""
echo -e "${BLUE}Test 6: Fourth full backup (should remove oldest)${RESET}"
echo "------------------------------------"
echo "NB_SNAPSHOTS=$NB_SNAPSHOTS, so oldest snapshot should be removed"
SNAPSHOT_DATETIME=""  # Reset to get new timestamp
sleep 2
dest=$(get_snapshot_dest "$DEST_DIR" "$NB_SNAPSHOTS" 1)  # is_full_backup=1
echo -e "${GREEN}Destination: $dest${RESET}"
rsync -a "$SOURCE_DIR/" "$dest/"
echo -e "${GREEN}OK: Created snapshot: $dest${RESET}"
ls -la "$DEST_DIR"

echo ""
echo -e "${BLUE}Test 7: Verifying directory structure${RESET}"
echo "------------------------------------"
echo "Contents of $DEST_DIR:"
tree -L 2 "$DEST_DIR" 2>/dev/null || find "$DEST_DIR" -maxdepth 2 -type d

echo ""
echo -e "${BLUE}Test 8: Another individual sync (latest/ should still exist)${RESET}"
echo "------------------------------------"
dest=$(get_snapshot_dest "$DEST_DIR" "$NB_SNAPSHOTS" 0)  # is_full_backup=0
echo -e "${GREEN}Destination: $dest${RESET}"
rsync -a "$SOURCE_DIR/" "$dest/"
echo -e "${GREEN}OK: Synced to: $dest${RESET}"

echo ""
echo -e "${BLUE}Test 9: Final state${RESET}"
echo "------------------------------------"
display_roll_info "$DEST_DIR" "$NB_SNAPSHOTS" 0

echo ""
echo -e "${BLUE}========================================${RESET}"
echo -e "${GREEN}Tests completed!${RESET}"
echo -e "${BLUE}========================================${RESET}"
echo ""
echo "Expected results:"
echo "  - 1 latest/ directory (for individual syncs)"
echo "  - $NB_SNAPSHOTS timestamped directories (snapshots)"
echo ""
echo "Test directory preserved at: $TEST_DIR"
echo "To clean up: rm -rf $TEST_DIR"
