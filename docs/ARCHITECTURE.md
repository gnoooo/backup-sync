# Backup-Sync: technical architecture

## Overview

`bsync` is a bash tool (bash >= 4, rsync >= 3.1) that copies folders described
by labels to a destination with rsync, keeping rotating snapshots of full
backups. Design rules:

- **Fail loudly**: every error is reported, `bsync` exits with 1 if anything failed
- **Never lose a good backup**: snapshots are written aside and only become
  real snapshots (and trigger rotation) once complete
- **No eval, no `echo -e` on user data**: paths and labels are never interpreted
- **No subprocess in loops**: parsing and display are pure bash

## Project structure

```
backup-sync/
├── bin/bsync                        # Entry point: paths, config, cleanup, lock, dispatch
├── src/
│   ├── print_format.sh              # Colors, error / warning / verbose helpers
│   ├── print_help.sh                # bsync -h
│   ├── args_parsing.sh              # parse_args, check_args
│   ├── conf_parsing.sh              # FileSync.conf parser and getters
│   └── processing/
│       ├── label_process.sh         # rsync command, progress, execute_sync, -l, full backup
│       ├── snapshots_manager.sh     # snapshot listing, finalization, rotation
│       ├── conf_commands.sh         # -L, -C, -e, -a
│       └── restore.sh               # -S (destinations state), -r (restore)
├── test/run_tests.sh                # Automated tests
├── .github/workflows/ci.yml          # CI: ShellCheck + tests
├── install.sh, uninstall.sh
├── bsync.conf                       # Global settings (sourced as bash)
├── FileSync.conf.example            # Sync definitions template
└── FileSync.conf                    # Your sync definitions in dev mode (git-ignored)
```

## Entry point (`bin/bsync`)

1. **Paths.** If `bin/../install.sh` exists, development mode: sources in
   `src/`, configuration in the project folder. Otherwise installed mode:
   sources in `<prefix>/share/backup-sync/src`, prefix being the parent of the
   folder holding the (symlink-resolved) binary, configuration in
   `~/.config/bsync`. `BSYNC_CONF_DIR` and `SYNC_FILE` override them.
2. **Modules** are sourced once, here only (no module sources another).
3. **bsync.conf** is sourced, then `NB_SNAPSHOTS` / `SNAPSHOT_HARDLINKS` are
   checked to be numbers.
4. **Cleanup**: a temp folder `BSYNC_TMP` (rsync error log, `-a` draft) is
   removed by an `EXIT` trap, which also shows the cursor again. `INT`/`TERM`
   traps exit with 130/143 so the `EXIT` trap always runs.
5. **Arguments**: `parse_args && check_args`, help, then dispatch.
6. **Lock**: syncs (`-l` and full backup) take a `flock` on
   `$XDG_RUNTIME_DIR/bsync-<uid>.lock` (fd 9, inherited by rsync: the lock is
   held as long as a transfer runs).
7. Exits with 0 or 1.

## Arguments (`src/args_parsing.sh`)

- `pre_parse` translates long options (`--label x`, `--label=x`, ...) to short
  ones, rejects unknown long options, and reorders a grouped `-lnv coding` into
  `-l coding -nv` (only when every letter after `l` is a flag).
- `parse_args` runs `getopts ":l:LCaevnh"`, refuses a second or empty
  `--label` and any leftover argument.
- `check_args` allows one action at most (`-L -a` is the only allowed pair),
  refuses a label starting with `-`, and sets `ALL_LABELS=1` when no action is
  given (full backup).

## Configuration (`src/conf_parsing.sh`)

`parse_conf <file>` reads the INI file line by line (pure bash, `trim_var`
trims in place). Each `[label]` section gets an indexed label `<label>:<n>`
(n = occurrence of that label), so a label can be repeated:

```
LABELS=(coding:0 photos:0 coding:1)        # file order
CONFIG[coding:0.label]   = coding
CONFIG[coding:0.dirs]    = newline-separated paths
CONFIG[coding:0.excludes]= newline-separated patterns
CONFIG[coding:0.dest]    = destination (may be empty)
```

- Values are literal; only a leading `~` is expanded.
- Invalid lines, keys outside a section, empty values and unknown keys are
  reported as warnings with `file:line`.
- Getters: `get_dirs`, `get_excludes` (arrays via nameref), `get_dest`
  (falls back to `DEFAULT_DEST`), `get_labels_by_name`, `get_unique_labels`.

## Synchronization (`src/processing/label_process.sh`)

### `execute_sync <indexed_label> [full]`

1. Reads dest / dirs / excludes; fails if there is no destination, no `dir`,
   or if the base destination **does not exist** (it is never created: an
   unmounted NAS must not fill the local disk).
2. Chooses the target:
   - snapshots disabled (`NB_SNAPSHOTS` <= 1): the destination itself
   - `-l`: `dest/latest/`
   - full backup: `dest/snapshots/<date>.incomplete/`, with
     `--link-dest` = newest complete snapshot (if hard links work there)
3. `build_rsync_command` builds an array:
   `rsync $RSYNC_OPT --relative --info=progress2 --outbuf=L [-n] [--verbose]
   [--link-dest=...] --exclude=<last component>... <sources without trailing /> <target>/`.
   `--relative` keeps each source's absolute path under the target, so two
   sources never overwrite each other.
4. Dry-run prints the command (`print_command`, `%q`-quoted); otherwise the
   target is created inside the existing base.
5. `run_rsync` runs it: stdout goes through `tr '\r' '\n'` to a reader that
   draws the progress bar (only if stderr is a terminal) and prints other
   lines in verbose / dry-run; stderr goes to `$BSYNC_TMP/rsync.err`, shown on
   failure. Exit code 24 (vanished files) is a warning.
6. For a full backup, the result is recorded per base destination
   (`record_snapshot_result`).

### `label_process` (`-l`) and `all_labels_process` (full backup)

Both parse the configuration and call `execute_sync` for each indexed label,
then print a summary and return 1 if anything failed. The full backup sets
`SNAPSHOT_DATETIME` once, so every label of the run lands in the same
snapshot, then calls `finalize_snapshot` for each destination.

## Snapshots (`src/processing/snapshots_manager.sh`)

```
dest/
├── latest/                         bsync -l
└── snapshots/
    ├── 2026-01-22_14-30-45/        complete
    ├── 2026-01-21_09-15-32/        complete (unchanged files hard-linked)
    └── 2026-01-23_10-00-00.incomplete/   running, failed or interrupted
```

- `list_snapshots <dir> <array> [incomplete]`: names newest first, from a
  bash glob matching exactly `YYYY-MM-DD_HH-MM-SS` (or with `.incomplete`).
  Incomplete snapshots are therefore never counted nor used as `--link-dest`.
- `finalize_snapshot <dest>` after all labels:
  - every label ok → rename `<date>.incomplete` to `<date>`, remove other
    `.incomplete` folders, then keep the `NB_SNAPSHOTS` newest
  - otherwise → keep only this `.incomplete`, remove nothing else, return 1
- An interrupted run (Ctrl-C, kill, shutdown) simply leaves a `.incomplete`
  folder, removed by the next successful backup.
- `supports_hardlinks` probes a directory once (some SMB/CIFS shares refuse
  hard links); without them, snapshots are full copies and a warning is shown.
- `print_snapshots` lists the snapshots of a destination once per run; with
  `-v` a single `du` call shows the space each one really adds.

## Restore and status (`src/processing/restore.sh`)

- `snapshots_status` (`-S`): groups the labels by destination, then shows for
  each one whether it exists, the newest complete snapshot and the snapshot list.
- `restore_process` (`-r`): for each indexed label of the restored label,
  `restore_one` picks the source folder (`restore_root`: `--from` snapshot,
  `latest`, or by default the newest complete snapshot, else `latest/`; the
  destination itself when snapshots are disabled), then builds sources as
  `<root>/./<absolute path>` so that `rsync --relative` recreates the original
  paths under the target (`/` by default, or `--to`).
- A dry rsync (`-n -i`) counts the files to create and replace; the summary is
  shown, then confirmation is asked (refused without a terminal unless
  `--yes`).
- The real rsync never deletes (`--delete` is never passed, whatever
  `RSYNC_OPT` says: it is not used here), renames replaced files with
  `--backup --suffix=.bsync-<date>`, compares contents (`--checksum`) and uses
  `--no-implied-dirs` so that existing parent folders (`/home`, ...) are not
  touched. The restore takes the lock, like syncs.

## Configuration commands (`src/processing/conf_commands.sh`)

- `list_labels` (`-L`), `parse_conf_process` (`-C`, uses `print_config`)
- `edit_syncs` (`-e`): opens `$EDITOR`, then parses the file to show warnings
- `add_sync` (`-a`): asks label / dirs / excludes / dest, writes a draft in
  `$BSYNC_TMP`, opens it in `$EDITOR`, parses it again (an emptied draft
  cancels, a section without `dir` is refused), then appends it to
  FileSync.conf (adding a newline first if the file does not end with one)

## Output (`src/print_format.sh`)

Colors are real escape characters (`$'\e[..m'`), empty when `NO_COLOR` is set
or stdout is not a terminal. Use `printf '%s'` for user data. Helpers:
`error` and `warning` (stderr), `verbose` (only with `-v`).

## Installation

`install.sh` installs into `PREFIX` (`/usr/local` by default, with sudo; or
`PREFIX=~/.local` without): the binary to `$PREFIX/bin`, replaces
`$PREFIX/share/backup-sync/src`, copies the docs, and creates
`~/.config/bsync/{bsync.conf,FileSync.conf}` for the user who ran sudo, if
they do not exist. `uninstall.sh` removes all that, asking before removing the
configuration.

## Tests

```bash
test/run_tests.sh
```

Plain bash, exit code 0 if every check passed. Each group runs in a temp
sandbox with its own configuration (`BSYNC_CONF_DIR`), with real rsync runs:
arguments, parsing, syncs, errors, snapshots (rotation, failures, link-dest,
dry-run), `-a`, restore, `-S`, install / uninstall into a temporary `PREFIX`,
output. CI (GitHub Actions) runs
`shellcheck -S error` and the suite. When fixing a bug, add a check
reproducing it first.

## Adding a feature

1. Option: `pre_parse` (long form), `getopts` string, `check_args` if it is an action
2. Code in a module under `src/processing/`, listed in the `for module` loop of `bin/bsync`
3. Dispatch in `bin/bsync`, help in `print_help.sh`
4. Tests in `test/run_tests.sh`, documentation in README.md

---

**Last updated:** December 15, 2026
**Maintainer:** Gno.
