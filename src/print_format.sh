#!/bin/bash

# Colors and message helpers
#
# Colors hold real escape characters: plain echo/printf print them, so user
# data (paths, labels) is never passed to "echo -e" and never interpreted.
# They are disabled when NO_COLOR is set or stdout is not a terminal (cron,
# systemd, pipes).

RESET=$'\e[0m' BOLD=$'\e[1m' DIM=$'\e[2m'
RED=$'\e[31m' GREEN=$'\e[32m' YELLOW=$'\e[33m' BLUE=$'\e[34m' MAGENTA=$'\e[35m' CYAN=$'\e[36m'

if [[ -n "${NO_COLOR:-}" || ! -t 1 ]]; then
    RESET="" BOLD="" DIM="" RED="" GREEN="" YELLOW="" BLUE="" MAGENTA="" CYAN=""
fi

error()   { printf '%sError:%s %s\n' "$RED$BOLD" "$RESET" "$*" >&2; }
warning() { printf '%sWarning:%s %s\n' "$YELLOW$BOLD" "$RESET" "$*" >&2; }
verbose() { [[ ${VERBOSE:-0} -eq 1 ]] && printf '(verbose) %s\n' "$*"; return 0; }
