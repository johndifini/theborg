#!/bin/bash
# transcript-push-gate.sh — SSH forced command for the MacBook's transcript-push
# key. Installed on the Mac Studio as ~/.local/bin/transcript-push-gate and
# named in that key's authorized_keys line:
#
#   restrict,from="100.64.0.0/10",command="/Users/<you>/.local/bin/transcript-push-gate" ssh-ed25519 AAAA… borg-transcript-push
#
# The installed copy, not this tracked file, is what sshd runs. Keep it outside
# the Drive-mirrored workspace so an edit synced in from another machine cannot
# widen what the key may do. Reinstall after changing this file:
#
#   install -m 755 .bin/transcript-push-gate.sh ~/.local/bin/transcript-push-gate
#
# It stands in for rsync's `rrsync`, which macOS's openrsync does not ship. It
# allows exactly one thing: an rsync *receiver* (`rsync --server` without
# `--sender`) whose destination is under ~/.claude-remote/<host>/. Everything
# else — a shell, a read, a delete, a path outside that tree — is refused.
# The push side is .bin/push-transcripts-to-studio.sh.
set -euo pipefail

ROOT_REL=".claude-remote"
cmd="${SSH_ORIGINAL_COMMAND:-}"

deny() {
  echo "transcript-push-gate: refused: $1" >&2
  logger -t transcript-push-gate "refused ($1): ${cmd:0:200}" 2>/dev/null || true
  exit 1
}

[[ -n "$cmd" ]] || deny "no command (interactive login)"
# No shell syntax at all: the command is split on spaces and exec'd directly,
# never handed to a shell, but refuse metacharacters anyway so nothing that
# looks like an injection attempt gets as far as rsync.
[[ "$cmd" != *[\;\&\|\`\$\<\>\(\)\\\'\"$'\n']* ]] || deny "shell metacharacters"
[[ "$cmd" != *..* ]] || deny "parent-directory reference"

set -f
read -r -a argv <<< "$cmd"
set +f

(( ${#argv[@]} >= 4 )) || deny "too few arguments"
[[ "${argv[0]}" == "rsync" && "${argv[1]}" == "--server" ]] || deny "not an rsync server"

dest="${argv[${#argv[@]}-1]}"
for a in "${argv[@]:2}"; do
  case "$a" in
    --sender) deny "read access" ;;
    --delete*|--remove-*|--del) deny "deletion option" ;;
    --log-file*|--temp-dir*|-T|--partial-dir*|--backup-dir*|--compare-dest*|--copy-dest*|--link-dest*|--files-from*|--include-from*|--exclude-from*)
      deny "option that names a server-side path: $a" ;;
  esac
done

# Destination: relative to $HOME (sshd starts here) or absolute under it, and
# always one host-named directory below ~/.claude-remote/.
dest="${dest#"$HOME"/}"
[[ "$dest" =~ ^${ROOT_REL}/[A-Za-z0-9._-]+(/.*)?$ ]] || deny "destination outside ~/${ROOT_REL}/<host>/"

cd "$HOME"
umask 077
mkdir -p "$ROOT_REL"
chmod 700 "$ROOT_REL"
exec /usr/bin/rsync "${argv[@]:1}"
