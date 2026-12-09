#!/bin/bash
# run-oneshot.sh — retire a launchd one-shot job, then run it.
#
# Usage (from a generated plist; install-scheduled-tasks.sh writes this):
#   run-oneshot.sh <schedule-id> <label> <command> [args...]
# Usage (from the installer):
#   run-oneshot.sh --spent <schedule-id>   exit 0 if its time has passed, 1 if not
#
# <schedule-id> is once-YYYY-MM-DD-HH-MM. launchd's StartCalendarInterval has no
# year component, so the Month+Day entry such an id becomes fires on that date
# EVERY year until something removes the job. This wrapper is that something, and
# it covers every job kind alike: the installer puts it in front of the runner
# for a `prompt` job and in front of the script for a `script` job.
#
# Why it does NOT `launchctl bootout` its own label: launchd answers a job that
# boots itself out by SIGKILLing the job's whole process tree, the caller
# included. Both 2026 December one-shots tried it. The Q4 re-check's bootout
# returned exit 137 and took the runner down with it before the end marker; no
# later cleanup step ran. So retirement here is made only of steps that survive
# being killed at any point:
#
#   1. Remove the plist file BEFORE running anything. Deleting the file of a
#      loaded job does not stop or kill it; launchd keeps the loaded copy for
#      this run, then forgets the job at the next logout or reboot. Doing this
#      first means no later failure, timeout or SIGKILL can leave it registered.
#   2. A date guard. While the loaded copy lingers (the Studio can run a year
#      without a reboot), a firing more than GRACE_DAYS after the id's date is
#      the next year's re-fire: log it, remove the plist again, exit 0, and run
#      nothing. The id carries its own year, so this needs no state file and
#      cannot be defeated by a run that died before writing one.
#   3. `install-scheduled-tasks.sh` treats a spent id (`--spent` below) as
#      retired: it stops writing that plist, deletes a leftover one, and under
#      --load boots the job out from outside it, where doing so is safe.
#
# A one-shot is retired whether its run succeeds or fails. Keeping a failed one
# registered would buy nothing: launchd would not fire it again until the same
# date next year, which is never what a dated one-shot wants. The runner's
# failure email says the job is retired, so a failed run is rerun by hand.
#
# A run BEFORE the id's date (a manual `launchctl kickstart` to test it) is not
# the scheduled firing: it runs without retiring anything.
#
# The task row, the schedule id, the prompt and the script are left as inert
# history. This wrapper never edits a tracked or shared file: a job rewriting
# the installer or a task table from inside a shared, concurrently edited
# checkout would leave an unowned diff behind. Delete them by hand when tidy.
#
# No main() wrapper (LINT.md -> Scheduled tasks): this script never waits on
# anything. It either exits or `exec`s the job, which replaces it, so nothing
# is left reading this file while the job runs.
set -euo pipefail

# How late a firing may be and still count as the scheduled one. launchd runs a
# calendar job missed during sleep on the next wake, so a machine asleep over
# the date runs it late. Anything under a year separates late from next year.
GRACE_DAYS=30

die() { echo "run-oneshot: $*" >&2; exit 64; }

# Parse once-YYYY-MM-DD-HH-MM into a YYYYMMDDHHMM stamp, rejecting a date that
# does not exist (a round trip through date(1) would quietly roll 02-30 over).
target_stamp() {
  local id="$1" stamp
  [[ "$id" =~ ^once-([0-9]{4})-([0-9]{2})-([0-9]{2})-([0-9]{2})-([0-9]{2})$ ]] \
    || die "not a one-shot schedule id: '$id' (expected once-YYYY-MM-DD-HH-MM)"
  stamp="${BASH_REMATCH[1]}${BASH_REMATCH[2]}${BASH_REMATCH[3]}${BASH_REMATCH[4]}${BASH_REMATCH[5]}"
  [[ "$(date -j -f '%Y%m%d%H%M' "$stamp" '+%Y%m%d%H%M' 2>/dev/null)" == "$stamp" ]] \
    || die "schedule id names a date that does not exist: '$id'"
  printf '%s\n' "$stamp"
}

# BORG_ONESHOT_NOW (YYYYMMDDHHMM) pins the clock. It exists for tests only.
now_stamp() {
  if [[ -n "${BORG_ONESHOT_NOW:-}" ]]; then
    [[ "$BORG_ONESHOT_NOW" =~ ^[0-9]{12}$ ]] || die "BORG_ONESHOT_NOW must be YYYYMMDDHHMM"
    printf '%s\n' "$BORG_ONESHOT_NOW"
  else
    date '+%Y%m%d%H%M'
  fi
}

if [[ "${1:-}" == "--spent" ]]; then
  [[ $# -eq 2 ]] || die "usage: run-oneshot.sh --spent <schedule-id>"
  target="$(target_stamp "$2")"
  now="$(now_stamp)"
  if (( 10#$now >= 10#$target )); then exit 0; else exit 1; fi
fi

[[ $# -ge 3 ]] || die "usage: run-oneshot.sh <schedule-id> <label> <command> [args...]"
SCHEDULE_ID="$1"
LABEL="$2"
shift 2
[[ "$LABEL" == com.theborg.* ]] || die "refusing a label outside com.theborg.*: '$LABEL'"

TARGET="$(target_stamp "$SCHEDULE_ID")"
NOW="$(now_stamp)"
EXPIRES="$(date -j -v+"${GRACE_DAYS}"d -f '%Y%m%d%H%M' "$TARGET" '+%Y%m%d%H%M')"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
STAMP="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

# Messages go to stdout (launchd.out) and the unified log. A skip or a
# retirement is expected behavior, not an error for launchd.err.
say() {
  echo "===== $STAMP $LABEL ($SCHEDULE_ID): $* ====="
  logger -t borg-oneshot "$LABEL ($SCHEDULE_ID): $*" 2>/dev/null || true
}

if (( 10#$NOW < 10#$TARGET )); then
  say "run before its date; running without retiring it"
  exec "$@"
fi

if (( 10#$NOW >= 10#$EXPIRES )); then
  rm -f "$PLIST"
  say "fired more than $GRACE_DAYS days after its date, so this is a later year's re-fire; skipped and not run. Remove the loaded job with: launchctl bootout gui/\$(id -u)/$LABEL"
  exit 0
fi

rm -f "$PLIST"
say "retired (plist removed) before running; it will not fire again"

# Tells the runner this is a one-shot, so its failure email does not promise a
# next firing that will never come.
export BORG_ONESHOT="$SCHEDULE_ID"
exec "$@"
