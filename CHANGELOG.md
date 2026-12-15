# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/) and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Fixed
- **Failed backups could destroy every good snapshot.** Rotation ran before rsync, so each failed full backup removed the oldest good snapshot and left an empty or partial one counted as valid: three failures in a row left only empty snapshots. Full backups are now written into `<date>.incomplete/`, renamed only when every label succeeded, and rotation happens only after that. Incomplete snapshots are never counted nor used for hard links, and the next successful backup removes them

## [1.0.0] - 2026-12-15

First stable release.

### Added
- Incremental snapshots: full backups hard-link unchanged files to the previous snapshot (`--link-dest`), with automatic fallback to full copies when the destination does not support hard links (`SNAPSHOT_HARDLINKS`)
- Safety check: syncing is refused when the destination does not exist (unmounted NAS)
- rsync errors are displayed, a summary lists the failed labels, and `bsync` exits with code 1 on failure
- `DEFAULT_DEST` is used when a section has no `dest`
- `BSYNC_CONF_DIR` environment variable to use another configuration folder
- `NO_COLOR` support; colors are disabled when the output is not a terminal
- Full `--help` (with `-C`, files and exit status)
- `FileSync.conf.example` template
- Automated test suite (`test/run_tests.sh`) and CI on GitHub and GitLab (ShellCheck + tests)

### Changed
- rsync runs directly: the `script` dependency is gone (it was missing on some systems, so nothing was copied)
- Sources are sent with `rsync --relative`: each folder keeps its absolute path under the destination, two sources can no longer be merged
- Configuration values are read literally: only a leading `~` is expanded
- `install.sh` installs the real `bsync.conf` and the configuration of the user who ran `sudo`
- README rewritten to match the actual behavior

### Fixed
- `install.sh` stopped halfway (`doc/` folder renamed to `docs/`)
- Installed `bsync.conf` had no rsync options, so folders were not copied
- `exclude = *.tmp` was expanded against the current folder, and `$(...)` in the configuration was executed
- Snapshot rotation kept one snapshot less than `NB_SNAPSHOTS`
- Dry-run of a full backup corrupted the destination path when old snapshots had to be removed
- Existing snapshots were never listed
- `bsync -a` always failed (temporary file), and duplicate labels were not detected
- Conflicts with `-l` were never detected (e.g. `bsync -l x -L`)
- Executable bits on `bin/bsync`, `install.sh` and `uninstall.sh`

### Removed
- Conflicting AGPL license file: the project is licensed under GPL-3.0-or-later only
- Unused `tarball_manager.sh`, unused help functions, `RSYNC_OUT` setting
- Print-only test scripts (replaced by the automated suite)
