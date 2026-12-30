#!/bin/bash
# Send a multipart plain-text + HTML notification, reading Markdown from stdin.
#
# HTML is the default for every caller. The bundled Python 3 renderer has no
# third-party dependencies and supports the scheduled jobs' Markdown subset:
# headings, ordered/unordered lists, pipe tables, links, emphasis, inline and
# fenced/indented code, block quotes, rules, and paragraphs. It escapes raw
# HTML; nested lists, images, footnotes, task lists, and other extensions remain
# readable text. The original body is always the first (text/plain) alternative.
#
# Outbound-only by design: no MCP server. Scheduled model tasks run via
# run-scheduled-task.sh with --strict-mcp-config and < /dev/null, while
# deterministic shell maintenance invokes this directly. This script sends
# over Gmail SMTP via curl — no server, nothing to clobber.
#
# Usage: notify-email.sh <agent> [subject] < body
#   agent   — c4po | mrs-beast | financial-mgr-warrenbotfett (labels the From line + subject)
#   subject — optional; defaults to "[Borg/<agent>] notification"
#
# Credentials come from the Borg's single consolidated env file (chmod 600).
# It lives at ~/.borg-secrets/.env, OUTSIDE the workspace, because ~/theborg is
# a Google Drive mirror root — a secret stored under it uploads to the cloud in
# plaintext, and a Drive-side delete propagates down and removes it locally.
# Resolution order: $BORG_ENV_FILE, then ~/.borg-secrets/.env, then the legacy
# $BORG_ROOT/.env. The legacy path may be a symlink to the real file, but
# nothing here depends on that symlink existing (it has been deleted once, by
# a Drive-side cleanup, silently breaking every scheduled notification).
# Keys:
#   EMAIL_SMTP_USER  — Gmail address used to authenticate (e.g. selfaware97@gmail.com)
#   EMAIL_SMTP_PASS  — a Gmail *App Password* (not the account password; needs 2FA)
#   EMAIL_FROM       — From address (defaults to EMAIL_SMTP_USER)
#   EMAIL_TO         — recipient (e.g. the-user@example.com)
#   EMAIL_SMTP_HOST  — optional; defaults to smtp.gmail.com
#   EMAIL_SMTP_PORT  — optional; defaults to 587
#
# Resume footer: Codex exposes the exact current session as $CODEX_THREAD_ID;
# prefer it over the runner's pre-launch `codex resume --last` fallback. For
# Claude-driven runs, $BORG_SESSION_ID is pinned before launch. Either tells the
# user how to continue the exact headless session. It remains unchanged in the
# plain part and becomes a muted, separated footer with a code block in HTML.
# Model-less launchd jobs have no session, so they get a provenance footer
# instead: the job's Label (from $XPC_SERVICE_NAME) and how to open the agent.
#
# Failed sends: any non-zero exit after argument parsing is logged to
# tmp/notify-failures.log, raises a desktop alert (at most daily during an
# outage), and keeps the message in tmp/notify-failed/ for 90 days as
# <ts>-<task>.md (the body) plus <ts>-<task>.meta (agent, subject, resume
# command). The re-send command is in c4po/.claude/rules/email-outage-recovery.md.
#
# Why there is no --next-prompt flag (decided 2026-09-16). Job emails end with a
# `## Suggested Next Prompt` section per the workspace AGENTS.md communication
# style, but each CALLER composes that section into the body it pipes in; this
# script neither adds nor validates one. The resume footer above is centralized
# because it is derived from environment this script can see, is identical every
# run, and the caller cannot know it. The suggested prompt is the opposite on all
# three counts: it is unique per run, it depends on findings only the caller has,
# and the convention requires OMITTING it when a run leaves no meaningful next
# step — a judgment no shell can make. A flag would therefore be pure pass-through
# of model-authored multi-line Markdown through an argv slot, when the body
# already travels safely on stdin. Callers with no model (run-cli-update.sh,
# run-scheduled-task.sh's failure alert) append a static section themselves.
set -euo pipefail

AGENT="${1:?usage: notify-email.sh <agent> [subject] < body}"
SUBJECT="${2:-[Borg/$AGENT] notification}"

# Workspace root = parent of this script's .bin/ dir; BORG_ROOT overrides.
BORG_ROOT_DIR="${BORG_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

# Record every failed send in the sentinel the daily security audit reads, not
# only the runner's own sends. Model-driven jobs pipe to this script themselves,
# so a failure there reached only the transcript: the burndown's plan email
# failed on 2026-10-21 and 10-28 while the run exited 0. All guarded, like the
# runner's notify_failed — a broken escalation must not mask the real exit code.
#
# The log alone is a circular alert path: the security audit reports it BY
# EMAIL, so an outage of the channel hides itself. (The Gmail "Login denied"
# outage from 2026-11-27 ran over two weeks and 60+ lost sends this way —
# model jobs exit 0 after a failed pipe, so the runner's notify_failed never
# fired.) So a failure also raises the same macOS desktop notification as the
# runner's notify_failed, which needs no email. To avoid one alert per send
# (79 in that outage), $DOWN_MARKER records that the channel is down: the first
# failure after a success alerts and creates it; a successful send deletes it,
# so the next outage alerts again.
#
# While the marker stands, re-alert at most once a day (marker mtime older than
# DOWN_REALERT_MIN). A desktop notification is transient and lands on the
# Studio's screen, which the user often isn't watching (they work from the
# MacBook too); one missed banner must not mean another silent fortnight. Daily
# bounds a two-week outage at ~14 alerts instead of one per send.
DOWN_MARKER="$BORG_ROOT_DIR/tmp/notify-email.down"
DOWN_REALERT_MIN=1440

# Keep the message itself, so recovering from an outage is a re-send and not a
# hunt for each lost report (12 by hand on 2026-12-13; model-less senders had
# kept no copy at all).
#
# The .md is the caller's body WITHOUT the footer: a re-send runs through this
# script again, which would append a second one. Everything else a re-send needs
# goes in the .meta sidecar, so nothing has to be stripped from the body. That
# includes the resume command, because the session doing the re-send is not the
# session the report came from. Neither file ever holds a credential.
#
# The function body is a subshell: umask and noclobber stay local, and even a
# fatal error in here cannot change the script's exit code.
FAILED_DIR="$BORG_ROOT_DIR/tmp/notify-failed"
FAILED_KEEP_DAYS=90
save_failed_body() (
  [[ -n "$BODY" ]] || exit 0
  umask 077   # bodies can hold private financial or medical content
  set -C      # never overwrite: two sends can fail in the same second
  mkdir -p "$FAILED_DIR" || exit 0
  task="${BORG_TASK_NAME:-$AGENT}"
  task="${task//[^A-Za-z0-9._-]/_}"
  base="$FAILED_DIR/$(date -u +%Y%m%dT%H%M%SZ)-${task:0:80}"
  if ! printf '%s\n' "$BODY" > "$base.md"; then
    base="$base-$$"
    printf '%s\n' "$BODY" > "$base.md" || exit 0
  fi
  printf 'agent=%s\nsubject=%s\nresume=%s\nexit=%s\n' \
    "$AGENT" "${SUBJECT//[$'\t\r\n']/ }" "${RESUME_CMD//[$'\t\r\n']/ }" "$1" > "$base.meta"
)

record_failure() {
  local rc=$?
  # Bound the folder. This runs on success too, so private bodies also age out
  # once the outage is over.
  find "$FAILED_DIR" -maxdepth 1 -type f \( -name '*.md' -o -name '*.meta' \) \
    -mtime +"$FAILED_KEEP_DAYS" -delete 2>/dev/null || true
  if (( rc == 0 )); then
    rm -f "$DOWN_MARKER" 2>/dev/null || true
    return 0
  fi
  local what="notify-email.sh exit $rc: ${SUBJECT//[$'\t\n']/ }"
  mkdir -p "$BORG_ROOT_DIR/tmp" 2>/dev/null || true
  printf '%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${BORG_TASK_NAME:-$AGENT}" "$what" \
    >> "$BORG_ROOT_DIR/tmp/notify-failures.log" 2>/dev/null || true
  save_failed_body "$rc" 2>/dev/null || true
  logger -t borg-notify "$what" 2>/dev/null || true
  if [[ ! -e "$DOWN_MARKER" ]] \
     || [[ -n "$(find "$DOWN_MARKER" -mmin +"$DOWN_REALERT_MIN" 2>/dev/null || true)" ]]; then
    local msg="Email sends are failing (${BORG_TASK_NAME:-$AGENT}, exit $rc). Notifications are not arriving; see tmp/notify-failures.log and tmp/notify-failed/."
    msg="${msg//[\"\\]/}"
    osascript -e "display notification \"$msg\" with title \"Borg: notification channel is DOWN\"" \
      >/dev/null 2>&1 || true
    printf '%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$what" > "$DOWN_MARKER" 2>/dev/null || true
  fi
  return "$rc"
}

# The trap reads both of these, so set them before arming it.
BODY=""
RESUME_CMD=""
if [[ -n "${CODEX_THREAD_ID:-}" ]]; then
  RESUME_CMD="codex resume $CODEX_THREAD_ID"
elif [[ -n "${BORG_RESUME_CMD:-}" || -n "${BORG_SESSION_ID:-}" ]]; then
  RESUME_CMD="${BORG_RESUME_CMD:-claude --resume ${BORG_SESSION_ID:-}}"
fi
trap record_failure EXIT

# Read the body before the env-file and credential checks, so a failure there
# keeps it too. A terminal is read only after them (below): those checks must
# fail at once, not wait for someone to type.
if [[ ! -t 0 ]]; then BODY="$(cat)"; fi

# Find the env file (see header for why the workspace copy is not authoritative).
ENV_FILE="${BORG_ENV_FILE:-}"
if [[ -z "$ENV_FILE" ]]; then
  for _cand in "$HOME/.borg-secrets/.env" "$BORG_ROOT_DIR/.env"; do
    if [[ -f "$_cand" ]]; then ENV_FILE="$_cand"; break; fi
  done
fi
[[ -n "$ENV_FILE" && -f "$ENV_FILE" ]] || {
  echo "notify-email: no env file found (checked \$BORG_ENV_FILE, $HOME/.borg-secrets/.env, $BORG_ROOT_DIR/.env)" >&2
  exit 1
}

# Parse KEY=VALUE rather than sourcing: a secret with a space or shell
# metacharacter must never be executed as code. Comment/blank lines (no match)
# are ignored. Trims a trailing CR for CRLF-saved files.
env_get() { sed -n "s/^$1=//p" "$ENV_FILE" | head -1 | tr -d '\r'; }

EMAIL_SMTP_USER="$(env_get EMAIL_SMTP_USER)"
# Gmail App Passwords are displayed in 4-char groups; the spaces are cosmetic
# and Gmail ignores them. Strip all whitespace so a pasted-with-spaces value works.
EMAIL_SMTP_PASS="$(env_get EMAIL_SMTP_PASS | tr -d '[:space:]')"
EMAIL_TO="$(env_get EMAIL_TO)"
EMAIL_FROM="$(env_get EMAIL_FROM)"
SMTP_HOST="$(env_get EMAIL_SMTP_HOST)"
SMTP_PORT="$(env_get EMAIL_SMTP_PORT)"

[[ -n "$EMAIL_SMTP_USER" ]] || { echo "notify-email: EMAIL_SMTP_USER not set in $ENV_FILE" >&2; exit 1; }
[[ -n "$EMAIL_SMTP_PASS" ]] || { echo "notify-email: EMAIL_SMTP_PASS not set in $ENV_FILE" >&2; exit 1; }
[[ -n "$EMAIL_TO" ]]        || { echo "notify-email: EMAIL_TO not set in $ENV_FILE" >&2; exit 1; }
EMAIL_FROM="${EMAIL_FROM:-$EMAIL_SMTP_USER}"
SMTP_HOST="${SMTP_HOST:-smtp.gmail.com}"
SMTP_PORT="${SMTP_PORT:-587}"

if [[ -t 0 ]]; then BODY="$(cat)"; fi
[[ -n "$BODY" ]] || { echo "notify-email: empty message on stdin" >&2; exit 1; }

# Resume footer — only for scheduled runs that exported a resume handle. Kept
# out of BODY so a failed send saves the body alone (see save_failed_body).
FOOTER=""
if [[ -n "$RESUME_CMD" ]]; then
  AGENT_DIR="${BORG_ROOT:-$HOME/theborg}/$AGENT"
  # Repo-hosted agents live under repos/<name>, not at the workspace root.
  [[ -d "$AGENT_DIR" ]] || AGENT_DIR="${BORG_ROOT:-$HOME/theborg}/repos/$AGENT"
  FOOTER="

— To continue this session, SSH into the Mac Studio and run:
    cd $AGENT_DIR && $RESUME_CMD"
elif [[ "${XPC_SERVICE_NAME:-}" == com.theborg.* ]]; then
  # Provenance footer — model-less launchd jobs have no session to resume, so
  # name the job instead. launchd sets XPC_SERVICE_NAME to the job's Label;
  # outside launchd it is unset, "0", or an app's name, so only our namespace
  # counts. Interactive and ad-hoc sends therefore get no footer.
  AGENT_DIR="${BORG_ROOT:-$HOME/theborg}/$AGENT"
  [[ -d "$AGENT_DIR" ]] || AGENT_DIR="${BORG_ROOT:-$HOME/theborg}/repos/$AGENT"
  FOOTER="

— Sent by launchd job $XPC_SERVICE_NAME (no model session to resume). To follow up, SSH into the Mac Studio and run:
    cd $AGENT_DIR && claude"
fi

PYTHON_BIN="${BORG_PYTHON_BIN:-python3}"
command -v "$PYTHON_BIN" >/dev/null 2>&1 || {
  echo "notify-email: Python 3 not found (set \$BORG_PYTHON_BIN to override)" >&2
  exit 127
}
RENDERER="$BORG_ROOT_DIR/.bin/render-notification-email.py"
[[ -f "$RENDERER" ]] || { echo "notify-email: renderer not found: $RENDERER" >&2; exit 1; }

printf '%s' "$BODY$FOOTER" | "$PYTHON_BIN" "$RENDERER" \
  --agent "$AGENT" \
  --from-address "$EMAIL_FROM" \
  --to-address "$EMAIL_TO" \
  --subject "$SUBJECT" \
  | curl -fsS --ssl-reqd \
  "smtp://$SMTP_HOST:$SMTP_PORT" \
  --mail-from "$EMAIL_FROM" \
  --mail-rcpt "$EMAIL_TO" \
  --user "$EMAIL_SMTP_USER:$EMAIL_SMTP_PASS" \
  --upload-file - >/dev/null
