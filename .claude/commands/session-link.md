---
description: Print a claude:// deep link to the current Claude Desktop session
model: sonnet
effort: low
---

Give the user a link that reopens this session in the Claude Desktop app.
Claude Code's command metadata selects Sonnet at low effort; a harness that does
not support that metadata should use its current model.

Run exactly one Bash command:

```sh
printf '%s\n' "${CLAUDE_CODE_HOST_SESSION_ID:-}"
```

- If it prints an ID starting with `local_`, reply with only the link, in a
  `text` code block so it copies in one action:

  ```text
  claude://claude.ai/epitaxy/<that ID>
  ```

- If it prints nothing, this is not a Claude Desktop session (the CLI, Codex,
  or a headless run): say in one line that no Desktop session link exists here.
  Do not substitute `CLAUDE_CODE_SESSION_ID` or any other ID.

No other tools, no recap, no suggested next prompt.
