# Backup-Sync (bsync)
!["wide_banner"](./images/backup-sync_wide_logo.png)

A small bash tool that backs up folders to a NAS (or any mounted disk) with `rsync`. You describe what to back up in a simple INI file, grouped by **labels**, then run `bsync`.

## Features

- Several source folders per label, with exclusion patterns
- Incremental transfers with `rsync`
- **Snapshots** for full backups: keeps the N most recent ones, unchanged files are **hard-linked** between snapshots so each one only costs the size of what changed
- Quick per-label sync into a `latest/` folder
- **Restore** a label, a single file or folder, from any snapshot, in place or into another folder, without ever deleting anything
- Overview of the destinations and their snapshots (`-S`)
- **Safe by default**: refuses to sync if the destination does not exist (unmounted NAS), reports rsync errors, exits with a non-zero code on failure
- Dry-run and verbose modes
- Duplicate labels (several configurations under the same name)
- Interactive configuration (`-a`) and quick edit (`-e`)
- Works from the project folder (development) or installed system-wide

## Requirements

- bash >= 4.0
- rsync >= 3.1
- coreutils, findutils (`find`, `du`, `stat`, ...)

```bash
sudo dnf install rsync        # Fedora
sudo apt install rsync        # Debian/Ubuntu
sudo pacman -S rsync          # Arch Linux
```

## Installation

```bash
git clone https://gitlab.com/gnoooo/backup-sync.git
cd backup-sync
sudo ./install.sh
```

This installs:
- the command to `/usr/local/bin/bsync`
- the sources to `/usr/local/share/backup-sync/src/`
- the documentation to `/usr/local/share/doc/backup-sync/`
- the configuration templates to `~/.config/bsync/` (in the home of the user who ran `sudo`, never overwritten)

Uninstall with `sudo ./uninstall.sh` (it asks before removing your configuration).

Without sudo, install for your user only, then make sure `~/.local/bin` is in your `PATH`:

```bash
PREFIX=~/.local ./install.sh
PREFIX=~/.local ./uninstall.sh
```

### Development mode

`./bin/bsync` can be run directly from the project folder: it then uses `bsync.conf` and `FileSync.conf` from the project folder. Create the latter from the template:

```bash
cp FileSync.conf.example FileSync.conf
```

## Quick start

1. Set the global options in `~/.config/bsync/bsync.conf` (at least `DEFAULT_DEST`).
2. Describe your backups with `bsync -e` (or `bsync -a` to be guided).
3. Check what would happen: `bsync -C` then `bsync -n`.
4. Back up: `bsync`.

## Configuration

### FileSync.conf (what to back up)

```ini
[label]
dir = ~/path/to/source/       # repeatable
exclude = pattern             # repeatable
dest = /path/to/destination/  # optional, DEFAULT_DEST is used if absent
```

| Key | Description |
|-----|-------------|
| `[label]` | Name of the configuration. The same label can appear several times |
| `dir` | Folder (or file) to back up. A leading `~` is expanded |
| `exclude` | rsync exclusion pattern (`node_modules/`, `.git/`, `*.tmp`). Only the last path component is kept, so an absolute path is turned into a name pattern |
| `dest` | Destination folder. It **must already exist** |

Values are read literally: no variable or command is expanded (only a leading `~`).

Example:

```ini
[coding]
dir = ~/Documents/coding/
dir = ~/Projects/work/
exclude = node_modules/
exclude = .git/
dest = /mnt/nas/backups/

[photos]
dir = ~/Pictures/
exclude = .cache/
# no dest: DEFAULT_DEST is used

# Second "coding" configuration: here build/ is not excluded
[coding]
dir = ~/workspace/experimental/
dest = /mnt/nas/backups/
```

`bsync -l coding` runs both `coding` configurations. Splitting a label like this lets you apply different exclusions to different folders.

### bsync.conf (global settings)

```bash
DEFAULT_DEST="/mnt/nas/backups/"  # used when a section has no dest
NB_SNAPSHOTS=5                    # snapshots kept for full backups (0 or 1 = no snapshots)
SNAPSHOT_HARDLINKS=1              # hard-link unchanged files between snapshots
EDITOR="${EDITOR:-vim}"           # editor used by -e and -a
RSYNC_OPT="-ah"                   # rsync options (-a is required for folders)
```

`RSYNC_OPT` can take any rsync option, for example `--delete` to remove from the backup the files deleted from the source (be careful: test it with `-n` first).

## Usage

```bash
bsync                 # full backup: every label, into a new snapshot
bsync -l coding       # only one label, into latest/
bsync -n              # dry-run: show what would be done
bsync -l coding -nv   # options can be grouped
bsync -S              # destinations, snapshots, last full backup
bsync -r coding       # restore a label (asks first)
bsync -L              # list labels
bsync -C              # show the parsed configuration
bsync -a              # add a configuration interactively
bsync -e              # edit FileSync.conf
bsync -h              # help
```

| Option | Short | Description |
|--------|-------|-------------|
| `--label <label>` | `-l` | Sync only this label |
| `--restore <label>` | `-r` | Restore a label (see [Restoring](#restoring)) |
| `--snapshots` | `-S` | Show each destination: available or not, last complete full backup, snapshots |
| `--list-labels` | `-L` | List the labels |
| `--parse-conf` | `-C` | Show the parsed configuration (effective destinations included) |
| `--add-sync` | `-a` | Add a configuration interactively |
| `--edit-syncs` | `-e` | Open FileSync.conf in `$EDITOR` |
| `--dry-run` | `-n` | Simulate (rsync `-n`), nothing is copied or deleted |
| `--verbose` | `-v` | Detailed output (rsync file list included) |
| `--help` | `-h` | Help |
| `--version` | `-V` | Version |

**Exit status:** `0` if everything succeeded, `1` otherwise. The last line says which labels failed.

Invalid input is refused with a message instead of being ignored: unknown options, extra arguments (`bsync coding`), two `--label`, an empty label, a non-numeric `NB_SNAPSHOTS`. `--label=coding` is accepted too.

Only one sync runs at a time: a second `bsync` (for example a manual run while the timer is running) stops with `Another bsync is already running`.

Snapshots are listed before each sync. Add `-v` to see the disk usage of each one: shared (hard-linked) files are counted once, so each line shows what that snapshot really adds.

Environment variables: `NO_COLOR` disables colors (they are also disabled when the output is not a terminal), `BSYNC_CONF_DIR` uses another configuration folder, `SYNC_FILE` another FileSync.conf.

## Backup layout

Each source keeps its absolute path under the destination: `~/Pictures/Wallpapers` is saved as `<dest>/.../home/<user>/Pictures/Wallpapers`. Two sources can never overwrite each other.

With `NB_SNAPSHOTS` > 1:

```
/mnt/nas/backups/
├── latest/                       # bsync -l <label>: always the same folder, updated
│   └── home/<user>/...
└── snapshots/                    # bsync: one folder per full backup
    ├── 2026-01-22_14-30-45/
    │   └── home/<user>/...
    ├── 2026-01-21_09-15-32/      # unchanged files are hard links to the same data
    └── 2026-01-20_18-42-10/
```

- A full backup is written into `snapshots/<date>.incomplete/`. Only when **every** label of that destination succeeded is it renamed to `snapshots/<date>/`, and only then are the oldest snapshots removed to keep `NB_SNAPSHOTS` of them.
- A failed or interrupted backup (error, Ctrl-C, shutdown, NAS disconnected) stays `.incomplete`: it is not counted, never used as a base for hard links, and **no old snapshot is removed**. Your good snapshots survive any number of failed backups. The next successful backup removes the leftover `.incomplete` folder.
- Each snapshot is complete and can be browsed or restored on its own; thanks to hard links, the space used is about one copy plus the changes.
- If the destination does not support hard links (some SMB/CIFS shares), bsync warns and snapshots become full copies. NFS, ext4, btrfs, ZFS... support them.
- `latest/` is never removed by the rotation.

With `NB_SNAPSHOTS` = 0 or 1, everything is synced directly into the destination folder.

## Restoring

```bash
bsync -S                                    # which snapshots exist?
bsync -r coding -n                          # what would be restored (nothing is written)
bsync -r coding                             # restore from the newest snapshot, in place
bsync -r coding --from 2026-01-21_09-15-32  # from an older snapshot
bsync -r coding --from latest               # from latest/ (bsync -l)
bsync -r coding --to ~/restored             # into another folder (paths are recreated under it)
bsync -r coding --path ~/Documents/coding/project/notes.md   # a single file or folder
```

| Option | Short | Description |
|--------|-------|-------------|
| `--from <snapshot\|latest>` | `-f` | Source. Default: the newest complete snapshot, or `latest/` if there is none |
| `--to <dir>` | `-t` | Restore into this existing folder instead of the original locations |
| `--path <path>` | `-p` | Restore only this file or folder (absolute or `~` path, as it was backed up) |
| `--yes` | `-y` | Do not ask for confirmation (required when not run in a terminal) |

A restore **never loses data**:
- it shows how many files will be created and replaced, then asks for confirmation (`-v` or `-n` list them);
- a file that would be replaced is first renamed `<name>.bsync-<date>`, so the current version is kept next to the restored one;
- nothing is ever deleted: files created since the backup stay where they are;
- files are compared by content, and incomplete snapshots cannot be used.

You can also simply browse the destination and copy files by hand: snapshots are ordinary folders.

## Safety

- **The destination must exist.** bsync never creates it: if the NAS is not mounted, the folder is missing and the sync is refused, instead of silently filling your local disk. Point `dest` to a folder *inside* the mount (`/mnt/nas/backups/`), not to the mount point itself (`/mnt/nas` exists even when nothing is mounted). Create a new destination once by hand: `mkdir -p /mnt/nas/backups`.
- **Test with `-n` first**, especially after changing exclusions or adding `--delete`. The dry-run shows the exact rsync command, one argument per line.
- Ctrl-C is safe: the current full backup is left `.incomplete` (see above), temporary files are removed and the terminal is restored.
- rsync errors (missing source, permission denied, full disk...) are displayed and make bsync exit with code 1. Files that disappear during the transfer (rsync code 24) only produce a warning.

## Automation

bsync returns a meaningful exit code and disables colors when not run in a terminal, so it fits a scheduler. Example with a systemd user timer:

```ini
# ~/.config/systemd/user/bsync.service
[Unit]
Description=bsync full backup

[Service]
Type=oneshot
ExecStart=/usr/local/bin/bsync
```

```ini
# ~/.config/systemd/user/bsync.timer
[Unit]
Description=Daily bsync backup

[Timer]
OnCalendar=daily
Persistent=true

[Install]
WantedBy=timers.target
```

```bash
systemctl --user daemon-reload
systemctl --user enable --now bsync.timer
journalctl --user -u bsync.service    # logs
```

## Mounting the NAS

```bash
# Manual mount
sudo mount -t cifs //192.168.1.100/backup /mnt/nas -o username=user

# Permanent mount (/etc/fstab)
//192.168.1.100/backup /mnt/nas cifs credentials=/etc/.nascreds,uid=1000 0 0
```

## Troubleshooting

**`Destination '...' does not exist (is the NAS mounted?)`**: mount the NAS, or create the destination folder if it is a new one.

**`Label 'x' not found`**: list the labels with `bsync -L`.

**`rsync failed (exit code 23)`**: some files could not be read or written; the rsync messages shown below tell which ones (often a missing source folder or a permission problem).

**The progress bar stays near 0% or jumps to 100%**: with small amounts of data, rsync finishes before reporting progress. Check the final message and the exit code.

## Development

```bash
test/run_tests.sh     # automated tests, exit code 0 if everything passed
```

The tests run real syncs in temporary folders and never touch your configuration. The CI (GitHub Actions and GitLab CI) runs ShellCheck and the tests. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the internals.

## Roadmap

- Remote destinations over SSH (`user@host:/path`)
- Log file

## License

Licensed under the GNU General Public License v3.0 or later (GPL-3.0-or-later). See the [LICENSE](LICENSE) file.

## Contributing

1. Fork the project
2. Create a branch for your change
3. Add tests and run `test/run_tests.sh`
4. Open a pull/merge request

## Author

Gno, 2026.
