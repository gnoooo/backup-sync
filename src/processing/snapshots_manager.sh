#!/bin/bash

# Snapshots of full backups (enabled when NB_SNAPSHOTS > 1)
#
# Layout of a destination:
#   latest/                         single-label syncs (bsync -l)
#   snapshots/<date>/               complete full backups
#   snapshots/<date>.incomplete/    full backup running, failed or interrupted
#
# A full backup writes into <date>.incomplete/. finalize_snapshot renames it
# only if every label of that destination succeeded, then rotates: a failed
# or interrupted backup never removes a good snapshot. Incomplete snapshots
# are never counted nor used as --link-dest.

INCOMPLETE_SUFFIX=".incomplete"
SNAPSHOT_GLOB="[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]_[0-9][0-9]-[0-9][0-9]-[0-9][0-9]"

declare -g -A SNAPSHOT_RESULTS=()   # base destination -> ok / failed
declare -g -A HARDLINK_SUPPORT=()   # directory -> 1 / 0
declare -g -A SNAPSHOTS_SHOWN=()    # base destination -> 1 once listed

snapshots_enabled() { (( ${NB_SNAPSHOTS:-0} > 1 )); }

# snapshot names, newest first (complete ones, or incomplete ones)
# Usage: list_snapshots "/dest/snapshots" output_array [incomplete]
list_snapshots() {
    local -n _snaps=$2
    local pattern=$SNAPSHOT_GLOB
    [[ "${3:-}" == incomplete ]] && pattern+=$INCOMPLETE_SUFFIX
    _snaps=()
    local path
    for path in "$1"/$pattern/; do    # glob: sorted oldest first
        [[ -d "$path" ]] || continue  # no match: the pattern itself
        path=${path%/}
        _snaps=("${path##*/}" "${_snaps[@]}")
    done
}

remove_snapshot() {
    if (( DRY_RUN )); then
        printf '%s[dry-run]%s Would remove: %s\n' "$YELLOW" "$RESET" "$1"
    else
        verbose "Removing $1"
        rm -rf -- "$1"
    fi
}

# hard links cannot be created on some SMB/CIFS shares; probed once per dir
supports_hardlinks() {
    local dir=$1
    if [[ -z "${HARDLINK_SUPPORT[$dir]:-}" ]]; then
        local probe="$dir/.bsync_link_probe_$$"
        HARDLINK_SUPPORT[$dir]=0
        touch "$probe" 2>/dev/null && ln "$probe" "$probe.lnk" 2>/dev/null && HARDLINK_SUPPORT[$dir]=1
        rm -f -- "$probe" "$probe.lnk"
    fi
    (( HARDLINK_SUPPORT[$dir] ))
}

# a destination is "ok" only if every label written into it succeeded
# Usage: record_snapshot_result "/dest" rc
record_snapshot_result() {
    if [[ $2 -ne 0 ]]; then
        SNAPSHOT_RESULTS[$1]=failed
    elif [[ "${SNAPSHOT_RESULTS[$1]:-}" != failed ]]; then
        SNAPSHOT_RESULTS[$1]=ok
    fi
}

# end of a full backup for one destination:
#   success -> <date>.incomplete becomes <date>, leftovers removed, rotation
#   failure -> only this <date>.incomplete is kept, no rotation
# Usage: finalize_snapshot "/dest" ; returns 1 if the snapshot is not complete
finalize_snapshot() {
    local dir="$1/snapshots" name=$SNAPSHOT_DATETIME
    local -a snaps=()
    local snap i

    list_snapshots "$dir" snaps incomplete
    if [[ "${SNAPSHOT_RESULTS[$1]:-}" != ok ]]; then
        printf '%sSnapshot incomplete:%s %s\n' "$RED$BOLD" "$RESET" "$dir/$name$INCOMPLETE_SUFFIX" >&2
        printf '       Kept for inspection, not counted as a snapshot. No old snapshot was removed.\n' >&2
        for snap in "${snaps[@]}"; do
            [[ "$snap" != "$name$INCOMPLETE_SUFFIX" ]] && remove_snapshot "$dir/$snap"
        done
        return 1
    fi

    if (( DRY_RUN )); then
        printf '%s[dry-run]%s Would finalize snapshot: %s\n' "$YELLOW" "$RESET" "$dir/$name"
    else
        mv -T -- "$dir/$name$INCOMPLETE_SUFFIX" "$dir/$name" || {
            error "Cannot finalize snapshot $dir/$name"
            return 1
        }
        printf '%sSnapshot completed:%s %s\n' "$GREEN" "$RESET" "$dir/$name"
    fi
    for snap in "${snaps[@]}"; do
        [[ "$snap" != "$name$INCOMPLETE_SUFFIX" ]] && remove_snapshot "$dir/$snap"
    done

    # rotation: keep the NB_SNAPSHOTS newest, the new one included
    list_snapshots "$dir" snaps
    (( DRY_RUN )) && snaps=("$name" "${snaps[@]}")   # not renamed in dry-run
    for (( i = NB_SNAPSHOTS; i < ${#snaps[@]}; i++ )); do
        remove_snapshot "$dir/${snaps[i]}"
    done
    return 0
}

# list the snapshots of a destination (once per run); sizes with -v only:
# a single du call counts shared (hard-linked) files once, so each line
# shows what that snapshot really adds
print_snapshots() {
    local base=$1
    [[ -n "${SNAPSHOTS_SHOWN[$base]:-}" ]] && return 0
    SNAPSHOTS_SHOWN[$base]=1

    local -a snaps=() incomplete=() paths=()
    local snap
    list_snapshots "$base/snapshots" snaps
    list_snapshots "$base/snapshots" incomplete incomplete

    printf '%sSnapshots in %s%s (keeping %s):\n' "$BLUE$BOLD" "$base" "$RESET" "$NB_SNAPSHOTS"
    (( ${#snaps[@]} + ${#incomplete[@]} )) || echo "  none yet"
    for snap in "${snaps[@]}"; do
        printf '  %s>>>%s %s\n' "$GREEN" "$RESET" "$snap"
        paths=("$base/snapshots/$snap" "${paths[@]}")
    done
    for snap in "${incomplete[@]}"; do
        printf '  %s!!!%s %s  %s(failed or interrupted, removed by the next successful backup)%s\n' \
            "$RED" "$RESET" "$snap" "$RED" "$RESET"
    done
    [[ -d "$base/latest" ]] && printf '  %s>>>%s latest/  (single-label syncs)\n' "$GREEN" "$RESET" && paths+=("$base/latest")

    if (( VERBOSE && ${#paths[@]} )); then
        echo "(verbose) Disk usage, oldest first (shared files counted once):"
        du -sh -- "${paths[@]}" 2>/dev/null | sed 's/^/(verbose)   /'
    fi
    echo
}
