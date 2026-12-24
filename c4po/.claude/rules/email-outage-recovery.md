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
- After a test send succeeds, re-send only the latest failure per job.
  Model jobs leave the body under `tmp/` (find it by date and job name); the
  model-less senders (resume-harvest scan, one-shot reminders, cli-update)
  keep none, so re-run them. Append "(re-sent)" to the subject.
- Then grep the git-ignored state files for an undelivered flag (`emailed`,
  `email_delivered`) and set it true. Also look for a job whose state was never
  written because its send failed: the December 2026 assumptions audit left its
  report in `tmp/` and its state file still named the November run.
- ai-sleeve writes `last-rebalance.json` only after its email goes out, so a
  recovered month still needs a financial-mgr-warrenbotfett session to record
  the baseline; say so.
- `notify-failures.log` records failures only. A re-send's success is its
  exit 0, so report it then; a later session cannot see it in the log.
