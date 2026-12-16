#!/bin/bash
# install-claude-stop-hook.sh — merge the workspace's closing-sections Stop hook
# into a Claude Code user settings file (default ~/.claude/settings.json).
#
# Why this exists: the hook is a `prompt`-type Stop hook that checks a reply
# for the root AGENTS.md -> Communication style closing sections (`## Recap`,
# `## Suggested Next Prompt`). It has to live in user-level settings, which are
# outside the repo, so until 2026-12-16 it existed only in the Mac Studio's
# ~/.claude/settings.json and MacBook sessions ran without it (on 2026-12-08 the
# user had to ask for both sections). The tracked source of truth is now
# .bin/claude-stop-hook-closing-sections.json; this script installs that file
# on any machine. Its cwd predicate skips sessions outside a directory whose
# path ends in /theborg, so it covers the Studio checkout, a MacBook home
# checkout, and a Drive "Other computers/<machine>/theborg" mirror alike.
#
# To change the hook, edit the JSON file, commit, and re-run this on each
# machine. Never hand-edit the prompt in settings.json: the next install
# overwrites it.
#
# Usage:
#   bash .bin/install-claude-stop-hook.sh            merge into the settings file
#   bash .bin/install-claude-stop-hook.sh --print    print the merged JSON, write nothing
#   bash .bin/install-claude-stop-hook.sh --check    exit 0 if already current, 1 if not
#   add --settings <path> (or set CLAUDE_SETTINGS_FILE) to target another file
#
# Run it with `bash`: the MacBook's copy of the workspace arrives through
# Google Drive, which can drop executable bits.
#
# What a write does:
#   - every other key, and every unrelated Stop hook, is preserved;
#   - an existing copy of this hook (a `prompt` hook whose text starts with
#     MARKER_START or contains MARKER_RULE below) is replaced in place, and any
#     extra copies are removed, so re-running never appends a duplicate;
#   - with no copy present, the hook is appended as a new Stop matcher group;
#   - the file is backed up to <file>.bak-YYYYMMDD-HHMMSS first, then replaced
#     atomically with the same permissions. A file that is already current is
#     left untouched (no backup, no rewrite).
# The rewrite re-serializes the file with 2-space JSON indentation; values and
# key order are unchanged. Needs only python3 (Xcode Command Line Tools); no jq.
set -euo pipefail

# Body wrapped in main() so a copy rewritten by Drive mid-run cannot resume at a
# stale byte offset (see install-scheduled-tasks.sh). Keep `exit` on the call line.
main() {
  local mode="write"
  local settings="${CLAUDE_SETTINGS_FILE:-$HOME/.claude/settings.json}"
  usage() { echo "usage: $(basename "$0") [--print|--check] [--settings <path>]" >&2; exit 64; }
  while (( $# > 0 )); do
    case "$1" in
      --print) mode="print" ;;
      --check) mode="check" ;;
      --settings) [[ $# -ge 2 ]] || usage; settings="$2"; shift ;;
      --settings=*) settings="${1#--settings=}" ;;
      -h|--help) usage ;;
      *) usage ;;
    esac
    shift
  done

  local here hook_file
  here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  hook_file="$here/claude-stop-hook-closing-sections.json"
  [[ -f "$hook_file" ]] || { echo "missing hook definition: $hook_file" >&2; exit 1; }
  command -v python3 >/dev/null 2>&1 || {
    echo "python3 not found; install the Xcode Command Line Tools (xcode-select --install)" >&2
    exit 1
  }

  python3 -I - "$mode" "$settings" "$hook_file" <<'PY'
import datetime, json, os, shutil, sys, tempfile

mode, settings_path, hook_path = sys.argv[1:4]
MARKER_START = "You check one formatting rule."
MARKER_RULE = "following the workspace closing-sections rule"

def die(msg):
    print("error: " + msg, file=sys.stderr)
    sys.exit(1)

def is_ours(h):
    if not isinstance(h, dict) or h.get("type") != "prompt":
        return False
    p = h.get("prompt")
    return isinstance(p, str) and (p.startswith(MARKER_START) or MARKER_RULE in p)

with open(hook_path, encoding="utf-8") as fh:
    hook = json.load(fh)
if not is_ours(hook):
    die("%s does not carry the hook's marker phrase; is_ours() would not find it again" % hook_path)

exists = os.path.exists(settings_path)
if exists:
    with open(settings_path, encoding="utf-8") as fh:
        raw = fh.read()
    try:
        data = json.loads(raw) if raw.strip() else {}
    except ValueError as exc:
        die("%s is not valid JSON (%s); fix it before installing" % (settings_path, exc))
else:
    data = {}
if not isinstance(data, dict):
    die("%s: top level is not a JSON object" % settings_path)
before = json.loads(json.dumps(data))

hooks = data.setdefault("hooks", {})
if not isinstance(hooks, dict):
    die("%s: \"hooks\" is not an object" % settings_path)
stop = hooks.setdefault("Stop", [])
if not isinstance(stop, list):
    die("%s: \"hooks.Stop\" is not an array" % settings_path)

placed = False
emptied = set()   # indexes of groups emptied only by dropping duplicate copies
for i, group in enumerate(stop):
    if not isinstance(group, dict) or not isinstance(group.get("hooks"), list):
        continue
    kept, dropped = [], False
    for h in group["hooks"]:
        if is_ours(h):
            if placed:
                dropped = True    # a duplicate copy of this hook
                continue
            kept.append(dict(hook))
            placed = True
        else:
            kept.append(h)
    group["hooks"] = kept
    if dropped and not kept:
        emptied.add(i)
hooks["Stop"] = [g for i, g in enumerate(stop) if i not in emptied]
if not placed:
    hooks["Stop"].append({"hooks": [dict(hook)]})

changed = data != before
text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"

if mode == "print":
    sys.stdout.write(text)
    sys.exit(0)
if mode == "check":
    print("%s: %s" % (settings_path, "needs update" if changed else "current"))
    sys.exit(1 if changed else 0)
if not changed:
    print("%s: already current; nothing written" % settings_path)
    sys.exit(0)

target_dir = os.path.dirname(os.path.abspath(settings_path))
os.makedirs(target_dir, exist_ok=True)
file_mode = 0o600
if exists:
    file_mode = os.stat(settings_path).st_mode & 0o777
    backup = "%s.bak-%s" % (settings_path, datetime.datetime.now().strftime("%Y%m%d-%H%M%S"))
    shutil.copy2(settings_path, backup)
    print("backup: %s" % backup)
fd, tmp = tempfile.mkstemp(prefix=".settings.", suffix=".json", dir=target_dir)
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write(text)
    os.chmod(tmp, file_mode)
    json.loads(open(tmp, encoding="utf-8").read())
    os.replace(tmp, settings_path)
except BaseException:
    if os.path.exists(tmp):
        os.unlink(tmp)
    raise
print("%s: closing-sections Stop hook %s" % (settings_path, "replaced in place" if placed else "added"))
PY
}
main "$@"; exit $?
