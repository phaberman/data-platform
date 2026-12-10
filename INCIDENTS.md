# Incident log

Production incidents, near misses and problems found while hardening this
self-hosted data platform (Dagster + dlt + dbt + Postgres on one VPS). The
weather pipeline has been in production since 2026-12-06. Newest first.

**Types:** *Production* — happened on the running system. *Near miss* — could
have caused harm but didn't. *Hardening* — found while hardening, before it
caused a problem.

Each entry: what happened, impact, how it was caught, root cause, fix, follow-up.

---

## 2026-12-10 — First automatic security reboot (worked as designed)

**Type:** Production, no impact

- **What happened:** unattended-upgrades installed a kernel security update on
  2026-12-09 at 06:07 UTC. Because it needs a reboot, the server restarted itself
  in the configured window, 2026-12-10 at 02:00 UTC.
- **Impact:** none. The reboot happened outside every scheduled job, all
  containers (`restart: unless-stopped`) came back on their own, and that day's
  nightly weather run and warehouse backup both succeeded.
- **How caught:** the new kernel version in the SSH login banner; confirmed with
  `uptime -s`, `/var/log/dpkg.log` and `docker compose ps`.
- **Root cause:** none. This was the first real use of the automatic-reboot
  setting added on 2026-12-08.
- **Fix:** none needed.
- **Follow-up:** a reboot that left a container down would currently only show up
  as a missing healthchecks.io ping after the next job. Consider a direct check of
  container state after boot.

## 2026-12-09 — R2 API keys written to a temp file by debug logging

**Type:** Near miss

- **What happened:** while diagnosing an upload error, `rclone --dump headers`
  switched on debug logging, which prints every configured value, including the
  R2 access key and secret. The output was saved to a file in `/tmp`.
- **Impact:** none known. The file was never displayed or shared, and the server
  has a single user.
- **How caught:** a check run before viewing any debug output (grep the file for
  the key values; it must find nothing) found them.
- **Root cause:** rclone's debug level logs configuration values in plain text,
  and `--dump` implies debug level.
- **Fix:** deleted the file. On 2026-12-10 the R2 token was rotated: a new token
  was created, `.env` updated, a backup run tested the new keys, and the old token
  was deleted and confirmed rejected.
- **Follow-up:** never run rclone with `-v`, `-vv` or `--dump` in scripts or logs
  (noted in the backup script's header). When debugging, mask output in the pipe
  before it reaches disk.

## 2026-12-09 — rclone reported failed uploads to R2 that had succeeded

**Type:** Hardening

- **What happened:** rclone 1.60.1 reported each upload to Cloudflare R2 as failed
  (`501 Not Implemented`), then "succeeded" on retry.
- **Impact:** none (found before the backup went live). Left alone, every backup
  would have logged an error, which could hide real failures.
- **How caught:** the first test upload.
- **Root cause:** after the upload, rclone 1.60 reads the object back with a
  versioned `HEAD` request, which R2 doesn't implement. The upload itself worked.
- **Fix:** `no_head = true` on the rclone remote. Integrity is still covered: the
  upload sends `Content-MD5`, the test upload's MD5 was compared, and the restore
  test downloads the dump and compares it again.
- **Follow-up:** none.

## 2026-12-09 — Two `.env` lines merged while adding new keys

**Type:** Near miss

- **What happened:** an edit in nano joined the Postgres superuser password line
  onto the end of another variable's line.
- **Impact:** none. Postgres only reads that value when it starts with an empty
  data directory, and nothing restarted in between.
- **How caught:** listing the variable names (`cut -d= -f1 .env`) showed one missing.
- **Root cause:** hand-editing a secrets file over a slow SSH connection.
- **Fix:** split the line again and checked the value against the running
  container without printing it.
- **Follow-up:** after every `.env` edit, a per-line check that each line has
  exactly one `=` (prints names only). Later key changes used `sed` replacement
  instead of hand edits.

## 2026-12-06 and 2026-12-08 — New secret saved to a stray, world-readable `~/.env`

**Type:** Near miss (twice)

- **What happened:** `nano .env` was run from the home folder instead of the
  project folder. That created a new `~/.env` with default permissions
  (`-rw-rw-r--`) holding a new secret.
- **Impact:** none. Single-user server, and the file existed only for minutes.
- **How caught:** the new variable didn't reach the services; `ls` showed the
  stray file.
- **Root cause:** a relative path run from the wrong working directory.
- **Fix:** appended the value to the real `.env` (`600`) and deleted the stray file.
- **Follow-up:** always `cd ~/data-platform && nano .env`; after any edit,
  `ls -l .env ~/.env` (the second must not exist).

## 2026-12-07 — Unpinned requirements had installed a dbt beta and an unrequested plugin

**Type:** Hardening

- **What happened:** `requirements.txt` had no exact versions. pip had installed
  dbt-core 1.13.0b1, a pre-release, and with it the `dbt-state` plugin, which
  nobody had chosen.
- **Impact:** none observed. But the beta was outside dagster-dbt's supported
  range, and production was running unreviewed code.
- **How caught:** while pinning versions (`pip freeze`, `pip show`).
- **Root cause:** dbt-postgres declares `dbt-core>=1.8.0rc1,<2.0`. Because that
  range names a pre-release, pip also considers pre-releases, so it picked the
  highest one below 2.0: the beta.
- **Fix:** pinned all 9 direct packages with `==` (including stable
  `dbt-core==1.12.8`) and the base image tag; tested a clean resolve in a
  throwaway container; tagged the old image for rollback; rebuilt right after a
  successful nightly run (`f512b4e`). The clean build has 133 packages instead of
  144, with no `dbt-state`.
- **Follow-up:** upgrade on purpose: change a version, rebuild, run the job by
  hand, well away from the nightly run.

## 2026-12-06 — `dbt parse` ran about once a minute

**Type:** Production

- **What happened:** after dbt was connected to Dagster, the dbt manifest was
  regenerated with `dbt parse` roughly every 60 seconds, all day.
- **Impact:** wasted CPU and noisy logs; no failed runs.
- **How caught:** reading the Dagster daemon logs.
- **Root cause:** the code location runs `dbt parse` when it loads, and the
  Dagster daemon reloads code locations every 60 seconds.
- **Fix:** parse only when a dbt file is newer than the manifest (`ada243f`).
- **Follow-up:** after a dbt version change (which touches no dbt files), run
  `dbt parse` by hand once.
