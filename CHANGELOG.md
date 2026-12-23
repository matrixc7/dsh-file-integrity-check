# Changelog

All notable changes to this project are documented here.

## 1.4.1 — 2026-12-23

### Changed

- Split and rewrote documentation into Chinese-default `README.md` and English `README.en.md` with symmetric sections, cross-language links, full `v1.3.0`–`v1.4.0` feature alignment, complete 7-parameter CLI documentation, single-backup tolerance details, and upstream attribution; included `README.en.md` in `package.json` `files`.
- Updated `package.json` `homepage`, `repository.url`, and `bugs.url` to `matrixc7/dsh-file-integrity-check` while preserving `author` (`Dofang-C`) and `LICENSE`.

### Fixed

- Updated `icon.svg` from `stroke="currentColor"` to an explicit bright blue shield (`#3b82f6` stroke with `0.18` fill opacity) so the plugin icon remains clearly visible on dark DSH themes when loaded via standalone `<img>` tags, while keeping the inline sidebar `PanelIcon` theme-adaptive.

### Removed

- Removed obsolete upstream catalog submission files under `marketplace/` (`Dofang-C__dsh-file-integrity-check.yml` and `SUBMIT.md`).

## 1.4.0 — 2026-12-23

### Breaking Changes

- Renamed the package from `@local/dsh-file-integrity-check` to `dsh-file-integrity-check` across `package.json`, `cordis.patch.yml`, and `client.js` (matching `index.js`). Existing installations under `@local/dsh-file-integrity-check` cannot be updated in place because DSH validates package identity and both versions share loader entry ID `dsh-file-integrity-check`; uninstall `@local/dsh-file-integrity-check`, install `dsh-file-integrity-check`, and restart DSH. Rollback records, UI selection state, and the HTTP route keep their previous fixed values and are preserved.

### Fixed

- Generated `Invoke-Engine` temporary output/error/wrapper paths directly inside the test sandbox using GUIDs in `tests/DshWorkspaceAcl.Tests.ps1`, eliminating leftover zero-byte `.tmp` files in `%TEMP%` from `-DropPrivileges` runs.
- Corrected `README.md` descriptions of `-Action fix` to reflect that omitting `-Apply` exits with an error rather than running a dry-run scan (use `-Action scan` for read-only previews).

## 1.3.1 — 2026-12-21

### Fixed

- Count a workspace root as `restored` in `Invoke-Rollback` only after all required steps for that root (DACL restore and, when applicable, Low label restore) succeed, and surface `result.failed` path/reason details in `client.js` when rollback fails.
- Skip `Get-DefaultRoots` fixed-drive enumeration for `records`, `rollback`, and `delete-record` actions (only enumerate default roots for `scan`/`fix`/`verify` when no `-Path`/`-Roots` is supplied).
- Clear stale per-workspace errors in `client.js` when a subsequent scan-all response succeeds for those workspace paths.

### Changed

- Deduplicated verify status boolean and error count evaluation in `client.js` `Detail`.

## 1.3.0 — 2026-12-21

### Added

- Per-workspace failure detail lists (`changes.failed` with elevation guidance on access denied) and unreadable directory error lists (`root.errors`) in `client.js`.
- Pagination (`200` items per page with incremental load and expand-all) for long hit lists, responsive single-column layout (`<= 760px`), and full date/time formatting for rollback records.
- Non-`win32` fast-fail (`400`), non-object JSON validation (`400`), PowerShell subprocess timeouts (`30s` light / `300s` default), and single-host write mutex (`409`) in `index.js`.
- Root direct-file `Low` integrity cleanup during `fix` (one top-level layer without changing default directory-only scans).
- Isolated zero-dependency automated tests (`tests/index.test.mjs`, `tests/client.test.mjs`, and Windows PowerShell 5.1/7 `%TEMP%` sandbox suite `tests/DshWorkspaceAcl.Tests.ps1`).

### Changed

- Adapted `client.js` styling to DSH light/dark theme variables (`--dsw-alias-*`) and replaced `direction: rtl` path truncation with LTR middle ellipsis.
- Removed hardcoded machine name references from `client.js` and `README.md`.
- Updated rollback record replacement to stage and rename the previous record directory via `Directory.Move` before swapping in the new record, keeping the prior record and temporary backup intact on replacement failure.

### Fixed

- Isolated `pendingFix`, `pendingDelete`, and error states per normalized workspace path in `client.js`, removed dead `fix` state, cleared stale fix summaries after rollback, and prevented empty fix cards on no-op fixes.
- Unified explicit non-inherited `S-1-4-*` Allow ACE and strict pure `Everyone:(DENY)(DC)` predicates across scan, fix, and verify while reporting inherited `S-1-4-*` counts separately without blocking verification.
- Fixed `AclEngine.Inspect` fallback so succeeding split DACL/label queries no longer drop hits with stale combined-query errors.
- Fixed `Set-Label` temporary grant fallback to use `:(F)` on files, skip temporary grants when ACL reading fails or an explicit current-user ACE already exists, and report revoke failures.
- Fixed `Backup-Root` to omit `/T` so ACL backups do not traverse skipped junctions, failed closed when both `.acl` and `sddl` backups fail, and fixed `Invoke-Rollback` `icacls /restore` to pass the parent directory and fail closed when backup payloads are missing.
- Propagated unreadable directory `errors` into `ok` status across `scan`, `verify`, `fix`, text output, and the UI, and deferred rollback record publication until after verification so failed zero-change retries preserve prior records.
- Hardened PowerShell 5.1 `icacls` error/codepage handling, unique temporary backup directory names, and custom `-BackupDir` cleanup safety.

## 1.2.0 — 2026-10-31

### Added

- One rollback record per managed workspace, stored under
  `%LOCALAPPDATA%\dsh-lowlabel-fix\rollback\<path-key>\`.
- `records` and `delete-record` engine actions.
- Rollback by workspace path, even if the workspace folder was removed.
- `可回滚` badge and a detail panel with `回滚到上次状态` and `删除记录`.
- A rollback record is replaced on the next successful fix; a no-op fix does
  not create one.

### Changed

- Fix now returns the rollback record list and no longer keeps timestamped
  `backup-*` directories.
- Route moved to `/api/dsh-file-integrity-check/v2`.
- White UI theme, workspace-mapped cards, and scan-all root counting.

### Fixed

- `扫描全部工作区` now passes all roots as one pipe-separated `-Roots` value,
  so every workspace is scanned.
- Deleting a record removes the record directory and empty parent directories.

## 1.1.0 — 2026-10-31

### Added

- Standalone `scan`, `fix`, `verify`, and `rollback` engine actions.
- Multi-root scan-all support from the plugin page.
- Windows PowerShell 5.1 / PowerShell 7 compatibility, including long paths
  and UTF-8 BOM-safe Chinese output.

### Changed

- Renamed the plugin to `dsh-file-integrity-check`.
- Restored the Medium integrity label at the workspace root with an inheritable
  `(OI)(CI)M` label.

## 1.0.0 — 2026-10-31

- Initial local release: scan and repair Low integrity labels and
  non-inherited `S-1-4-*` sandbox ACEs in DSH workspaces.
- Read-only scan by default; `-Apply` is required to modify ACLs.
