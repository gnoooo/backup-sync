# Backup-Sync (bsync)
!["wide_banner"](./images/backup-sync_wide_logo.png)

An automated backup tool using `rsync` to synchronize folders and files to a NAS (Network Attached Storage). Allowing an easy multiple backup sources managing with custom exclusion rules.

## Features

- Synchronization of multiple folders simultaneously
- Exclusion management per folder or file
- Uses rsync for efficient and incremental transfers
- **Backup rotation system with incremental backups** (keeps N versions with hard-linking)
- Simple configuration via .conf file (INI format)
- Support for duplicate labels (multiple configurations with the same name)
- Support for relative paths with `~`
- Dry-run mode to test without executing
- Verbose mode for detailed tracking
- **Automatic path detection** (works in development and installed modes)
- **Easy installation/uninstallation** scripts included

## Installation

### System-wide installation

```bash
sudo ./install.sh
```

This installs:
- Binary to `/usr/local/bin/bsync`
- Sources to `/usr/local/share/backup-sync/src/`
- Documentation to `/usr/local/share/doc/backup-sync/`
- Config templates to `~/.config/bsync/`

### Development mode

Run directly without installation:

```bash
./bin/bsync --help
```

The script automatically detects if it's running from the project directory.

### Uninstallation

```bash
sudo ./uninstall.sh
```

## Project structure

```
bsync/
├── FileSync.conf      # Sync configuration file
├── bsync.conf         # Global configuration (rsync options, snapshots, editor, etc.)
├── bin/
│   └── bsync          # Main executable script
├── src/
│   ├── args_parsing.sh      # CLI argument parsing
│   ├── conf_parsing.sh      # .conf file parsing
│   ├── processing.sh        # Main process orchestrator
│   ├── print_help.sh        # Help messages
│   ├── print_format.sh      # Terminal formatting and colors
│   └── processing/
│       ├── label_process.sh         # Single label synchronization
│       ├── all_labels_process.sh    # Full backup (all labels)
│       ├── list_labels_process.sh   # Labels listing
│       ├── add_sync_process.sh      # Interactive sync addition
│       ├── edit_syncs_process.sh    # Configuration file editing
│       ├── parse_conf_process.sh    # Parsed configuration display
│       └── snapshots_manager.sh     # Snapshot rotation system
├── test/
│   ├── FileSyncTest.conf            # Test configuration
│   ├── args_parsing_test.sh         # Argument tests
│   ├── conf_parsing_test.sh         # Parsing tests
│   └── roll_backup_test.sh          # Snapshot system tests
└── doc/
    ├── README.md        # Documentation
    ├── ARCHITECTURE.md  # Technical documentation (for maintainers)
    └── LICENSE          # License terms (GPLv3)
```

## Configuration

### FileSync.conf

The `FileSync.conf` file represents the synchronization configuration, defining the sources to backup and their exclusion rules in INI format.

#### File structure

```ini
# Sections can be repeated to have multiple configs with the same label
[label]
dir = ~/path/to/source/       # Can be repeated for multiple folders
exclude = pattern             # Can be repeated for multiple exclusions
dest = /path/to/destination/  # Optional, uses DEFAULT_DEST if absent
```

#### Parameters

| Key | Type | Description |
|-----|------|-------------|
| `[label]` | Section | Name identifying this configuration (can be duplicated) |
| `dir` | String (repeatable) | Folder to backup (supports `~`) |
| `exclude` | String (repeatable) | Exclusion pattern (relative to sources) |
| `dest` | String | Backup destination (optional) |

#### Configuration example

```ini
# First "coding" configuration
[coding]
dir = ~/Documents/coding/
dir = ~/Projects/work/
exclude = node_modules/
exclude = .git/
exclude = DONTMOVE.txt
dest = /mnt/naspi/backup/coding/

# Personal photos
[photos]
dir = ~/Pictures/
dir = ~/Photos/camera/
exclude = temp/
exclude = .cache/
# dest not specified = uses DEFAULT_DEST

# Second "coding" configuration (automatically indexed)
[coding]
dir = ~/workspace/experimental/
exclude = build/
dest = /mnt/naspi/backup/workspace/
```

So here, if we run the command `bsync -l coding`, it will perform two transfers (because there are two `coding` items):
1. First `coding` label
    - Two directories to send to the NAS
        - `~/Documents/coding/`
        - `~/Projects/work/`
    - Three exclusions:
        - `node_modules/`
        - `.git/`
        - `DONTMOVE.txt`
        - These files will not be sent (via rsync's `--exclude` parameter)
    - Destination: directory on the NAS
2. Second `coding` label
    - One directory to send to the NAS
        - `~/workspace/experimental/`
    - One exclusion:
        - `build/`
    - Destination: directory on the NAS

The usefulness of having two identical labels is secondary, as we could consolidate both labels into one. However, if for example we had merged the two labels, in the case of the first `coding` label, if we wanted to send the build folder, merging them would have prevented that. So separating them allows for more restrictive control.

### bsync.conf
This file is used for the tool's global configuration.

```bash
# Default destination if 'dest' is not specified
DEFAULT_DEST="/mnt/nas/backups/"

# Editor to modify configs
EDITOR="vim"

# Default rsync options
RSYNC_OPT="-avh --info=progress2"

# Rsync output redirection (optional)
RSYNC_OUT=""  # empty = console, &2>/dev/null = silent, etc.
```

## Installation

### Quick install (recommended)

```bash
# Clone the repository
git clone https://gitlab.com/gnoooo/backup-sync.git
cd backup-sync

# Install system-wide
sudo ./install.sh
```

This will install bsync to `/usr/local/bin/` and create configuration files in `~/.config/bsync/`.

### Manual configuration

After installation, edit your configuration files:

```bash
# Edit global configuration
vim ~/.config/bsync/bsync.conf

# Edit backup definitions
bsync -e
# or
vim ~/.config/bsync/FileSync.conf
```

### Development mode

Run directly from the project directory without installation:

```bash
# Make the main script executable
chmod +x bin/bsync

# Run from project directory
./bin/bsync --help
```

### Uninstallation

```bash
sudo ./uninstall.sh
```

### System dependencies

**Required:**
- bash >= 4.0
- rsync
- coreutils (tr, tail, grep, etc.)

**Optional:**
- vim/nano/other text editor (set via EDITOR variable)

## Usage

### Main commands

```bash
# Full backup (all labels with timestamped snapshot)
bsync
# or in development mode:
./bin/bsync

# List all available labels
bsync -L
bsync --list-labels

# Backup a specific label (to latest/ directory)
bsync -l coding
bsync --label photos

# Dry-run mode (simulation without execution)
bsync -l coding --dry-run
bsync -l coding -n
bsync -n     # Full backup dry-run

# Verbose mode for more details
./bin/bsync -l coding --verbose
./bin/bsync -l coding -v
./bin/bsync -v     # Full backup verbose

# Combination dry-run + verbose
./bin/bsync -l coding -nv
./bin/bsync -nv    # Full backup dry-run + verbose

# Add a new sync configuration
./bin/bsync --add-sync
./bin/bsync -a

# Edit existing configurations
./bin/bsync --edit-syncs
./bin/bsync -e

# Display help
./bin/bsync --help
./bin/bsync -h
```

### Available options

| Option | Short | Description |
|--------|-------|-------------|
| `--label <label>` | `-l` | Synchronize a specific label |
| `--list-labels` | `-L` | List all available labels |
| `--parse-conf` | `-C` | Show the sync config file |
| `--add-sync` | `-a` | Add a new configuration |
| `--edit-syncs` | `-e` | Edit configurations |
| `--dry-run` | `-n` | Simulate without executing (adds `-n` to rsync) |
| `--verbose` | `-v` | Detailed output |
| `--help` | `-h` | Display help |

## Requirements

- `rsync` installed on the system
- Bash 4.0+ (for associative arrays)
- Network access to NAS (if network backup)

```bash
# Installing rsync
sudo apt install rsync    # Debian/Ubuntu
sudo pacman -S rsync      # Arch Linux
brew install rsync        # macOS
```

## Backup roll system

The backup roll system creates **timestamped snapshots** for full backups while using a dedicated directory for individual syncs.

### How it works

#### Individual label sync (current behavior)
When you sync a specific label (e.g., `bsync -l coding`):
- Files are saved to `dest/latest/`
- Each sync **overwrites** the previous one (standard rsync behavior)
- No rotation, always uses the same `latest/` directory

#### Full backup
When you run a full backup (all labels at once):
- A new timestamped directory is created: `snapshots/2026-01-22_14-30-45/`
- ALL labels from that session are saved in this timestamped snapshot
- Old snapshots are automatically removed, keeping only the N most recent (N = NB_ROLLS)

**Directory structure example:**
```
/mnt/nas/backups/
├── latest/               # Individual syncs (bsync -l label)
│   ├── coding/
│   └── pictures/
└── snapshots/
    ├── 2026-01-22_14-30-45/  # Full backup snapshot
    │   └── ... # all labels data
    │
    ├── 2026-01-21_09-15-32/  # Previous full backupsnapshot
    │   └── ... # all labels data
    │
    └── 2026-01-20_18-42-10/  # Oldest full backup
        └── ... # all labels data
```

### Configuration

#### Global configuration (bsync.conf)

```bash
NB_SNAPSHOTS=5    # Keep 5 timestamped snapshots for full backups
```

**Note:** The snapshot rotation is configured globally only. All labels share the same `NB_SNAPSHOTS` setting to avoid technical disparities between backup directories.

### Behavior summary

| Command | Destination | Behavior |
|---------|-------------|----------|
| `bsync -l coding` | `dest/latest/` | Overwrites previous individual sync |
| `bsync all` (future) | `dest/YYYY-MM-DD_HH-MM-SS/` | Creates new timestamped snapshot |
| `NB_SNAPSHOTS=0` or `=1` | `dest/YYYY-MM-DD_HH-MM-SS/` | Only one subdirectory |

### Snapshot cleanup

When creating a new full backup, the system automatically removes old snapshots to keep only the N most recent:
- If you have `NB_SNAPSHOTS=5` and create a 6th snapshot
- The oldest snapshot is automatically deleted
- The `latest/` directory is never deleted (used for individual syncs), get overwrited if you have newer data on your device

### Viewing backup status

When running a backup with rotation enabled:

```
Backup Snapshot System:
  Base destination: /mnt/nas/backups/
  Keeping: 5 snapshots
  Mode: Individual sync (latest/)

Existing snapshots:
  >>> 2026-01-22_14-30-45  (10.2G)
  >>> 2026-01-21_09-15-32  (10.1G)
  >>> 2026-01-20_18-42-10  (9.8G)

Individual sync directory:
  >>> latest/  (5.3G)
```

### Disabling the roll system

Set `NB_SNAPSHOTS=0` or `NB_SNAPSHOTS=1` in [bsync.conf](bsync.conf) to disable rotation for direct synchronization (traditional rsync behavior without subdirectories).


## How it works with rsync

### `rsync` options used

bsync uses the following options by default (configurable in `bsync.conf`):
- `-a`: archive mode (preserves permissions, timestamps, owner, etc.)
- `-v`: verbose mode (displays transferred files)
- `-h`: human-readable format for file sizes
- `--info=progress2`: global progress bar
- `-n`: dry-run (automatically added with `--dry-run`, not configurable in `bsync.conf`)

It's also possible to specify the type of output management generated by `rsync` in `bsync.conf`:
- blank (`""`): displays output in bsync console
- `&2>/dev/null`: suppresses display (silent mode)
- `>rsync_out.log`: redirects to a file
- `| tee rsync_out.log`: displays in output and adds to a file
- And many others, remember that `RSYNC_OUT` is a string added at the end of the command during execution, so the only limit is Bash.

### Exclusion management

**Important:** Exclusion patterns are **relative to sources**, not absolute paths. However, a correction is applied during exclusion handling, keeping only the end of the given path, in case you mistakenly put an absolute path.

**Correct:**
```ini
exclude = node_modules/
exclude = .git/
exclude = *.tmp
```

**Incorrect:**
```ini
exclude = /home/user/project/node_modules/  # Not suitable, but will be corrected during processing
```

## Duplicate label support

bsync supports multiple configurations with the same label. They will be automatically indexed:

```ini
[coding]  # Becomes coding:0 internally
dir = ~/Documents/coding/
dest = /mnt/backup/coding1/

[coding]  # Becomes coding:1 internally
dir = ~/workspace/
dest = /mnt/backup/coding2/
```

When running `./bin/bsync -l coding`, **both configurations will be synchronized**.

## NAS configuration

### Prerequisites

1. **Network accessibility:** The NAS must be mounted or accessible
2. **Write permissions:** The user must have write permissions
3. **SSH authentication:** For remote backups, configure SSH keys

### NAS mount example

```bash
# Manual mount
sudo mount -t cifs //192.168.1.100/backup /mnt/nas -o username=user

# Automatic mount (add to /etc/fstab)
//192.168.1.100/backup /mnt/naspi cifs credentials=/etc/.nascreds,uid=1000 0 0
```

## Warnings

**Important**:

- After initial `FileSync.conf` configuration, **always test with `--dry-run`** before the first backup
- Verify exclusion patterns (they're relative, not absolute)
- Labels can be intentionally duplicated
- The `--delete` option in `RSYNC_OPT` will delete destination files absent from the source
- Ensure you have enough disk space on the destination
- The destination (`dest` or `DEFAULT_DEST`) must already exist: bsync never creates it and refuses to sync if it is missing, so an unmounted NAS cannot silently fill your local disk. Point `dest` to a folder *inside* the mount (e.g. `/mnt/nas/backups/`), not to the mount point itself
- Each source keeps its absolute path under the destination: `~/Pictures/Wallpapers` is saved in `dest/latest/home/<user>/Pictures/Wallpapers`
- `bsync` exits with a non-zero code if any sync failed (handy for cron / systemd timers)

## Troubleshooting

### Problem: "Label not found"

**Cause:** The label doesn't exist in FileSync.conf

**Solution:** List available labels with `./bin/bsync -L`

### Problem: "Progress bar doesn't work"
This functionnality is badly implemented, it's hardcoded and adapted for `rsync` only output. Nevertheless, if it doesn't work, showking this output :
```
$ ./bin/bsync -l coding
[                                        ]   1% / 115.47K / 81.15MB/s / 0:00:00
```

**Cause:** The data that is synced is too light (rsync finishes before reporting more progress).

**Solution:** Nothing to fix: check the final message (`completed` or `error(s)`) and the exit code.


## Incoming
- No-color mod for terminal that don't support colors
- `-p / --pull` option to sync the data from NAS to computer
- Auto-push with anacron or systemctl
    - additionnal scripts, outside of the project
    - maybe create an option to set the auto-pull?
- Bugfixes
    1. `(verbose) Create...` folder created?
    2. snapshots count doesn't work well?

## License

Licensed under the GPL-3.0-or-later License. See the [LICENSE](LICENSE) file for more details.

## Contributing

Contributions are welcome! To contribute:

1. Fork the project
2. Create a branch for your feature
3. Test your changes with the test scripts
4. Submit a pull request

## Author

Gno, 2026.
