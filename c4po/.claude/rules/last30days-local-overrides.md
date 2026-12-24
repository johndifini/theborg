---
name: last30days-local-overrides
description: "When vetting, updating or debugging last30days: three local overrides are deliberate. Keep LAST30DAYS_ENGINE=python (env only), run live checks with LAST30DAYS_ALLOW_ENGINE_PLAN=1, and leave LAST30DAYS_YT_PLAYER_CLIENT empty unless YouTube bot-gates."
---
# last30days runs with three local overrides

Set on 2026-12-13 when 4.10.0 was vetted and installed:

- `LAST30DAYS_ENGINE=python` in `~/.zshenv` and under
  `[shell_environment_policy.set]` in `~/.codex/config.toml`. Without it,
  4.10+ downloads `last30days-core` to `~/.local/share/last30days/bin/` on
  the first live run and executes it, checked only against a checksum from
  the same release. last30days reads this from the environment only;
  `~/.config/last30days/.env` does not work. On every new release, confirm
  `rust_accel.py` still honors the variable, and that
  `~/.local/share/last30days` does not exist after the live check.
- A live check run from an agent session stops at "LAW 7: no --plan passed".
  Prefix it with `LAST30DAYS_ALLOW_ENGINE_PLAN=1`, or pass `--plan`.
- `LAST30DAYS_YT_PLAYER_CLIENT=` (empty) in `~/.config/last30days/.env`.
  last30days defaults yt-dlp to the `android` client, which returned no
  formats under yt-dlp 2026.12.6 ("Requested format is not available" on
  every video); its "update yt-dlp" hint was wrong. Emptying it reverts to
  yt-dlp's own default client, so it is not the client rotation
  `podcast-video-transcripts` forbids. If YouTube starts bot-gating,
  re-test `android` before changing anything else.
