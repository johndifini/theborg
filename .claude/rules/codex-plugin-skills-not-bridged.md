---
name: codex-plugin-skills-not-bridged
description: "When promising a plugin-backed capability (such as /last30days) from Codex: third-party Claude Code plugins are NOT bridged to Codex by sync-codex-rule-skills.sh or the command bridge; check codex plugin list and ~/.codex/skills/ first, and prefer a native Codex plugin over a hand-copy that drifts silently."
---
# A Claude Code plugin is not available to Codex

The Borg bridges exactly two things to Codex: `.claude/rules/*.md` via
`.bin/sync-codex-rule-skills.sh`, and `.claude/commands/*.md` via the command
bridge, whose output is tracked in `~/.codex/skills/.theborg-managed-skills.tsv`.
**Neither covers third-party Claude Code plugins.** A plugin under
`~/.claude/plugins/` is invisible to Codex.

So a workflow that works in Claude Code degrades quietly in Codex. On
2026-09-15 a Codex run of `mrs-beast/ai-week-image-prompt` had no
`/last30days`, researched the week from the web alone, and shipped a
"Tooling health" caveat on the deliverable. The same job under Claude Code
had the tool.

Before promising a plugin-backed capability from Codex, check it is there:

    comm -12 <(comm -23 <(command ls ~/.codex/skills | sort) \
                        <(cut -f1 ~/.codex/skills/.theborg-managed-skills.tsv | sort)) \
             <(find ~/.claude/plugins/cache -path '*/skills/*/SKILL.md' \
                 | awk -F/ '{print $(NF-1)}' | sort -u)

The inner `comm` lists skills in the directory but absent from the TSV. That
set also holds Codex-native skills, such as `artifact-template-*` (each ships
its own `agents/` directory), which are not copies of anything. The outer
`comm` keeps only names that also exist as a skill in the Claude plugin cache.
Each name it prints is a **hand-copied plugin**, not a bridged artifact —
nothing re-syncs it, so it goes stale the next time the Claude plugin updates
and nothing reports that. None is left: on 2026-11-26 `last30days` moved
from a hand-copy (v3.31.0) to its native Codex plugin
(`codex plugin marketplace add mvanhorn/last30days-skill`, then
`codex plugin add last30days@last30days-skill`), and the check prints
nothing. The weekly `c4po-cli-update` job reports when either copy falls
behind the latest release; it never updates one, because a new release
needs `/vet-skill` first.

Before hand-copying, run `codex plugin list`. Codex has its own plugin
marketplaces (`codex plugin add|list|marketplace`, codex-cli 0.166.0 and
later), and a native Codex build of the plugin, if one exists there, stays
maintained where a copy does not.

When you do copy one, take it from the versioned plugin **cache**
(`~/.claude/plugins/cache/<plugin>/`), not the marketplace checkout, which can
be behind (observed 2026-09-15). Then verify with one live query rather than
assuming the copy loaded.

A scheduled job that depends on a plugin-backed tool must report the tool as
missing when it is, the way the 2026-09-15 run did. A quiet fallback to a
weaker source reads as a normal week.
