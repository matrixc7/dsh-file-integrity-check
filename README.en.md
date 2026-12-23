# dsh-file-integrity-check

[中文](./README.md) · **English**

DSH runs restricted Windows workspaces under a Low mandatory integrity label and adds explicit non-inherited `S-1-4-*` sandbox allow ACEs so its restricted token can write there. Because those entries live in the directory's on-disk ACL, they can outlast the session, workspace removal, or a DSH upgrade, causing installers, IDEs, backup tools, or other programs to fail permission checks later.

This plugin provides a controlled cleanup path. It reads the **live DSH workspace list** (never a full disk crawl), scans each workspace read-only, reports exact directories and finding types, repairs only sandbox residue after explicit confirmation, and verifies the result. Each workspace keeps one replaceable ACL rollback record so the last repair can be undone or permanently deleted.

The three directory findings it targets:

- **Low integrity label**: SACL mandatory label (`S-1-16-4096`).
- **Explicit non-inherited `S-1-4-*` sandbox allow ACEs**: entries inherited from an outer parent directory are excluded.
- **Co-located `Everyone:(DENY)(DC)`**: only pure non-inherited `FILE_DELETE_CHILD` deny entries on a directory that already has a Low label or explicit `S-1-4-*` finding; standalone or mixed-mask `Everyone` deny entries are left untouched.

Normal user grants such as explicit Full Control (`(F)`) are never modified. In addition to the DSH sidebar page, the repository ships a standalone PowerShell engine that works without DSH.

## Features

- **Live workspace mapping**: reads DSH's live workspace list with one card per workspace; removing a workspace in DSH removes its card automatically.
- **Read-only scan and confirmed repair**: scan a single workspace or all workspaces at once; UI repairs require confirmation, and standalone CLI `-Action fix` refuses to write unless `-Apply` is passed.
- **Root direct-file Low cleanup**: when repairing a workspace root, also checks and clears `Low` integrity labels on direct child files in the top-level root directory (without recursive file scanning).
- **Inherited `S-1-4-*` separation**: counts inherited `S-1-4-*` entries separately (`inheritedSid`) for visibility without modifying parent directories or blocking verification.
- **Failure details without false passes**: unreadable directories (`root.errors`) and fix or rollback failures (`changes.failed`, `result.failed`) are listed item by item and prevent a clean pass status, with an administrator elevation hint when a fix hits access-denied errors.
- **Theme and responsive layout**: adapts to DSH light and dark theme variables, paginates long hit lists at 200 items per page, and switches to a single-column layout on narrow viewports (`<= 760px`).
- **One replaceable rollback record per workspace**: stages and swaps in a new record after a verified repair, supporting one-click rollback or permanent deletion.
- **Zero third-party dependencies**: built on Windows PowerShell 5.1 / PowerShell 7, inline C# P/Invoke, built-in `icacls.exe`, and Node.js built-in modules, with no build step.

## Install & Upgrade

### Install from GitHub

Add this repository directly through the DSH CLI:

```text
dsh plugin add github:matrixc7/dsh-file-integrity-check
```

Pass `--profile <name>` (for example `--profile desktop`) when targeting a specific profile. Restart DSH after installation so the host route and sidebar entry load.

### Install from local source

Clone this repository or extract a release archive, then install it as a local bundle via DSH `plugin_manager`:

```text
plugin_manager action=install_bundle target="<path-to>\dsh-file-integrity-check"
```

Refresh the DSH web UI after installation to see the shield icon **File Integrity Check** (`文件完整性检查`) in the sidebar. Whenever the Host half (`index.js` or the PowerShell engine) changes, fully quit and reopen DSH rather than only reloading the page.

### Upgrading from v1.3.x or earlier (Breaking Change)

Starting with `v1.4.0`, the package name changed from `@local/dsh-file-integrity-check` to the unscoped `dsh-file-integrity-check`. Because DSH requires the installed package directory key to match `package.json`'s `name` and both versions share loader entry ID `dsh-file-integrity-check`, in-place updates from the legacy package name are rejected and rolled back by dsh-market, and the old and new packages cannot coexist.

To migrate from `v1.3.x` or earlier:

- Uninstall the legacy package `@local/dsh-file-integrity-check` in dsh-market, or run `dsh plugin --profile desktop remove @local/dsh-file-integrity-check`.
- Install `dsh-file-integrity-check` again using the GitHub command above or local `install_bundle`.
- Fully quit and reopen DSH.

Existing rollback records (`%LOCALAPPDATA%\dsh-lowlabel-fix\rollback\`), UI selection state (`dsh.file-integrity-check.selected`), and the HTTP route (`/api/dsh-file-integrity-check/v2`) keep their previous fixed values and do not change with this package rename, so existing data is preserved across reinstallation.

## Using the UI

1. Open **File Integrity Check** (`文件完整性检查`) from the DSH sidebar.
2. Select any live workspace card on the left to inspect its details on the right, or click **Scan All Workspaces** (`扫描全部工作区`) at the top to scan every workspace in one request.
3. **Scan** (`扫描`): runs read-only and displays hit directories, directory totals, skipped counts, and unreadable directory errors (`root.errors`). Lists longer than 200 hits load in pages of 200 with controls to load more or expand all.
4. **Fix** (`修复`): shows a per-workspace confirmation bar; after confirmation, backs up the ACL, removes sandbox residue, restores Medium integrity on directories and top-level root files, and runs verification automatically.
5. **Verify** (`校验`): rescans deeply and reports remaining `Low` labels, explicit `S-1-4-*` ACEs, and unreadable errors. Inherited `S-1-4-*` entries are surfaced as an informational note and do not block a passing verification.
6. **Rollback and record deletion**: after a verified fix, the card shows a **Rollback Available** (`可回滚`) badge; the detail panel shows the record timestamp and path with **Roll Back to Previous State** (`回滚到上次状态`) and **Delete Record** (`删除记录`, with confirmation). Any fix or rollback failures (`changes.failed` / `result.failed`) list exact paths and messages, with an elevation hint when a fix encounters access denied.

## Standalone CLI

`scripts/DshWorkspaceAcl.ps1` runs independently in Windows PowerShell 5.1 or PowerShell 7 without DSH.

### Parameters

| Parameter | Type | Default | Description |
| --- | --- | --- | --- |
| `-Action` | String | `scan` | Operation to run: `scan`, `fix`, `verify`, `rollback`, `records`, or `delete-record`. |
| `-Path` | String | None | Single target workspace path; enables deep scanning for `scan`/`fix`/`verify`, and selects the workspace record for `rollback`/`delete-record`. |
| `-Roots` | String array | None | Multiple workspace paths, including a single pipe-separated string (for example `"D:\a\|D:\b"`). |
| `-Deep` | Switch | Off | Recursively scans the full subtree; without `-Deep`, a hit on the root directory automatically upgrades to a deep scan. |
| `-Apply` | Switch | Off | Applies to `-Action fix` only; omitting `-Apply` causes `fix` to exit with an error without changing any ACL (use `-Action scan` for read-only previews). |
| `-Json` | Switch | Off | Writes machine-readable JSON output to `stdout` and progress messages to `stderr`. |
| `-BackupDir` | String | None | Custom backup or rollback directory. Acts as the base directory for `fix`, `records`, and `delete-record` (defaults to `%LOCALAPPDATA%\dsh-lowlabel-fix`); for `rollback`, pass the specific record directory containing `manifest.json` (such as the `dir` returned by `records -Json`, or use `-Path` for the default location). |

When neither `-Path` nor `-Roots` is provided, only `scan`, `fix`, and `verify` enumerate default roots (the user's `Desktop`, `Documents`, `Downloads`, and `Pictures` folders plus the first two directory levels on non-system fixed drives). `records`, `rollback`, and `delete-record` do not enumerate default drives.

### Common examples

```powershell
# Read-only scan of one workspace (including subtree)
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\DshWorkspaceAcl.ps1 `
  -Action scan -Path "D:\project" -Deep

# Repair one workspace (-Apply is required to modify ACLs)
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\DshWorkspaceAcl.ps1 `
  -Action fix -Path "D:\project" -Apply

# Verify after repair
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\DshWorkspaceAcl.ps1 `
  -Action verify -Path "D:\project"

# List saved rollback records (outputs list as JSON)
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\DshWorkspaceAcl.ps1 `
  -Action records -Json

# Roll back the last repair for a workspace (outputs restored/failed as JSON)
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\DshWorkspaceAcl.ps1 `
  -Action rollback -Path "D:\project" -Json

# Permanently delete a workspace rollback record (outputs removed as JSON)
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\DshWorkspaceAcl.ps1 `
  -Action delete-record -Path "D:\project" -Json
```

## Host Route & Concurrency Guards

The Host half (`index.js`) registers the prefix route `/api/dsh-file-integrity-check/v2` on the DSH web server:

- **Platform and body checks**: immediately returns HTTP `400` on non-`win32` platforms, and returns `400` if a `POST` request body is not a JSON object.
- **Subprocess timeouts**: enforces a `30`-second timeout on light actions (`records`, `delete-record`) and a `300`-second timeout on full actions (`scan`, `fix`, `verify`, `rollback`), returning an explicit error instead of hanging indefinitely.
- **Single-host write mutex**: concurrent `fix`, `rollback`, or `delete-record` requests within the same DSH host receive HTTP `409` immediately so write tasks cannot overwrite each other.

## How It Works

- **Mandatory label inspection**: queries SACL `SYSTEM_MANDATORY_LABEL_ACE` (type `0x11`) via `GetNamedSecurityInfoW` with `LABEL_SECURITY_INFORMATION`; the last SID sub-authority is `0x1000` for Low and `0x2000` for Medium.
- **DACL filtering and cleanup**: reads the DACL via the same Win32 API and removes only **non-inherited** explicit allow ACEs with SID authority 4 (`S-1-4-*`). Inherited `S-1-4-*` ACEs are reported separately under `inheritedSid` and never modified or treated as verification failures. Non-inherited pure `FILE_DELETE_CHILD` (`0x40`) `Everyone:(DENY)(DC)` entries are removed only when the same directory already has a Low or explicit `S-1-4-*` finding.
- **Medium restoration and direct root files**: restores an inheritable Medium label on the root (`icacls /setintegritylevel "(OI)(CI)M"`), checks and clears `Low` labels on direct child files in the root directory (one top-level layer only), then rescans to fix any remaining subdirectories with explicit Low labels individually.
- **Dual-format backup with single-backup tolerance**: before modifying a workspace, the engine attempts both SDDL capture and `icacls /save` (`.acl`, without `/T`, never traversing reparse points). The repair proceeds as long as at least one backup format succeeds, and aborts for that workspace if both fail. Each rollback record contains `manifest.json` together with one or both of `root.acl` and `root.sddl`.
- **Traversal skip rules**: junctions and reparse points are never followed (counted under `skipped`), long paths use the `\\?\` prefix, and heavy directories (`node_modules`, `.git`, `.svn`, `.hg`, `dist`, `build`, `out`, `.next`, `.nuxt`, `.venv`, `venv`, `env`, `__pycache__`, `.pytest_cache`, `.mypy_cache`, `.ruff_cache`, `.cache`, `.gradle`, `.idea`, `.vs`, `obj`, `bin`, `target`, `coverage`, `$Recycle.Bin`, `System Volume Information`, `AppData`), along with `AppData\Local\Temp` and `AppData\Local\Packages` outside the scan root, are skipped.

## Rollback Records

```text
%LOCALAPPDATA%\dsh-lowlabel-fix\rollback\<first-16-hex-of-path-sha256>\
```

- Each workspace keeps at most one rollback record containing `manifest.json` plus one or both of `root.acl` and `root.sddl` (ACL metadata only, no file contents).
- A record is published only after a repair actually modifies the workspace and passes verification. Replacing an existing record stages the new directory first, then moves the previous record aside via `Directory.Move` before moving the new one in; if replacement fails (for example due to a locked file), both the previous record and the current temporary backup remain intact and the failure is reported.
- Scans or repairs with no findings create no backup and no rollback record.
- Rollback restores the DACL first (preferring SDDL and falling back to `icacls /restore`), then restores the Low label when needed; a root is counted in `restored` only after every required step for that root succeeds.
- Deleting a record removes its directory along with any empty `rollback` and `dsh-lowlabel-fix` parent directories.

## Safety Boundaries

- Removes only non-inherited explicit `S-1-4-*` allow ACEs and co-located pure `Everyone:(DENY)(DC)` entries; normal user grants and inherited ACEs are untouched.
- Saves ACL backups before writing and halts a workspace when both backup methods fail; never follows junctions or reparse points.
- Unreadable or protected system directories are reported item by item and skipped while the rest of the batch continues; administrator privileges are not required and UAC is never bypassed.
- Write serialization covers concurrent requests inside a single DSH host process and does not implement a cross-process file lock.

## Requirements

- Windows 10 or Windows 11
- DSH 0.2.1 or newer (desktop or web)
- Windows PowerShell 5.1 or PowerShell 7 (zero third-party dependencies)

## Project Layout

```text
index.js                      Host half: HTTP route, write mutex, timeouts, PowerShell runner
client.js                     Client half: sidebar entry, themed workspace UI, rollback controls
cordis.patch.yml              DSH bundle registration patch
icon.svg                      Plugin icon (blue shield visible on light and dark themes)
package.json                  Package manifest and DSH bundle/client declarations
scripts/DshWorkspaceAcl.ps1   Standalone scan, fix, verify, and rollback PowerShell engine
locale/                       Localized UI metadata strings
tests/                        Zero-dependency Node.js and Windows PowerShell E2E test suites
README.md                     Chinese documentation (default)
README.en.md                  English documentation
CHANGELOG.md                  Release changelog
LICENSE                       MIT license
```

## Development & Testing

- **Encoding rules**: `scripts/DshWorkspaceAcl.ps1` and `tests/DshWorkspaceAcl.Tests.ps1` must remain **UTF-8 with BOM (`EF BB BF`) + LF** so Windows PowerShell 5.1 parses Chinese messages cleanly; all JS, MJS, JSON, YAML, SVG, and Markdown files stay UTF-8 without BOM + LF.
- **No build step**: the repository has zero third-party dependencies and requires neither `npm install` nor a build pipeline.
- **Running tests**:
  - Node.js host and client unit tests (runs on any platform):
    ```bash
    node --check index.js && node --check client.js && node --test tests/index.test.mjs tests/client.test.mjs
    ```
  - Windows end-to-end sandbox suite (runs isolated under `%TEMP%` in Windows PowerShell 5.1 and PowerShell 7):
    ```powershell
    powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\DshWorkspaceAcl.Tests.ps1
    ```

## Acknowledgements & License

This project builds on [`Dofang-C/dsh-file-integrity-check`](https://github.com/Dofang-C/dsh-file-integrity-check).

Licensed under the MIT License. See [LICENSE](LICENSE).
