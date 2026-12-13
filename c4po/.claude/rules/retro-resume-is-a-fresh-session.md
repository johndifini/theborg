---
name: retro-resume-is-a-fresh-session
description: "When asked to 'Resume <id>' for the c4po retro: the chat is usually a fresh session, not the headless run. Follow the RESUME phase of c4po-retro.prompt (ask only important decisions) and read only the Unresolved part of the pending file."
---
# "Resume <id>" from the retro email usually opens a fresh session

The user pastes the retro email's prompt into a new Claude Desktop chat.
That does not reattach the headless run: on 2026-11-26 the "resume" chat got
a new session id and had to find the old transcript itself. Such a chat has
neither the digest nor the job's instructions, so:

- Follow the RESUME phase of `c4po/.claude/scheduled/c4po-retro.prompt`:
  ask only about decisions it marks important; decide, apply and record
  the routine ones.
- Read only `## Unresolved` of
  `c4po/.claude/scheduled/state/c4po-retro-pending.md`
  (`awk '/^## Unresolved/{on=1} /^## Addressed/{on=0} on'`); the whole file
  overflowed tool output at 139 KB.
- The digest is the last assistant text in
  `~/.claude/projects/-Users-john-theborg-c4po/<id>.jsonl`.
- Run the resume on the Studio (locally or over SSH): the transcript and the
  pending file live there.
