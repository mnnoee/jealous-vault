# Changelog

English · [Русский](CHANGELOG.ru.md)

All notable changes to JealousVault are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html). The compatibility contract is in [STABILITY.md](STABILITY.md).

## [Unreleased]

### Changed

- restic 0.20.x is a tested and supported series; `doctor` no longer warns about it. The supported-series message is now derived from the same list, so it cannot drift.

### Added

- `config schema_version` and `jealous-vault config migrate`: the config format is now versioned. `config migrate` upgrades an older config file one schema version at a time (comments and formatting preserved, validated before writing, `--dry-run` supported), so binary upgrades no longer require hand-editing `config.toml` from the changelog. Old configs without the key keep loading as version 1; `jealous-vault init` stamps it into new configs.

- `build/install.sh`: a generic installer for any Linux distribution. It downloads the release binary for the machine architecture from GitHub, verifies the SHA256 checksum and the SSH release signature and installs to `/usr/local/bin` (or `--prefix`); nothing is installed unless both checks pass. One command replaces the eight manual commands from docs/install.md on non-deb systems.

### Added

- `build/e2e-test.sh` and a new `integration` CI job: the golden path (init, doctor, backup, snapshots, restore with content compare, check, files drill) now runs against pinned real restic binaries (0.19.1 and 0.20.0, checksum-verified) on every push and pull request, instead of only the fake restic used by unit tests.

## [0.1.2] - 2026-11-22

### Added

- `jealous-vault drill` with levels `files`, `service`, `db` and `full`: restores into a scratch directory, optionally checks a service and a scratch database, writes a structured JSON/human report, records `kind: drill` in history and sends alerts.
- `[drill]` configuration with `enabled = false` by default. Scheduled drills are opt-in; when enabled, `install` creates a systemd timer, cron entry or OpenRC weekly job.
- `docs/DRILL.md` and `docs/ru/DRILL.md`, plus PostgreSQL/MySQL scratch database recipes in `docs/restore.md`. `status` now shows `last drill`.
- State format additions: `last_drill`, `level` and `details` on drill runs.
- `[logging] show_sensitive = false` hides hook/dump/restic output by default; setting it to `true` prints that output in verbose logs.
- `repository.sftp_accept_new_host_key = true` opts into trust-on-first-use for SFTP; the default is fail-closed with `known_hosts`.
- Drill restores pass `--retry-lock 30m`, so a lock from another host is waited out.

### Changed

- `restore`, `drill` and `test-restore` require restic `>= 0.18`; newer restic series still warn in `doctor` for backup and check.
- SFTP without `known_hosts` now fails closed instead of silently trusting the first host key.
- `notify.email.mode = "local"` honors a configured `host`/`port`; the localhost defaults apply only when they are unset.

### Fixed

- `restore` now says "system directory" instead of "over /" when a whole-snapshot restore needs confirmation. Docs add `--yes` for targets under `/srv`, `/home`, `/var`, `/opt` and other system directories.
- Test emails and `Message-ID` use the agent host (`host` or the machine hostname) instead of a hardcoded name; `mode = "local"` honors a configured `host`/`port`.

### Security

- Restore and drill targets are resolved through symlinks before the dangerous-target check; `--include` no longer bypasses `--yes`, and `restore-vm` has the same confirmation gate.
- `recovery-kit --force`, state/history and audit files use `O_NOFOLLOW` and reject symlinks.
- Repository URLs are passed to `restic copy` through the environment, and restic stderr is redacted.
- Hook commands and hook/drill/dump output no longer reach alerts or the audit journal; child processes run with a sanitized environment and a killable process group.
- Webhooks and pings do not follow redirects.
- SFTP fails closed when `known_hosts` is missing; `sftp_accept_new_host_key = true` is required for trust-on-first-use.
- The MySQL password lives in a private temporary directory; dump directories, schedules and unit paths reject `..` and control characters.
- Secret files reject symlinks and parent directories writable by other users; restore requires restic `>= 0.18`; audit attribution prefers `/proc/self/loginuid`.
- Sensitive hook/dump/restic output is hidden by default with a notice; `[logging] show_sensitive = true` prints it in verbose logs.
- Manual restore rejects group/world-writable targets. Webhooks may use `http://` behind a TLS-terminating reverse proxy; redirects are not followed.

## [0.1.1] - 2026-11-20

### Added

- `jealous-vault export-restic-env` (alias `print-restic-command`): prints the configured `RESTIC_*` variables (repository, password file, cache) and a ready backup, retention and restore command for the current job. It uses the same environment and argument builders as the agent, prints the repository URL as-is and paths to secret files rather than their contents, and does not need restic installed.
- Debian/Ubuntu `.deb` packages for `amd64` and `arm64`, built by `build/deb.sh`. The package suggests restic instead of depending on it, and does not create configs or enable timers.
- Fuzz tests for the TOML config parser and the state/history readers.
- `doctor` checks state/history format versions and systemd timers that are installed but disabled. An unknown `backup.profile` is reported as a config error before `doctor` starts.
- `VERSION` file used by `build/deb.sh` and release tooling.
- `STABILITY.md` and `STABILITY.ru.md`: the public API, deprecation policy and breaking-change rules.
- `MAINTAINERS.md` and `MAINTAINERS.ru.md`: maintainer model, response targets and bus factor.
- `CONTRIBUTING.md` and `CONTRIBUTING.ru.md`: DCO, checks and review expectations.
- `ECOSYSTEM.md` and `ECOSYSTEM.ru.md`: the public product, independent plugins, commercial extensions and trademark rules.
- `CLA.md` and `CLA.ru.md`: a separate contributor licence agreement for code accepted into a commercial extension. It does not apply to ordinary pull requests.
- `docs/mvp.md` and `docs/ru/mvp.md`: MVP definition, the public product boundary and the additive commercial offer.
- `docs/adr/`: five architecture decision records in English and Russian covering TOML, separate state, the no-daemon design, `tick` mode and the public-product-plus-extensions model.
- `CHANGELOG.ru.md`: Russian changelog.
- A "Start here" navigation block at the top of both READMEs.

### Changed

- State and history files now carry format version `1`. Files written by 0.1.0 have no version field; they stay readable and are rewritten on the next save.
- `backup.one_file_system` now defaults to `true` when the key is omitted, matching the documentation and the config generated by `init`.
- The Forgejo release workflow triggers on version tags without a `v` prefix and attaches the two `.deb` packages to the release; `SHA256SUMS` covers them.
- Contributions to the public repository are accepted under Apache-2.0 with a DCO sign-off only. They do not grant additional proprietary or relicensing rights.
- The product model is documented as a complete Apache-2.0 public product with separate, additive commercial extensions and support. There is no open-core feature gating.
- Third-party plugins may use their own licences, including GPL-3.0; their authors retain ownership.

## [0.1.0] - 2026-11-19

First public beta.

### Added

- `init`, `install` and `uninstall` with systemd services and timers, OpenRC, cron, runit and a portable `tick` mode.
- restic repositories over S3, SFTP, local paths and REST, with encryption keys kept outside the repository.
- Backups with host, VM-dumps and custom profiles, excludes, tags, hooks, retries, transfer limits, compression and a total timeout.
- Consistent PostgreSQL and MariaDB/MySQL dumps before the backup, with retention for dump directories.
- Retention with `keep_last`, `keep_daily`, `keep_weekly`, `keep_monthly`, `keep_within`, `keep_tag` and optional `prune`.
- Integrity and recovery checks: `check`, `test-restore`/`verify`, `freshness`, `doctor`, `status` and `history`.
- Restore of files and directories, including database dump files, with named recipes, overwrite modes and verification; database import remains the documented `pg_restore`/`mariadb` step.
- `mount` for read-only snapshot access through FUSE.
- Partial Proxmox support: `vzdump` for VMs and containers and `restore-vm` through `qmrestore` or `pct restore`.
- Alerts over Telegram (including forum topics), email through a local MTA or SMTP, JSON webhooks and healthchecks.io-style pings, with per-class deduplication.
- Multiple independent jobs per host, each with its own config, repository, password, state, cache, lock and units.
- Audit journal of critical actions with the invoking user, SSH origin and sudo context.
- Repository operations: `init`, `unlock`, `stats`, `diff`, `delete`, `copy` to a second repository, password rotation and key management.
- Recovery kit for offline access to the repository password and restic environment.
- Signed release assets: `linux/amd64` and `linux/arm64` binaries, `THIRD-PARTY-LICENSES.md`, `SHA256SUMS` and `SHA256SUMS.sig`.
- English and Russian documentation for install, configuration, operations, restore, platforms and troubleshooting.

### Security

- Config, password, environment and SSH key files are `0600`; `/etc/jealous-vault` is excluded from backups by default.
- Unknown config keys are rejected instead of silently ignored.
- Lock files refuse symlinks and use `flock` for exclusion.
- Restores into system directories require explicit confirmation.
- Proxmox dump archives are owner-only.
- Alert endpoints and credentials are redacted from errors and logs.
- The MySQL password is passed through a temporary `--defaults-extra-file`, and `HOME` is isolated so `~/.my.cnf` cannot override it.
- Release checksums are signed with an SSH Ed25519 key and verified with `build/allowed_signers`.

### Known limitations

- PostgreSQL and MariaDB are tested at 20 million rows and about 20 GiB, not at hundreds of GiB.
- Proxmox clusters, Windows VMs and very large `vzdump` archives are not fully tested.
- NixOS works with manual setup; no package or module is provided.
- Termux is manual and depends on runsv/runit or JobScheduler.
- `copy` between two S3 providers with different credentials may need a local source or an rclone mirror.
