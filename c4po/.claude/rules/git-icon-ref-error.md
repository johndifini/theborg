---
name: git-icon-ref-error
description: "When git fails with 'bad object refs/...Icon?': it is a Google Drive Icon placeholder inside .git, and the 15-minute c4po-git-icon-sweep job already removes them. Don't propose a new job."
---
# `bad object refs/...Icon?` is a Drive placeholder, not corruption

Drive's mirror drops empty `Icon\r` files into `.git/`. One under `refs/`
reads as a branch, and `git fetch` fails with
`fatal: bad object refs/<...>/Icon?`. `.gitignore` does not apply inside
`.git/`.

`com.theborg.c4po-git-icon-sweep` (`.bin/sweep-git-icon-files.sh`) already
deletes them every 15 minutes and logs refs hits by path. Do not propose a
new job. If a fetch is blocked now, delete only that file after checking it
is empty (`[ ! -s "$f" ] && rm -- "$f"`) and re-run the fetch. On
2026-11-26 a session spent four user turns proposing the job that already
existed.
