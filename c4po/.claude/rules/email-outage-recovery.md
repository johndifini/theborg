---
name: email-outage-recovery
description: "When notify-email.sh fails with curl (67) Login denied, or email has just come back after an outage: diagnose without the secrets file, have the user rotate the App Password, then re-send each job's latest lost report and fix each job's delivered flag."
---
# Gmail "Login denied" and the recovery after it

- Exit 67 / `curl: (67) Login denied` means Gmail rejected the stored App
  Password. Do not open, stat or parse `~/.borg-secrets/.env`; confirm with one
  test send through `.bin/notify-email.sh`. Onset: `grep -m1 'exit 67'
  tmp/notify-failures.log`. Only the user can make a new App Password and
  replace its line in the secrets file, with a no-echo `read -rs` in their
  own terminal.
- After a test send succeeds, re-send only the latest failure per job. Each
  failed send is kept in `tmp/notify-failed/` as `<ts>-<task>.md` (the body)
  and `.meta` (agent, subject, resume command) for 90 days; list them with
  `grep '^subject=' tmp/notify-failed/*.meta`. From the workspace root:

  ```sh
  f=tmp/notify-failed/<ts>-<task>
  m() { sed -n "s/^$1=//p" "$f.meta"; }
  env -u CODEX_THREAD_ID -u BORG_SESSION_ID BORG_RESUME_CMD="$(m resume)" \
    .bin/notify-email.sh "$(m agent)" "$(m subject) (re-sent)" < "$f.md"
  ```

  The `env` part restores the original session's resume footer in place of
  this session's. Failures before 2026-12-30 have no copy there: model jobs
  left the body under `tmp/`, and model-less senders must be re-run.
- Then grep the git-ignored state files for an undelivered flag (`emailed`,
  `email_delivered`) and set it true. Also look for a job whose state was never
  written because its send failed: the December 2026 assumptions audit left its
  report in `tmp/` and its state file still named the November run.
- ai-sleeve writes `last-rebalance.json` only after its email goes out, so a
  recovered month still needs a financial-mgr-warrenbotfett session to record
  the baseline; say so.
- `notify-failures.log` records failures only. A re-send's success is its
  exit 0, so report it then; a later session cannot see it in the log.
