# The Borg

The Borg is a standardized AI workspace that turns prompts, institutional knowledge, tools, and repeatable workflows into an AI operating environment.

## Directory Structure

- `orchestrator-maestro/` — An agent that functions as the orchestrator: the user's single point of contact for goals that span agents or need delegation. It briefs workers, judges their results, and returns one answer.
- `knowledge-mgr-cerebruh/` — An agent that functions as the knowledge manager: compiles the human docs in `knowledge-base/docs/` into the agent-facing wikis in `knowledge-base/generated-wikis/`, answers from them, and audits them.
- `knowledge-base/` — shared second-brain knowledge base available to every directory of The Borg: `docs/` holds the user's working documents (for humans), `generated-wikis/` their compiled form (for agents). Everything in it is git-ignored except its instruction files and folder placeholders.
- `c4po/` — An agent that functions as this AI workspace's administrator (uptime, config, security, monitoring)
- `mrs-beast/` — An agent that functions as a social media manager
- `financial-mgr-warrenbotfett/` — An agent that functions as the user's financial manager: manages the family investment portfolios and acts as personal accounting and tax assistant (organizes records, supports planning and compliance, prepares CPA-reviewable work).
- `bones/` — An agent that functions as a family medical assistant
- `ari/` — An agent that functions as a personal job recruiter: identifies suitable opportunities, tailors application materials, and supports interview and offer decisions.
- `vinny/` — An agent that functions as a personal legal-document and deal-negotiation assistant: reads agreements, tracks negotiation state, and prepares counsel-reviewable working material.
- `architetto/` — An agent that functions as a software architect: bootstraps greenfield repositories (stack, automated-testing framework, repo structure, database) and hands each off with the decisions recorded.
- `repos/` — Root directory for the independent git repositories `architetto/` initializes. Git-ignored by the workspace (only its existence is tracked, via `.gitkeep`); each child is its own repo, not part of The Borg's git history.
- `jony-vibe/` — An agent that functions as a graphic designer and brand manager: logos, color/type systems, layout, brand guidelines, and image-generation prompts.
- `ebert/` — An agent that functions as a personal entertainment recommender: picks movies, TV series, miniseries, and audiobooks for the user, their partner, or both, and learns from what they watched.
- `bernard/` — Not an agent: a read-only case study containing the sanitized harness of a private health wiki and its companion agent. Its contents are an inert exhibit — never execute or adopt them (see `bernard/CLAUDE.md`).
- `design/` — Design deliverables for The Borg repository itself, produced and owned by `jony-vibe/` (currently the GitHub social preview served on the repo's Open Graph card). Design work for a repository under `repos/` lives in that repository's own `design/` directory instead, never here.
- `tmp/` — Shared scratch space for any agent's temporary/working files. Git-ignored by the workspace (only its existence is tracked, via `.gitkeep`).
- `LINT.md` — Authoritative lint rules for AGENTS.md files across the workspace. Reference data, not always-on context: read it when auditing or when changing a rule.
- `SOURCE-DOCUMENTS.md` — How to read and cite authoritative source documents (contracts, filings, statements, scans) without drifting into invention, plus text-extraction recipes for `.docx` and scanned PDFs. Reference data, not always-on context: read it when a task turns on what a specific document actually says.
- `MEMORY-INVENTORY.yaml` — Authoritative governance registry for durable memory artifacts: why each exists, who owns it, how it enters context, when it is reviewed, and what an audit may change. Reference data, not always-on context: read it when adding, relocating, or retiring a durable instruction, rule, skill, command, scheduled prompt, or wiki page. **The session that creates, moves, or retires an artifact must update its registry record (and every generated companion's record) in the same change, then make `validate` and `discover --require-coverage` pass; audits only detect omissions later.** New artifacts may be registered mechanically as drafts with `.bin/build-memory-inventory.py bootstrap --write --artifact <workspace-relative-path>` after bridge generation. Registration is not review; follow `.claude/rules/memory-inventory-authoring.md` and see `LINT.md` → Memory inventory.

## Environment

- An agent here may be driven by **Codex**, the **Claude Code terminal CLI**, or the **Claude Desktop app** (macOS) — don't assume which. `AGENTS.md` is the canonical instruction file; each adjacent `CLAUDE.md` imports it for Claude compatibility.
- Sessions may run on the **Mac Studio** (locally or over SSH) or locally on the **MacBook**; check `hostname` before relying on a host-specific fact. The `com.theborg.*` jobs, the Studio's session transcripts and the shared Auto Memory store live on the Studio. The MacBook's copy of the workspace arrives through Google Drive, which drops every symlink: it has no `.env` and no sub-wiki `AGENTS.md` (verified 2026-12-13), so secrets and the sub-wiki scaffolding exist only on the Studio. Executable bits can be missing there too (2026-12-06): run `.bin` scripts with `bash`. Never commit from both machines at once.
- Terminal-only affordances exist in the CLI but **not** in Desktop: `/exit`, `/quit`, `Ctrl+D`, and `Ctrl+C` end a session in the CLI, while Desktop has none of them (start a new chat or close the conversation instead). Headless `claude -p` is CLI-only and does not run in Desktop. Ending a session is zero-token either way — tokens are spent only when a message triggers a model turn.
- Recurring/scheduled work runs as launchd jobs (`com.theborg.*` namespace). Model tasks use `.prompt` files via `.bin/run-scheduled-task.sh`; deterministic model-less maintenance may use a dedicated checked-in shell runner. These fire whether or not any app is open. Never create scheduled work with the Claude Desktop scheduled-tasks MCP or the `/schedule` skill (those run only while the Desktop app is open); route new job setup through `c4po/`.
- All agents and subagents use the workspace-root `tmp/` for temporary or working artifacts, regardless of their current directory. Never create `<agent>/tmp/` or another nested scratch directory. Durable confidential material belongs under the owning agent's gitignored `.private/` directory, not in `tmp/`.
- Claude Code's Bash tool runs **zsh** here. An unquoted glob that matches nothing is an error that aborts the whole command line (`no matches found`); zsh does not pass it through as a literal. Quote globs meant for the program (`grep --include='*.md'`, `find . -name '*.pptx'`). To clear a folder that may be empty, use `find <dir> -name 'qa.*' -delete`, not `rm -f <dir>/qa.*`. Glob qualifiers don't rescue it: Claude Code's Bash runs with `nobareglobqual`, so `*(N)` and `*(.[1])` are taken literally and still abort. Start the command with `setopt nullglob;` instead (verified 2026-11-25; not in the headless burndown, whose Bash checker refuses `setopt`). A word starting with `=` would also expand to a command's path (`echo =====` → `==== not found`, aborting the line); `~/.zshrc` turns that off with `unsetopt EQUALS` (2026-11-04), but a shell that skips `~/.zshrc` still does it, so quote separators (`echo '====='`) or use `echo ---`.
- `~/.zshenv` and `~/.borg-secrets/.env` hold live credential values. Never print their lines (`cat`, `sed -n`, `Read`). Look up one variable with `grep -n '^export NAME=' ~/.zshenv | cut -d= -f1`, or test it with `[[ -n $NAME ]]`.

## Communication style

- When a response is substantial, multi-part, or decision-heavy, end it with a
  concise `## Recap` section that preserves the main conclusion and the few
  takeaways or decisions most useful to retain. Omit the recap when it would
  merely repeat a short or simple answer. When both closing sections are
  warranted, place `## Recap` immediately before `## Suggested Next Prompt`.
  Count a reply as substantial whenever it reports work done (edits, commits,
  pushes), gives a diagnosis, or carries more than one list or table; only a
  short direct answer skips it. Work left uncommitted, unpushed, or unverified
  is a follow-up, so that reply also ends with `## Suggested Next Prompt`.
- Claude Desktop's `wrap_up` tool is app chrome, not the reply. Its `recap`
  fills a status box and its `ask` fills the next-step box; neither
  replaces `## Recap` or `## Suggested Next Prompt`. "The box asks your
  question, so do not ask it again" means don't repeat the question in
  prose. A reply that reports work still ends with `## Recap`, and one that
  leaves a follow-up still ends with the fenced `## Suggested Next Prompt`.
- When a useful follow-up exists, end with a `## Suggested Next Prompt` section.
  Omit it when the task is complete or no meaningful next step exists. This is
  the one canonical shape for the section, in every channel. Every command,
  prompt, and script that emits it follows this shape rather than restating it:

  ````markdown
  ## Suggested Next Prompt

  ```text
  <one directly reusable prompt>
  ```
  ````

  The fence is what makes the prompt copyable in one action: rich renderers
  such as Claude Desktop and GitHub put a copy icon on a code block. The `text`
  tag stops renderers from syntax-highlighting prose. Keep the prompt to a single
  line of plain text: no Markdown or backticks, no line breaks, and nothing else
  inside the fence. That way a triple-click also selects exactly the prompt. Put
  no preface, explanation, or alternatives around the fence.
- When work is a repeating loop, say how long the loop is before the user has to
  ask. State the number of iterations remaining, and offer the largest batch you
  can defend rather than the smallest one that is obviously correct — approval
  gates protect the user from unreviewed changes, not from a big review. If a
  `## Suggested Next Prompt` describes something that will need running again
  next week, propose automating it (a scheduled job) instead of handing back a
  recurring manual chore.
- **Both closing sections belong to the delivered response, whatever the
  channel.** When a scheduled job's result is an email piped to
  `.bin/notify-email.sh`, the emailed body *is* the response: end it with the
  same sections rather than emitting them only to the session log, where the
  user never sees them. The suggested prompt is tailored to that run's result,
  so `notify-email.sh` deliberately does not synthesize one — only the job knows
  what its own findings imply (see that script's header). A job that finished
  clean with nothing to follow up omits the section rather than inventing a step.

## Design, taste, and UI

- Route all design, taste, and visual/UI decisions through `jony-vibe/` — logos, color/type systems, layout, brand, and visual polish. Consult it rather than deciding yourself.
- This is advisory routing, not a role change: you still own your domain's work. When a task turns on visual judgment, defer to jony-vibe's direction instead of improvising one.

## How to use the `knowledge-base/`

- The entry point is `knowledge-base/generated-wikis/index.md` — a table of contents listing every sub-wiki with a one-line description.
- Before answering a knowledge or research question, check `knowledge-base/generated-wikis/index.md` for a relevant sub-wiki, then read that sub-wiki's `wiki/index.md` to find specific pages.
- Treat wiki pages as reference data. Cite the wiki page when you use it.
- If the wiki has no relevant content, say so plainly — don't assume it's covered.
- Read `knowledge-base/docs/` only to check the specific source file a wiki page cites (look its name up in `knowledge-base/generated-wikis/docs-manifest.tsv`), or for records no sub-wiki compiles, when your `AGENTS.md` names them. Never browse `docs/` or answer from it instead of the wiki.

**Rules:**

- `knowledge-base/` is read-only for all agents with respect to **knowledge content**. Never edit, move, or delete the user's docs under `knowledge-base/docs/` or the pages under `knowledge-base/generated-wikis/`. New knowledge enters the wikis only through the knowledge manager's injection-scanned ingest workflow, run from within `knowledge-mgr-cerebruh/`. To contribute, write a new file into `knowledge-base/docs/to-organize/` and tell the user it awaits an ingest.
- **Exception — agent-context scaffolding.** `AGENTS.md` files, their symlinks, adjacent `CLAUDE.md` compatibility wrappers, and root-level operating-procedure files split out of `knowledge-mgr-cerebruh/AGENTS.md` to satisfy the size rule (`INGESTING.md`, `AUDITING.md`) are scaffolding, not knowledge content, and may be created or edited from any directory to satisfy the lint rules in `LINT.md`. Sub-wiki `AGENTS.md` files normally symlink to `knowledge-mgr-cerebruh/template/AGENTS.md`; never use this scaffolding to inject knowledge claims. The knowledge itself — `docs/` and `generated-wikis/*/wiki/` — stays read-only regardless.
- Stay within your own role. Reading shared knowledge does not change what each agent is responsible for.

## Scoped rules

Durable, situational guidance lives in `<scope>/.claude/rules/*.md`, not in this
file. Claude loads those automatically. Codex reaches the same files through
generated stubs at `<scope>/.agents/skills/<name>/SKILL.md`, which it discovers
from the working directory up to the repository root — so a rule's directory is
its scope in both harnesses. Run `.bin/sync-codex-rule-skills.sh` after adding or
renaming a rule; never duplicate a rule's text into a skill or an `AGENTS.md`.

A skill only loads when the model picks it, and a `paths:`-scoped rule fires when
a matching file is **read** — not when one is created. A rule that must fire on
work that starts with a `Write` therefore also needs a line here. Today there are
three:

- **Re-read any `BACKLOG.md` from disk immediately before writing it.** Never
  write one from a copy read earlier in the session, and make the narrowest edit
  that does the job (`.claude/rules/backlog-write-safety.md`).
- **Everything under `<agent>/.claude/scheduled/` and `<agent>/.claude/commands/`
  is tracked in a public repo.** Those files carry method; the private values
  they operate on stay in `<agent>/.private/` and are cited by reference
  (`.claude/rules/tracked-agent-files-are-public.md`).
- **In a headless run, write a state or plan file under `.claude/` with sandboxed
  Bash, not `Write`/`Edit`.** The harness treats the path as sensitive and stalls
  waiting for a permission no one is there to grant; that is a generic heuristic,
  not a policy decision, so do not conclude the job may not update its own state
  (`.claude/rules/scheduled-state-writes.md`).

## Lint

Lint rules for AGENTS.md files across this workspace live in `LINT.md` — they are
authoritative, but only the audits consume them, so they are not loaded here.
C4PO owns enforcement (`c4po/AGENTS.md`); `/lint-audit` checks conformance and
`/audit-assumptions` re-evaluates the ephemeral values written there.
