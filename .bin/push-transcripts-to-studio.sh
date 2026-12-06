#!/bin/bash
# push-transcripts-to-studio.sh — copy this machine's Claude Code and Codex
# session transcripts to the Mac Studio, so the weekly c4po-retro job (which
# runs there) can read sessions that happened on another machine.
#
# Runs on the MacBook as launchd job com.theborg.macbook-transcript-push
# (`.bin/install-scheduled-tasks.sh --role macbook --load`). Model-less.
#
# What it copies, into ~/.claude-remote/<host-label>/ on the Studio:
#   claude/projects/        top-level session *.jsonl and subagents/*.jsonl
#                           from ~/.claude/projects/ (no memory/, tool-results/
#                           or other support files)
#   codex/sessions/         rollout-*.jsonl from $CODEX_HOME/sessions/
#   codex/archived_sessions/  the same from $CODEX_HOME/archived_sessions/
#   .last-push              heartbeat the retro reads to detect a stale feed
#
# The Studio folder is outside ~/theborg on purpose: transcripts hold whatever
# a session printed, secrets included, and the workspace is Drive-mirrored.
# File times are preserved (-t) because the retro picks its window by mtime.
# Nothing is ever deleted on the Studio (no --delete), so local transcript
# cleanup cannot remove copies the retro has not read yet.
#
# Setup (once, on this machine):
#   ssh-keygen -t ed25519 -N '' -C borg-transcript-push -f ~/.ssh/borg_transcript_push
#   # ~/.ssh/config:
#   #   Host borg-transcript-push
#   #     HostName <the Studio's tailnet name or IP>
#   #     User <your Studio user>
#   #     IdentityFile ~/.ssh/borg_transcript_push
#   #     IdentitiesOnly yes
# and on the Studio, add the public key to ~/.ssh/authorized_keys behind the
# forced command .bin/transcript-push-gate.sh documents. That gate refuses
# everything except an rsync write under ~/.claude-remote/<host>/.
#
# Env overrides: BORG_TRANSCRIPT_PUSH_HOST (ssh alias, default
# borg-transcript-push), BORG_TRANSCRIPT_HOST_LABEL (default macbook),
# CODEX_HOME (default ~/.codex), BORG_TRANSCRIPT_PUSH_SSH (the rsync -e
# command; tests point it at a fake ssh).
#
# Exit status: 0 when every present source was pushed and the heartbeat
# written; nonzero otherwise (including "Studio unreachable"). No email: a
# missed hour is normal for a laptop, and a feed that stays down is reported by
# the retro's staleness check instead.
set -euo pipefail

# Body in main(): this waits on ssh, and the file sits in a synced tree that
# another writer can rewrite mid-run (LINT.md → shell scripts).
main() {

local dest_host="${BORG_TRANSCRIPT_PUSH_HOST:-borg-transcript-push}"
local label="${BORG_TRANSCRIPT_HOST_LABEL:-macbook}"
local codex_home="${CODEX_HOME:-$HOME/.codex}"
local remote=".claude-remote/$label"
local ssh_cmd="${BORG_TRANSCRIPT_PUSH_SSH:-ssh -o BatchMode=yes -o ConnectTimeout=20 -o ServerAliveInterval=30}"

[[ "$label" =~ ^[A-Za-z0-9._-]+$ && "$label" != *..* ]] || {
  echo "error: bad host label: $label" >&2; return 64; }

echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) push start -> $dest_host:$remote"

# push <src dir> <remote subdir> <file glob>
push() {
  local src="$1" sub="$2" glob="$3"
  if [[ ! -d "$src" ]]; then
    echo "skip: $src does not exist"
    return 0
  fi
  rsync -rt --partial --timeout=120 --prune-empty-dirs \
    --exclude='memory/' --exclude='tool-results/' \
    --include='*/' --include="$glob" --exclude='*' \
    -e "$ssh_cmd" \
    "$src/" "$dest_host:$remote/$sub/"
}

push "$HOME/.claude/projects"         "claude/projects"         '*.jsonl'
push "$codex_home/sessions"           "codex/sessions"          'rollout-*.jsonl'
push "$codex_home/archived_sessions"  "codex/archived_sessions" 'rollout-*.jsonl'

# Heartbeat last, so it only moves when every push above succeeded (set -e).
local count_claude=0 count_codex=0
[[ -d "$HOME/.claude/projects" ]] && count_claude=$(find "$HOME/.claude/projects" -name '*.jsonl' -not -path '*/memory/*' -not -path '*/tool-results/*' | wc -l | tr -d ' ')
count_codex=$( { find "$codex_home/sessions" "$codex_home/archived_sessions" -name 'rollout-*.jsonl' 2>/dev/null || true; } | wc -l | tr -d ' ')

local beat
beat="$(mktemp -t borg-last-push)"
trap 'rm -f "$beat"' RETURN
printf '{"ts":"%s","label":"%s","claude_files":%s,"codex_files":%s}\n' \
  "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$label" "$count_claude" "$count_codex" > "$beat"
rsync -t --timeout=60 -e "$ssh_cmd" "$beat" "$dest_host:$remote/.last-push"

echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) push ok (claude=$count_claude codex=$count_codex)"
}
main "$@"; exit $?
