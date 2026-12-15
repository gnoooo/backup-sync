# Backup-Sync : Technical architecture 

## Overview

`bsync` is a bash tool designed to facilitate file synchronization via rsync with label-based configuration management. The project follows a modular architecture with separation of concerns.

## Project structure

```
backup-sync/
├── bin/
│   └── bsync                # Main entry point
├── src/
│   ├── args_parsing.sh          # CLI argument parsing
│   ├── conf_parsing.sh          # Configuration file parsing
│   ├── print_format.sh          # ANSI color codes and formatting
│   ├── print_help.sh            # Help messages
│   ├── processing.sh            # Main process orchestrator
│   └── processing/
│       ├── label_process.sh          # Single label synchronization
│       ├── all_labels_process.sh     # Full backup (all labels with snapshots)
│       ├── list_labels_process.sh    # Available labels listing
│       ├── add_sync_process.sh       # Interactive configuration addition
│       ├── edit_syncs_process.sh     # Configuration file editing
│       ├── parse_conf_process.sh     # Parsed configuration display
│       └── snapshots_manager.sh      # Snapshot rotation and timestamping
├── test/
│   ├── args_parsing_test.sh     # CLI argument parse testing
│   ├── conf_parsing_test.sh     # Configuration file parse testing
│   ├── sync_adding_test.sh      # Interactive configuration addition testing
│   ├── roll_backup_test.sh      # Snapshot system testing
│   └── FileSyncTest.conf        # Synchronization definitions test
├── install.sh               # System-wide installation script
├── uninstall.sh             # Uninstallation script
├── bsync.conf               # Global configuration (rsync, snapshots, editor, etc.)
└── FileSync.conf            # Synchronization definitions
```

## Path management system

`bsync` automatically detects its execution context and adjusts paths accordingly. This allows the tool to work seamlessly in both development and installed environments without any configuration.

### Detection mechanism

Located in `bin/bsync`, the detection checks for the presence of `install.sh`:

```bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ -f "$SCRIPT_DIR/../install.sh" ]]; then
    # Development mode
    PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
    export SRC_PATH="$PROJECT_ROOT/src"
    CONF_DIR="$PROJECT_ROOT"
else
    # Installed mode
    export SRC_PATH="/usr/local/share/backup-sync/src"
    CONF_DIR="$HOME/.config/bsync"
fi
```

### Exported variables

These variables are exported and available to all child scripts:

- `SRC_PATH`: Path to source scripts directory
- `SYNC_FILE`: Path to FileSync.conf configuration file

**Benefits:**
- No hardcoded paths in any script
- No need for a separate `paths.conf` file
- Seamless transition between development and production
- All scripts access paths through environment variables

## Execution flow

### 1. Entry point (`bin/bsync`)

**Responsibilities:**
- Automatic path detection (development vs installed mode)
- Global configuration loading
- Module loading
- Argument parsing with `parse_args()`
- Validation with `check_args()`
- Dispatch to `main_process()`

**Path detection mechanism:**
The script automatically detects its execution context:

- **Development mode** (if `install.sh` exists alongside the script):
  - `SRC_PATH` = `<project_root>/src/`
  - `CONF_DIR` = `<project_root>/`
  - Uses project directory configuration files

- **Installed mode** (running from `/usr/local/bin/`):
  - `SRC_PATH` = `/usr/local/share/backup-sync/src/`
  - `CONF_DIR` = `~/.config/bsync/`
  - Uses user configuration directory

**Global variables exported:**
- `SRC_PATH`: Path to source scripts (exported for all child scripts)
- `SYNC_FILE`: Path to FileSync.conf (exported)
- `common_prefix()`: Utility function to extract common path prefix

### 2. Argument parsing (`src/args_parsing.sh`)

**State variables:**
```bash
LABEL=""       # Label to process (-l, --label)
LIST_LABELS=0  # Display labels (-L, --list-labels)
ADD_SYNC=0     # Addition mode (-a, --add-sync)
EDIT_SYNCS=0   # Edition mode (-e, --edit-syncs)
PARSE_CONF=0   # Display parsed config (-C, --parse-conf)
DRY_RUN=0      # Simulation mode (-n, --dry-run)
VERBOSE=0      # Verbose mode (-v, --verbose)
HELP=0         # Display help (-h, --help)
SYNC_ALL=0     # Sync all labels (bsync without args)
```

**Main functions:**
- `pre_parse()`: Conversion of long options to short
    - Because since `getopts` is used, by default long options are not supported (`getopt` exists, but it is not a POSIX standard)
- `parse_args()`: Parsing with `getopts`
- `check_args()`: Argument combination validation and conflict check

**Argument validation:**
- Only one mode at a time (label, list, add, edit, parse, sync_all)
- `-a` can be combined with `-L`
- `-n` and `-v` are modifiers applicable to modes
- If no arguments provided: defaults to `SYNC_ALL=1` (full backup mode)

### 3. Configuration parsing (`src/conf_parsing.sh`)

**File format (INI-like):**
```ini
[label]
dir = /path/to/dir1
dir = /path/to/dir2
exclude = exclude1  # exclusion pattern 
dest = /destination/path
```

**Data structure:**
```bash
# Global associative array
declare -g -A CONFIG=()

# Indexed label array (to handle duplications)
declare -g -a LABELS=()  # e.g., ["coding:0", "coding:1", "photos:0"]

# Keys in CONFIG:
# "$label:$index.label"     = label name
# "$label:$index.index"     = numeric index
# "$label:$index.dirs"      = newline-separated paths
# "$label:$index.excludes"  = newline-separated exclusions
# "$label:$index.dest"      = destination
```

**Access functions:**
- `parse_conf(file)`: Parses file and fills `CONFIG/LABELS`
- `get_unique_labels(array_ref)`: Returns unique labels
- `get_labels_by_name(label, array_ref)`: Returns all indices of a label
- `get_dirs(indexed_label, array_ref)`: Extracts directories
- `get_excludes(indexed_label, array_ref)`: Extracts exclusions
- `get_dest(indexed_label)`: Returns destination (or `DEFAULT_DEST`)

**Duplication handling:**
Labels can be repeated in the configuration file. Each occurrence receives a unique index:
```ini
[photos]     # photos:0
[coding]     # coding:0
[photos]     # photos:1
```

### 4. Orchestration (`src/processing.sh`)

**`main_process()` function:**
Flag-based dispatch (flag managed by args parsing):
```bash
if [[ $LIST_LABELS -eq 1 ]]; then
    list_labels
    [[ $ADD_SYNC -eq 1 ]] && add_sync
elif [[ $SYNC_ALL -eq 1 ]]; then
    all_labels_process        # Full backup mode
elif [[ -n "$LABEL" ]]; then
    label_process             # Single label sync
elif [[ $ADD_SYNC -eq 1 ]]; then
    add_sync
elif [[ $EDIT_SYNCS -eq 1 ]]; then
    edit_syncs
elif [[ $PARSE_CONF -eq 1 ]]; then
    parse_conf_process
fi
```

### 5. Snapshot management (`src/processing/snapshots_manager.sh`)

The snapshot system manages timestamped backups with automatic rotation.

**Global state:**
```bash
SNAPSHOT_DATETIME=""  # Shared timestamp for entire backup session, in bsync.conf
```

**Core functions:**

#### `get_snapshot_datetime()`
Creates or returns the session timestamp:
```bash
# Called once at start of all_labels_process()
# Exported to ensure all labels use same timestamp
export SNAPSHOT_DATETIME=$(date +"%Y-%m-%d_%H-%M-%S")
```

#### `get_snapshot_dest(original_dest, nb_snapshots, is_full_backup)`
Determines backup destination based on mode:

**Individual sync (`is_full_backup=0`):**
```
latest/           # Always uses same directory (oversync)
```

**Full backup (`is_full_backup=1`):**
```
snapshots/     # Timestamped snapshot
```

**No rotation (`NB_SNAPSHOTS <= 1`):**
```
snapshots/                  # Direct sync
```

#### `cleanup_old_snapshots(dest_base, nb_snapshots)`
Automatic removal of old snapshots:
1. Find all timestamped directories: `YYYY-MM-DD_HH-MM-SS`
2. Sort by date (most recent first)
3. Remove snapshots beyond `NB_SNAPSHOTS` limit
4. Never touches `latest/` directory

#### `display_roll_info(dest_base, nb_snapshots, is_full_backup)`
Shows backup status:
- Current mode (individual/full)
- Number of snapshots to keep
- List of existing snapshots with sizes
- Latest directory if exists

**Directory structure created:**
```
/mnt/nas/backups/
├── latest/                    # Individual syncs (bsync -l label)
│   ├── home/gno/Documents/
│   └── home/gno/Pictures/
└── snapshots/
    ├── 2026-01-22_18-42-04/      # Full backup snapshot
    │   └── ... # all labels data
    ├── 2026-01-21_14-30-15/      # Previous snapshot
    │   └── ... # all labels data
    └── 2026-01-20_09-15-00/      # Older snapshot
        └── ... # all labels data
```

### 6. Full backup process (`src/processing/all_labels_process.sh`)

Orchestrates complete system backup with snapshots.

**Execution flow:**
```bash
all_labels_process() {
    # 1. Parse configuration
    parse_conf "$SYNC_FILE"
    
    # 2. Initialize unique snapshot timestamp
    export SNAPSHOT_DATETIME=$(date +"%Y-%m-%d_%H-%M-%S")
    
    # 3. Get all unique labels
    get_unique_labels unique_labels
    
    # 4. Sync each label with full backup flag
    for label_name in "${unique_labels[@]}"; do
        get_labels_by_name "$label_name" matching_labels
        
        for indexed_label in "${matching_labels[@]}"; do
            IS_FULL_BACKUP=1 execute_sync "$indexed_label"
        done
    done
}
```

**Key features:**
- **Single timestamp:** All labels share same `SNAPSHOT_DATETIME`
- **Atomic session:** Entire backup goes to one timestamped directory
- **Rotation:** Old snapshots cleaned automatically per `NB_SNAPSHOTS`
- **Environment variable:** `IS_FULL_BACKUP=1` passed to `execute_sync()`

### 7. Synchronization process (`src/processing/label_process.sh`)

**3-step architecture:**

#### Step 1: Validation and retrieval
```bash
label_process() {
    parse_conf "$SYNC_FILE"
    validate_label "$LABEL"
    
    declare -a matching_labels
    get_labels_by_name "$LABEL" matching_labels
    
    for indexed_label in "${matching_labels[@]}"; do
        execute_sync "$indexed_label"
    done
}
```

#### Step 2: Snapshot destination determination
```bash
execute_sync(indexed_label) {
    # Data retrieval
    dest=$(get_dest "$indexed_label")
    get_dirs "$indexed_label" dirs
    get_excludes "$indexed_label" excludes
    
    # Snapshot system integration
    local is_full_backup=${IS_FULL_BACKUP:-0}  # Set by all_labels_process
    
    if [[ -n "$NB_SNAPSHOTS" ]] && [[ "$NB_SNAPSHOTS" -gt 1 ]]; then
        display_roll_info "$dest" "$NB_SNAPSHOTS" "$is_full_backup"
        dest=$(get_snapshot_dest "$dest" "$NB_SNAPSHOTS" "$is_full_backup")
    fi
    
    # Common prefix and command construction
    common=$(common_prefix "${dirs[@]}")
    cmd=$(build_rsync_command excludes dirs "$dest" "$common" $DRY_RUN)
    
    # Execution
    if [[ $DRY_RUN -eq 1 ]]; then
        display_dry_run_info ...
        eval "$cmd"
    else
        run_with_progress "$cmd"
    fi
}
```

**Path construction:**
```bash
# Ensure proper directory separator
local full_dest="${dest}/${common#/}"
full_dest="${full_dest//\/\//\/}"  # Remove double slashes
mkdir -p "$full_dest"
```

#### Step 3: Execution with progress bar

**Technical mechanism:**
1. **Capture with `script`:**
   ```bash
   script -qfc "$cmd" "$tmp_output" >/dev/null 2>&1
   ```
   - `script` forces rsync to think it's connected to a TTY
   - Disables output buffering
   - Captures all carriage returns (`\r`) used by rsync

2. **Background monitoring:**
   ```bash
   (
       while kill -0 $$ 2>/dev/null; do
           # Read temporary file
           content=$(tail -c 500 "$tmp_output" | tr -d '\0')
           line="${content##*$'\r'}"  # Extract after last \r
           line="${line%%Script done*}"  # Remove script message
           
           # Extract with regex
           if [[ $line =~ format_regex ]]; then
               # Display progress bar
               printf '\r[====>    ] %d%% / %s / %s / %s  ' ...
           fi
           sleep 0.2
       done
   ) &
   ```

3. **Parsed rsync format:**
   ```
   70.99M  99%  377.28MB/s    0:00:14 (xfr#18, to-chk=5/28)
   ```
   
   **Capture regex:**
   ```bash
   ([0-9.]+[KMGT]?)        # Transferred size
   [[:space:]]+
   ([0-9]+)%               # Percentage
   [[:space:]]+
   ([0-9.]+[KMGT]?B/s)     # Speed
   [[:space:]]+
   ([0-9]{1,2}:[0-9]{2}:[0-9]{2})  # Time (h:mm:ss)
   [[:space:]]+\([[:space:]]*xfr   # Anchor: " (xfr"
   ```

4. **Dynamic display:**
   - Hidden cursor: `\033[?25l`
   - Carriage return to rewrite: `\r`
   - Progressive bar with `=` and `>` characters
   - Cursor shown again: `\033[?25h`

**Cleanup handling:**
```bash
kill $monitor_pid 2>/dev/null
wait $monitor_pid 2>/dev/null
printf '\n' >&2
printf '\033[?25h' >&2  # Show cursor again
rm -f "$tmp_output"
```

## Global configuration (`bsync.conf`)

**Environment variables:**
```bash
DEFAULT_DEST="/mnt/nas/backups/"     # Default destination
NB_SNAPSHOTS=5                       # Number of timestamped snapshots to keep
EDITOR="vim"                         # Editor for editing
RSYNC_OPT="-ah"                      # rsync options
RSYNC_OUT=""                         # rsync output handling
```

**Snapshot behavior:**
- `NB_SNAPSHOTS > 1`: Enables rotation system
  - Individual syncs → `dest/latest/`
  - Full backups → `dest/YYYY-MM-DD_HH-MM-SS/`
- `NB_SNAPSHOTS ≤ 1`: Direct sync to `dest/` (no subdirectories)

**Recommended rsync options:**
- `-a`: Archive (preserves permissions, timestamps, etc.)
- `-h`: Human-readable (readable sizes)

## Formatting and colors (`src/print_format.sh`)

**Defined ANSI codes:**
```bash
RESET='\033[0m'
BOLD='\033[1m'
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
```

**Usage:**

In `echo -e`:
```bash
echo -e "${RED}${BOLD}Error:${RESET} ${RED}Message${RESET}"
```
or with function:
```bash
change_color($RED) # or whatsoever
echo "Error: Message"
change_color($RESET)
```
Note: There is a better control in `echo -e`, `change_color()` is useful if you're forced to use `cat << EOF` or else.

## Auxiliary processes

### Full backup (`all_labels_process.sh`)
- Initializes unique snapshot timestamp
- Iterates over all labels
- Sets `IS_FULL_BACKUP=1` for each sync
- All backups go to same timestamped directory

### Snapshot management (`snapshots_manager.sh`)
- Creates/retrieves session timestamp
- Determines destination (latest/ or timestamped/)
- Cleans old snapshots automatically
- Displays backup status information

### Synchronization addition (`add_sync_process.sh`)
- Interactive mode with prompts
- Path validation
- Optional exclusion addition
- Formatted writing to FileSync.conf

### Label listing (`list_labels_process.sh`)
- Parses configuration
- Extracts unique labels
- Displays with occurrence count

### Editing (`edit_syncs_process.sh`)
- Opens FileSync.conf with $EDITOR

### Config display (`parse_conf_process.sh`)
- Parses and displays internal CONFIG structure

## Conventions and best practices

### Error Handling
- Error messages to `stderr`: `>&2`
- Exit codes: `exit 1` for failures
- Upstream data validation

### Verbose
- No color when verbose message, because it could be pip into a file, and we don't want ANSI color code
- Always put `(verbose)` before, to help troubleshooting using `grep` or else
- Avoid too much verbose, be concise and use it only if we have to print a value or before a critical initialization

### Local vs global variables
- **Global:** `CONFIG`, `LABELS`, argument flags
- **Local:** Systematic `local` in functions
- **References:** `local -n` to pass arrays

### Adding a script in `processing/`
The `processing/` folder contains modular scripts that handle specific CLI arguments. Each script implements a distinct feature or operation mode.

**Naming convention:**
- **Main scripts (`*_process.sh`):** Handle a specific CLI argument/mode directly
  - `label_process.sh` : handles `-l/--label` argument
  - `add_sync_process.sh` : handles `-a/--add-sync` argument
  - `all_labels_process.sh` : handles full backup mode (no args)
  - `list_labels_process.sh` : handles `-L/--list-labels` argument

- **Auxiliary scripts (other suffixes):** Support functionality for complex features
  - `snapshots_manager.sh` : snapshot rotation logic (used by multiple processes)
  - Could be `*_helper.sh`, `*_manager.sh`, `*_utils.sh`, etc.

**When to split a script:**
If a `*_process.sh` file becomes too large or contains distinct logical blocks, extract reusable functions into separate auxiliary scripts. This maintains clarity and enables code reuse across multiple processes.

**Integration steps:**
1. Create the script in `src/processing/`
2. Source it in `src/processing.sh`
3. Call the main function from `main_process()` based on argument flags

### Tilde expansion
All user paths are expanded via Bash.

### Path handling
- Trailing slash removal
- Common prefix calculated with `common_prefix()`
- Destination constructed: `${dest}${common#/}`

### Command security
- Quotes around variables: `"$var"`
- eval only for rsync after secure construction
- Basename on exclusions to avoid absolute paths

## Maintenance points of attention

### Progress bar
- **Fragile:** Depends on exact rsync `--info=progress2` format
- **Buffering:** Requires `script` to disable buffering
- **Parsing:** Regex must stop precisely at the right place
- **Cleanup:** Always kill monitoring process
- **Two spaces after time:** Workaround to avoid spurious display 
    - e.g., `[=======================================>] 100% / 70.99M / 4.04MB/s / 0:00:1600`
    - So two space at the end to write above the two `00`

### Configuration parsing
- Supports label duplications
- Does not handle nested sections
- Multiple values are concatenated with `\n`

### Compatibility
- Bash 4+ required (associative arrays)
- External commands: `rsync`, `script`, `strings`, `tr`, `grep`, `tail`
- ANSI codes: Compatible terminal required

### Performance
- `sleep 0.2` in monitoring loop (5 updates/second)
- `tail -c 500` to limit temp file reading
- Fast regex parsing, no unnecessary subshells

## Simplified Flow Diagram

```
bsync [no args]
  │
  ├─> parse_args() ─> Global state variables (SYNC_ALL=1 if no args)
  │
  ├─> check_args() ─> Validation
  │
  └─> main_process()
       │
       ├─> [LIST] list_labels
       │     └─> parse_conf() ─> get_unique_labels()
       │
       ├─> [SYNC_ALL] all_labels_process (full backup)
       │     ├─> parse_conf()
       │     ├─> export SNAPSHOT_DATETIME
       │     ├─> get_unique_labels()
       │     └─> for each label:
       │           └─> IS_FULL_BACKUP=1 execute_sync()
       │                 ├─> get_snapshot_dest() → timestamped dir
       │                 ├─> cleanup_old_snapshots()
       │                 └─> rsync to YYYY-MM-DD_HH-MM-SS/
       │
       ├─> [LABEL] label_process (single label)
       │     ├─> parse_conf()
       │     ├─> validate_label()
       │     ├─> get_labels_by_name()
       │     └─> for each: execute_sync()
       │           ├─> get_snapshot_dest() → latest/ dir
       │           ├─> get_dirs/excludes/dest()
       │           ├─> build_rsync_command()
       │           └─> script + monitoring + rsync
       │
       ├─> [ADD] add_sync (interactive)
       │
       ├─> [EDIT] edit_syncs ($EDITOR)
       │
       └─> [PARSE] parse_conf_process (debug)
```

## Installation and deployment

### Installation script (`install.sh`)

Installs bsync system-wide with proper permissions:

```bash
sudo ./install.sh
```

**Installation locations:**
- Binary: `/usr/local/bin/bsync`
- Sources: `/usr/local/share/backup-sync/src/`
- Documentation: `/usr/local/share/doc/backup-sync/`
- User config: `~/.config/bsync/` (created if doesn't exist)

**What it does:**
1. Creates system directories
2. Installs binary with execute permissions
3. Copies source files with appropriate permissions
4. Copies documentation
5. Creates user configuration templates (if they don't exist)

### Uninstallation script (`uninstall.sh`)

Removes bsync from the system:

```bash
sudo ./uninstall.sh
```

**Actions:**
1. Removes binary from `/usr/local/bin/`
2. Removes source files from `/usr/local/share/backup-sync/`
3. Removes documentation
4. Prompts before removing user configuration

### Development mode

Run directly from project directory without installation:

```bash
./bin/bsync --help
```

The script detects development mode automatically and uses local paths.

## Future extension

### Adding a new feature

1. **Add a flag in `args_parsing.sh`**
2. **Create a script in `src/processing/`**
3. **Source in `src/processing.sh`**
4. **Add dispatch in `main_process()`**
5. **Document in `print_help.sh`**

### Configuration format modification

If format changes:
1. Modify `parse_conf()` in `conf_parsing.sh`
2. Adapt access functions (`get_*`)
3. Update `add_sync_process.sh` for writing
4. Test with edge cases (duplications, multiple values)

### Progress bar improvement

If rsync changes format:
1. Capture output example with `script`
2. Test regex with `[[ string =~ regex ]]`
3. Adjust regex in `label_process.sh`
4. Verify extraction with `${BASH_REMATCH[n]}`

## Tests

### Recommended manual tests
- Sync with simple label
- Sync with duplicated label
- Full backup (bsync without args)
- Snapshot rotation (multiple full backups)
- Individual sync to latest/ directory
- Dry-run mode
- Verbose mode
- Interactive config addition
- File editing
- Paths with spaces
- Multiple exclusions
- Non-existent destination (auto-creation)

### Existing test scripts
See `test/` folder:
- `args_parsing_test.sh`
- `conf_parsing_test.sh`
- `sync_adding_test.sh`
- `roll_backup_test.sh` (snapshot system)

## System dependencies

**Required:**
- bash >= 4.0
- rsync
- script (util-linux)
- coreutils (tr, tail, grep, etc.)

**Optional:**
- vim/nano/other (EDITOR variable)

---

**Last updated:** January 26, 2026  
**Maintainer:** Gno.