#!/bin/bash

# Automated test suite for bsync
# Usage: test/run_tests.sh   (exit code 0 if every test passed, 1 otherwise)
#
# Every test runs in a temporary directory with its own bsync.conf and
# FileSync.conf (through BSYNC_CONF_DIR): your real configuration is never used.

set -u

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BSYNC="$PROJECT_ROOT/bin/bsync"
export NO_COLOR=1

PASSED=0
FAILED=0
T=""

# ---------------------------------------------------------------- helpers

pass() { PASSED=$((PASSED + 1)); printf '  ok    %s\n' "$1"; }
fail() {
    FAILED=$((FAILED + 1))
    printf '  FAIL  %s\n' "$1"
    [[ -n "${2:-}" ]] && printf '        %s\n' "$2"
    return 0
}

assert_eq() { # name expected actual
    if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected [$2], got [$3]"; fi
}
assert_contains() { # name needle haystack
    if [[ "$3" == *"$2"* ]]; then pass "$1"; else fail "$1" "[$2] not found in output: ${3:0:400}"; fi
}
assert_not_contains() { # name needle haystack
    if [[ "$3" != *"$2"* ]]; then pass "$1"; else fail "$1" "[$2] unexpectedly found"; fi
}
assert_file()    { if [[ -e "$2" ]]; then pass "$1"; else fail "$1" "missing: $2"; fi; }
assert_no_file() { if [[ ! -e "$2" ]]; then pass "$1"; else fail "$1" "should not exist: $2"; fi; }

section() { printf '\n== %s\n' "$1"; }

# fresh sandbox: $T/conf (bsync.conf + FileSync.conf), $T/src, $T/dest
new_sandbox() {
    T=$(mktemp -d -t bsync_test.XXXXXX)
    mkdir -p "$T/conf" "$T/src" "$T/dest"
    write_bsync_conf 0
    : > "$T/conf/FileSync.conf"
}
write_bsync_conf() { # nb_snapshots [default_dest]
    cat > "$T/conf/bsync.conf" <<EOC
DEFAULT_DEST="${2:-}"
NB_SNAPSHOTS=$1
SNAPSHOT_HARDLINKS=1
RSYNC_OPT="-ah"
EOC
}
sync_conf() { cat > "$T/conf/FileSync.conf"; }
bsync() { BSYNC_CONF_DIR="$T/conf" SYNC_FILE="$T/conf/FileSync.conf" "$BSYNC" "$@" 2>&1; }
cleanup() { [[ -n "$T" && -d "$T" ]] && rm -rf -- "$T"; T=""; }
trap cleanup EXIT

# run parse_args + check_args in a subshell and print the resulting state
args_state() {
    (
        set +u  # bsync itself does not run with nounset
        export SRC_PATH="$PROJECT_ROOT/src"
        source "$PROJECT_ROOT/src/print_format.sh"
        source "$PROJECT_ROOT/src/args_parsing.sh"
        parse_args "$@" 2>/dev/null || exit 1
        check_args 2>/dev/null || { echo "conflict"; exit 0; }
        echo "l=$LABEL all=$ALL_LABELS L=$LIST_LABELS a=$ADD_SYNC e=$EDIT_SYNCS C=$PARSE_CONF n=$DRY_RUN v=$VERBOSE h=$HELP"
    )
}

# ---------------------------------------------------------------- arguments

section "Argument parsing"
assert_eq "no argument = full backup"   "l= all=1 L=0 a=0 e=0 C=0 n=0 v=0 h=0" "$(args_state)"
assert_eq "-h"                          "l= all=0 L=0 a=0 e=0 C=0 n=0 v=0 h=1" "$(args_state -h)"
assert_eq "--help"                      "l= all=0 L=0 a=0 e=0 C=0 n=0 v=0 h=1" "$(args_state --help)"
assert_eq "-l coding"                   "l=coding all=0 L=0 a=0 e=0 C=0 n=0 v=0 h=0" "$(args_state -l coding)"
assert_eq "--label photos"              "l=photos all=0 L=0 a=0 e=0 C=0 n=0 v=0 h=0" "$(args_state --label photos)"
assert_eq "-l coding -v -n"             "l=coding all=0 L=0 a=0 e=0 C=0 n=1 v=1 h=0" "$(args_state -l coding -v -n)"
assert_eq "-lnv coding (grouped)"       "l=coding all=0 L=0 a=0 e=0 C=0 n=1 v=1 h=0" "$(args_state -lnv coding)"
assert_eq "-v -n -l docs (flags first)" "l=docs all=0 L=0 a=0 e=0 C=0 n=1 v=1 h=0" "$(args_state -v -n -l docs)"
assert_eq "-L"                          "l= all=0 L=1 a=0 e=0 C=0 n=0 v=0 h=0" "$(args_state -L)"
assert_eq "--list-labels"               "l= all=0 L=1 a=0 e=0 C=0 n=0 v=0 h=0" "$(args_state --list-labels)"
assert_eq "-a"                          "l= all=0 L=0 a=1 e=0 C=0 n=0 v=0 h=0" "$(args_state -a)"
assert_eq "--edit-syncs"                "l= all=0 L=0 a=0 e=1 C=0 n=0 v=0 h=0" "$(args_state --edit-syncs)"
assert_eq "--parse-conf"                "l= all=0 L=0 a=0 e=0 C=1 n=0 v=0 h=0" "$(args_state --parse-conf)"
assert_eq "-n alone = full dry-run"     "l= all=1 L=0 a=0 e=0 C=0 n=1 v=0 h=0" "$(args_state -n)"
assert_eq "-L -a (list then add)"       "l= all=0 L=1 a=1 e=0 C=0 n=0 v=0 h=0" "$(args_state -L -a)"
for combo in "-l x -L" "-l x -a" "-l x -e" "-l x -C" "-L -e" "-a -e" "-e -C"; do
    # shellcheck disable=SC2086 # word splitting wanted
    assert_eq "conflict: $combo" "conflict" "$(args_state $combo)"
done
assert_eq "label starting with a dash" "conflict" "$(args_state -l -n)"
args_state -z >/dev/null; assert_eq "unknown option exits 1" "1" "$?"
args_state --frobnicate >/dev/null; assert_eq "unknown long option exits 1" "1" "$?"
assert_contains "unknown long option named" "Unknown option: --frobnicate" "$("$BSYNC" --frobnicate 2>&1)"
args_state coding >/dev/null; assert_eq "unexpected argument exits 1" "1" "$?"
args_state -a coding >/dev/null; assert_eq "-a with an argument exits 1" "1" "$?"
args_state -l a -l b >/dev/null; assert_eq "two --label exit 1" "1" "$?"
args_state --label >/dev/null; assert_eq "--label without value exits 1" "1" "$?"
assert_eq "--label=photos" "l=photos all=0 L=0 a=0 e=0 C=0 n=0 v=0 h=0" "$(args_state --label=photos)"
args_state -l >/dev/null; assert_eq "-l without value exits 1" "1" "$?"

# ---------------------------------------------------------------- config

section "Configuration parsing"
new_sandbox
touch "$T/cwd_file.tmp"
sync_conf <<EOC
# comment
[coding]
dir = ~/Documents/
  dir   =   ~/Projects/work/
exclude = *.tmp
exclude = \$(touch $T/PWNED)
dest = /mnt/a/

[coding]
dir = ~
[photos]
dir = /data/pics
dest = ~/backup
unknown = value
EOC
out=$(cd "$T" && bsync -C)
assert_contains "tilde expanded"                 "- $HOME/Documents/" "$out"
assert_contains "spaces around '=' trimmed"      "- $HOME/Projects/work/" "$out"
assert_contains "lone ~ expanded"                "- $HOME"$'\n' "$out"
assert_contains "glob exclude kept literal"      "- *.tmp" "$out"
assert_not_contains "glob not expanded from cwd" "cwd_file.tmp" "$out"
assert_no_file  "\$(...) not executed"           "$T/PWNED"
assert_contains "duplicated label indexed"       "Indexed Label: coding:1" "$out"
assert_contains "tilde expanded in dest"         "Dest: $HOME/backup" "$out"
assert_contains "unknown key warned"             "Unknown key 'unknown'" "$out"
printf '[odd]\ndir = -n\ndir = /a\\tb\nnot a key line\n' > "$T/conf/odd.conf"
out=$(SYNC_FILE="$T/conf/odd.conf" BSYNC_CONF_DIR="$T/conf" "$BSYNC" -C 2>&1)
assert_contains "value '-n' kept"                "- -n" "$out"
assert_contains "backslashes kept literally"     '- /a\tb' "$out"
assert_contains "invalid line reported"          "odd.conf:4: invalid line ignored" "$out"
out=$(bsync -L)
assert_contains "-L counts duplicates"           "coding (2)" "$out"
write_bsync_conf 0 "$T/default"
out=$(bsync -C)
assert_contains "missing dest uses DEFAULT_DEST" "Dest: $T/default" "$out"
cleanup

# ---------------------------------------------------------------- sync

section "Single label sync"
new_sandbox
mkdir -p "$T/src/a" "$T/src/foo" "$T/src/foobar" "$T/src/it's space"
echo keep > "$T/src/a/keep"; echo tmp > "$T/src/a/x.tmp"
echo 1 > "$T/src/foo/f1"; echo 2 > "$T/src/foobar/f2"; echo z > "$T/src/it's space/z"
sync_conf <<EOC
[main]
dir = $T/src/a/
dir = $T/src/foo/
dir = $T/src/foobar
dir = $T/src/it's space/
exclude = *.tmp
dest = $T/dest
EOC
out=$(bsync -l main -n); rc=$?
assert_eq "dry-run exits 0" "0" "$rc"
assert_eq "dry-run copies nothing" "" "$(find "$T/dest" -type f)"
out=$(bsync -l main); rc=$?
assert_eq "sync exits 0" "0" "$rc"
assert_contains "success message" "completed" "$out"
assert_file "file copied with its absolute path" "$T/dest$T/src/a/keep"
assert_no_file "excluded file not copied" "$T/dest$T/src/a/x.tmp"
assert_file "foo/ kept apart"    "$T/dest$T/src/foo/f1"
assert_file "foobar kept apart"  "$T/dest$T/src/foobar/f2"
assert_file "path with space and quote" "$T/dest$T/src/it's space/z"
out=$(bsync -l nope); rc=$?
assert_eq "unknown label exits 1" "1" "$rc"
cleanup

section "Errors"
new_sandbox
mkdir -p "$T/src/a"; echo x > "$T/src/a/x"
sync_conf <<EOC
[unmounted]
dir = $T/src/a/
dest = $T/nas/backup
[badsrc]
dir = /nonexistent/bsync/dir/
dest = $T/dest
[nodest]
dir = $T/src/a/
EOC
out=$(bsync -l unmounted); rc=$?
assert_eq "missing destination exits 1" "1" "$rc"
assert_contains "missing destination explained" "does not exist (is the NAS mounted?)" "$out"
assert_no_file "missing destination not created" "$T/nas"
out=$(bsync -l badsrc); rc=$?
assert_eq "rsync failure exits 1" "1" "$rc"
assert_contains "rsync error shown" "rsync failed" "$out"
out=$(bsync -l nodest); rc=$?
assert_eq "no dest and no DEFAULT_DEST exits 1" "1" "$rc"
mkdir -p "$T/default"; write_bsync_conf 0 "$T/default"
out=$(bsync -l nodest); rc=$?
assert_eq "DEFAULT_DEST used for sync" "0" "$rc"
assert_file "copied into DEFAULT_DEST" "$T/default$T/src/a/x"
out=$(bsync); rc=$?
assert_eq "full backup with a failing label exits 1" "1" "$rc"
assert_contains "full backup lists failed labels" "badsrc:0" "$out"
cleanup

# ---------------------------------------------------------------- snapshots

section "Snapshots"
new_sandbox
write_bsync_conf 3
mkdir -p "$T/src/data"; head -c 100000 /dev/urandom > "$T/src/data/blob"
sync_conf <<EOC
[data]
dir = $T/src/data/
dest = $T/dest
EOC
out=$(bsync -l data); rc=$?
assert_eq "label sync with snapshots exits 0" "0" "$rc"
assert_file "label sync goes to latest/" "$T/dest/latest$T/src/data/blob"
for d in 2020-01-01_00-00-00 2020-01-02_00-00-00 2020-01-03_00-00-00 2020-01-04_00-00-00; do
    mkdir -p "$T/dest/snapshots/$d"
done
out=$(bsync -n); rc=$?
assert_eq "full dry-run exits 0" "0" "$rc"
assert_contains "dry-run announces removals" "Would remove: $T/dest/snapshots/2020-01-01_00-00-00" "$out"
assert_eq "dry-run removes nothing" "4" "$(find "$T/dest/snapshots" -mindepth 1 -maxdepth 1 | wc -l)"
assert_contains "dry-run destination not corrupted" "    $T/dest/snapshots/20" "$out"
out=$(bsync); rc=$?
assert_eq "full backup exits 0" "0" "$rc"
assert_eq "NB_SNAPSHOTS=3 keeps 3 snapshots" "3" "$(find "$T/dest/snapshots" -mindepth 1 -maxdepth 1 | wc -l)"
assert_file "newest fake snapshots kept" "$T/dest/snapshots/2020-01-04_00-00-00"
first=$(find "$T/dest/snapshots" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort | tail -1)
sleep 1.1
out=$(bsync); rc=$?
second=$(find "$T/dest/snapshots" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort | tail -1)
assert_eq "second full backup exits 0" "0" "$rc"
ino1=$(stat -c %i "$T/dest/snapshots/$first$T/src/data/blob")
ino2=$(stat -c %i "$T/dest/snapshots/$second$T/src/data/blob")
if [[ "$first" != "$second" && -n "$ino1" && "$ino1" == "$ino2" ]]; then
    pass "unchanged file hard-linked between snapshots"
else
    fail "unchanged file hard-linked between snapshots" "$first:$ino1 / $second:$ino2"
fi
out=$(bsync -l data)
assert_contains "existing snapshots listed" "$second" "$out"
cleanup

section "Snapshots: failures never destroy good snapshots"
# helpers for this section
complete_snapshots() { find "$T/dest/snapshots" -mindepth 1 -maxdepth 1 -type d ! -name '*.incomplete' -printf '%f\n' | sort | tr '\n' ' '; }
incomplete_count()   { find "$T/dest/snapshots" -mindepth 1 -maxdepth 1 -type d -name '*.incomplete' | wc -l; }
new_sandbox
write_bsync_conf 3
mkdir -p "$T/src/data"; echo data > "$T/src/data/f"
for d in 2020-01-01_00-00-00 2020-01-02_00-00-00 2020-01-03_00-00-00; do
    mkdir -p "$T/dest/snapshots/$d"; echo "$d" > "$T/dest/snapshots/$d/marker"
done
good="2020-01-01_00-00-00 2020-01-02_00-00-00 2020-01-03_00-00-00 "
sync_conf <<EOC
[good]
dir = $T/src/data/
dest = $T/dest
[bad]
dir = /nonexistent/bsync/dir/
dest = $T/dest
EOC
out=$(bsync); rc=$?
assert_eq "partial failure exits 1" "1" "$rc"
assert_eq "partial failure keeps every good snapshot" "$good" "$(complete_snapshots)"
assert_eq "partial failure leaves one .incomplete snapshot" "1" "$(incomplete_count)"
assert_contains "partial failure explained" "incomplete" "$out"
for i in 1 2; do sleep 1.1; bsync >/dev/null; done
assert_eq "3 failures in a row keep every good snapshot" "$good" "$(complete_snapshots)"
assert_eq "only the last .incomplete snapshot is kept" "1" "$(incomplete_count)"
sync_conf <<EOC
[good]
dir = $T/src/data/
dest = $T/dest
EOC
out=$(bsync -n)
assert_not_contains "link-dest never uses an incomplete snapshot" ".incomplete" "$(grep -- '--link-dest' <<< "$out")"
assert_contains "link-dest uses the newest complete snapshot" "--link-dest=$T/dest/snapshots/2020-01-03_00-00-00" "$out"
sleep 1.1
out=$(bsync); rc=$?
assert_eq "success after failures exits 0" "0" "$rc"
assert_eq "success removes stale .incomplete snapshots" "0" "$(incomplete_count)"
assert_eq "rotation done after success only" "3" "$(complete_snapshots | wc -w)"
assert_no_file "oldest snapshot rotated after success" "$T/dest/snapshots/2020-01-01_00-00-00"
newest=$(complete_snapshots | awk '{print $NF}')
assert_file "new snapshot finalized with its data" "$T/dest/snapshots/$newest$T/src/data/f"
cleanup

# ---------------------------------------------------------------- add sync

section "Add sync (-a)"
new_sandbox
sync_conf <<EOC
[existing]
dir = /tmp
dest = /tmp
EOC
out=$(printf 'existing\n/data/one\n\nnode_modules/\n\n/backup\n' | EDITOR=true bsync -a); rc=$?
assert_eq "add sync exits 0" "0" "$rc"
assert_contains "duplicate label warned" "already exists" "$out"
assert_contains "section appended" $'[existing]\ndir=/data/one\nexclude=node_modules/\ndest=/backup' "$(cat "$T/conf/FileSync.conf")"
before=$(cat "$T/conf/FileSync.conf")
printf '#!/bin/sh\n: > "$1"\n' > "$T/empty_editor"; chmod +x "$T/empty_editor"
out=$(printf 'new\n/data\n\n\n/backup\n' | EDITOR="$T/empty_editor" bsync -a)
assert_contains "emptied file cancels" "Cancelled" "$out"
assert_eq "cancel leaves config untouched" "$before" "$(cat "$T/conf/FileSync.conf")"
out=$(printf 'x\n\n\n\n' | EDITOR=true bsync -a); rc=$?
assert_eq "add sync without dir exits 1" "1" "$rc"
cleanup

# ---------------------------------------------------------------- output

section "Restore (-r)"
new_sandbox
write_bsync_conf 3
mkdir -p "$T/src/a/sub/deep" "$T/restored" "$T/restored2"
echo v1 > "$T/src/a/f1"; echo v1 > "$T/src/a/f2"; echo deep > "$T/src/a/sub/deep/d"
sync_conf <<EOC
[data]
dir = $T/src/a/
dest = $T/dest
[elsewhere]
dir = $T/src/a/
dest = $T/missing
EOC
out=$(bsync -r data); rc=$?
assert_eq "restore with no backup exits 1" "1" "$rc"
bsync -l data >/dev/null; mkdir -p "$T/dest/snapshots"
first=""
bsync >/dev/null
first=$(find "$T/dest/snapshots" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort | tail -1)
echo changed > "$T/src/a/f1"; rm "$T/src/a/f2"; echo local > "$T/src/a/f3"
out=$(bsync -r data -n); rc=$?
assert_eq "restore dry-run exits 0" "0" "$rc"
assert_contains "restore dry-run counts" "1 new file(s), 1 file(s) replaced" "$out"
assert_no_file "restore dry-run changes nothing" "$T/src/a/f2"
out=$(bsync -r data </dev/null); rc=$?
assert_eq "restore without terminal nor --yes exits 1" "1" "$rc"
assert_contains "restore asks for --yes" "add --yes" "$out"
assert_no_file "refused restore changes nothing" "$T/src/a/f2"
out=$(bsync -r data --yes); rc=$?
assert_eq "restore exits 0" "0" "$rc"
assert_eq "deleted file restored" "v1" "$(cat "$T/src/a/f2")"
assert_eq "modified file restored" "v1" "$(cat "$T/src/a/f1")"
assert_eq "replaced version kept aside" "changed" "$(cat "$T/src/a/"f1.bsync-* 2>/dev/null)"
assert_file "files absent from the backup are not deleted" "$T/src/a/f3"
out=$(bsync -r data --yes)
assert_contains "second restore has nothing to do" "Nothing to do" "$out"
out=$(bsync -r data -y --to "$T/restored"); rc=$?
assert_eq "restore --to exits 0" "0" "$rc"
assert_file "restore --to keeps the absolute path" "$T/restored$T/src/a/f1"
out=$(bsync -r data -y --to "$T/restored2" --path "$T/src/a/sub/deep"); rc=$?
assert_eq "restore --path exits 0" "0" "$rc"
assert_file "restore --path restores that path" "$T/restored2$T/src/a/sub/deep/d"
assert_no_file "restore --path restores only that path" "$T/restored2$T/src/a/f1"
out=$(bsync -r data -y --path /not/backed/up); rc=$?
assert_eq "restore of a path not in the backup exits 1" "1" "$rc"
assert_contains "restore of a missing path explained" "Nothing found to restore" "$out"
sleep 1.1; echo v2 > "$T/src/a/f1"; bsync >/dev/null   # new second: new snapshot name and mtime
echo v3 > "$T/src/a/f1"
bsync -r data -y >/dev/null
assert_eq "restore uses the newest snapshot by default" "v2" "$(cat "$T/src/a/f1")"
bsync -r data -y --from "$first" >/dev/null
assert_eq "restore --from an older snapshot" "v1" "$(cat "$T/src/a/f1")"
echo v4 > "$T/src/a/f1"; bsync -l data >/dev/null; echo v5 > "$T/src/a/f1"
bsync -r data -y --from latest >/dev/null
assert_eq "restore --from latest" "v4" "$(cat "$T/src/a/f1")"
out=$(bsync -r data -y --from 2020-01-01_00-00-00); rc=$?
assert_eq "restore from an unknown snapshot exits 1" "1" "$rc"
mkdir -p "$T/dest/snapshots/2021-01-01_00-00-00.incomplete"
out=$(bsync -r data -y --from 2021-01-01_00-00-00.incomplete); rc=$?
assert_eq "restore from an incomplete snapshot exits 1" "1" "$rc"
out=$(bsync -r data -y --to "$T/nowhere"); rc=$?
assert_eq "restore into a missing folder exits 1" "1" "$rc"
out=$(bsync -r nope -y); rc=$?
assert_eq "restore of an unknown label exits 1" "1" "$rc"
out=$(bsync -r elsewhere -y); rc=$?
assert_eq "restore from an unavailable destination exits 1" "1" "$rc"
out=$(bsync --from latest); rc=$?
assert_eq "--from without --restore exits 1" "1" "$rc"
out=$(bsync -S); rc=$?
assert_eq "-S exits 0" "0" "$rc"
assert_contains "-S shows the last full backup" "Last complete full backup: 20" "$out"
assert_contains "-S shows unavailable destinations" "$T/missing  (labels: elsewhere)"$'\n'"  not available" "$out"
cleanup

section "Restore without snapshots"
new_sandbox
mkdir -p "$T/src/b"; echo one > "$T/src/b/x"
sync_conf <<EOC
[b]
dir = $T/src/b/
dest = $T/dest
EOC
bsync -l b >/dev/null; rm "$T/src/b/x"
out=$(bsync -r b -y); rc=$?
assert_eq "restore with NB_SNAPSHOTS=0 exits 0" "0" "$rc"
assert_eq "restore with NB_SNAPSHOTS=0 restores" "one" "$(cat "$T/src/b/x")"
out=$(bsync -r b -y --from latest); rc=$?
assert_eq "--from refused without snapshots" "1" "$rc"
cleanup

section "Install / uninstall (PREFIX)"
new_sandbox
mkdir -p "$T/home"
out=$(PREFIX="$T/prefix" HOME="$T/home" "$PROJECT_ROOT/install.sh" 2>&1); rc=$?
assert_eq "install exits 0" "0" "$rc"
assert_file "binary installed" "$T/prefix/bin/bsync"
assert_file "sources installed" "$T/prefix/share/backup-sync/src/processing/restore.sh"
assert_file "README installed" "$T/prefix/share/doc/backup-sync/README.md"
assert_file "user bsync.conf created" "$T/home/.config/bsync/bsync.conf"
assert_contains "installed binary runs" "bsync " "$(HOME="$T/home" "$T/prefix/bin/bsync" -V 2>&1)"
assert_contains "installed binary uses ~/.config/bsync" "none (add one with bsync -a)" "$(HOME="$T/home" "$T/prefix/bin/bsync" -L 2>&1)"
echo "# mine" >> "$T/home/.config/bsync/FileSync.conf"
touch "$T/prefix/share/backup-sync/src/stale.sh"
PREFIX="$T/prefix" HOME="$T/home" "$PROJECT_ROOT/install.sh" >/dev/null 2>&1
assert_contains "reinstall keeps the user configuration" "# mine" "$(cat "$T/home/.config/bsync/FileSync.conf")"
assert_no_file "reinstall removes stale sources" "$T/prefix/share/backup-sync/src/stale.sh"
out=$(echo n | PREFIX="$T/prefix" HOME="$T/home" "$PROJECT_ROOT/uninstall.sh" 2>&1); rc=$?
assert_eq "uninstall exits 0" "0" "$rc"
assert_no_file "binary removed" "$T/prefix/bin/bsync"
assert_no_file "sources removed" "$T/prefix/share/backup-sync"
assert_file "configuration kept when answering n" "$T/home/.config/bsync/FileSync.conf"
PREFIX="$T/prefix" HOME="$T/home" "$PROJECT_ROOT/install.sh" >/dev/null 2>&1
echo y | PREFIX="$T/prefix" HOME="$T/home" "$PROJECT_ROOT/uninstall.sh" >/dev/null 2>&1
assert_no_file "configuration removed when answering y" "$T/home/.config/bsync"
cleanup

section "Global configuration"
new_sandbox
echo 'NB_SNAPSHOTS=five' >> "$T/conf/bsync.conf"
out=$(bsync -L); rc=$?
assert_eq "non-numeric NB_SNAPSHOTS exits 1" "1" "$rc"
assert_contains "non-numeric NB_SNAPSHOTS explained" "NB_SNAPSHOTS must be a number" "$out"
cleanup

section "Add sync without final newline"
new_sandbox
printf '[existing]\ndir = /tmp\ndest = /tmp' > "$T/conf/FileSync.conf"
printf 'new\n/data\n\n\n/backup\n' | EDITOR=true bsync -a >/dev/null
assert_contains "new section on its own line" $'dest = /tmp\n[new]' "$(cat "$T/conf/FileSync.conf")"
assert_eq "both sections parsed" "2" "$(bsync -L | grep -c '>>>')"
cleanup

section "Output"
new_sandbox
out=$(bsync -h)
assert_contains "help lists -C" "--parse-conf" "$out"
assert_contains "help lists --restore" "--restore <label>" "$out"
assert_contains "--version" "bsync 1." "$(bsync --version)"
assert_not_contains "no ANSI codes when piped" $'\e[' "$out"
cleanup

# ---------------------------------------------------------------- summary

printf '\n%d passed, %d failed\n' "$PASSED" "$FAILED"
[[ $FAILED -eq 0 ]]
