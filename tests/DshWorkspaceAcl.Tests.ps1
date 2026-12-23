param(
    [string]$ScriptPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts\DshWorkspaceAcl.ps1')
)

$ErrorActionPreference = 'Stop'
try {
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [Console]::OutputEncoding = $utf8
    $OutputEncoding = $utf8
} catch { }

$psExe = if ($PSVersionTable.PSEdition -eq 'Core') { (Get-Process -Id $PID).Path } else {
    Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
}
$failedTests = New-Object System.Collections.ArrayList
$passedTests = 0

function Assert-True([bool]$Cond, [string]$Msg) {
    if (-not $Cond) { throw "Assertion failed: $Msg" }
}

function Invoke-Engine([string[]]$ArgsList, [switch]$DropPrivileges) {
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $tmpBase = if ($script:sandbox -and (Test-Path -LiteralPath $script:sandbox)) { $script:sandbox } else { [System.IO.Path]::GetTempPath() }
        $runId = [guid]::NewGuid().ToString('N')
        $stdoutFile = Join-Path $tmpBase ("out-$runId.txt")
        $stderrFile = Join-Path $tmpBase ("err-$runId.txt")
        $wrapperFile = $null
        try {
            if ($DropPrivileges) {
                $wrapperFile = Join-Path $tmpBase ("wrap-$runId.ps1")
                $wrapCode = @'
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class PrivDrop { [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess(); [DllImport("advapi32.dll", SetLastError=true)] static extern bool OpenProcessToken(IntPtr p, uint a, out IntPtr t); [DllImport("advapi32.dll", SetLastError=true)] static extern bool AdjustTokenPrivileges(IntPtr t, bool dis, IntPtr n, uint l, IntPtr p, IntPtr r); [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h); public static void Drop() { IntPtr tok; if (OpenProcessToken(GetCurrentProcess(), 0x20, out tok)) { try { AdjustTokenPrivileges(tok, true, IntPtr.Zero, 0, IntPtr.Zero, IntPtr.Zero); } finally { CloseHandle(tok); } } } }'
[PrivDrop]::Drop()
$p = @{}; for ($i = 1; $i -lt $args.Length; $i++) { if ($args[$i] -match '^-(.+)$') { $k = $Matches[1]; if (($i + 1) -lt $args.Length -and $args[$i + 1] -notmatch '^-') { $p[$k] = $args[++$i] } else { $p[$k] = $true } } }
& $args[0] @p
'@
                [System.IO.File]::WriteAllText($wrapperFile, $wrapCode, (New-Object System.Text.UTF8Encoding($false)))
                $allArgs = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $wrapperFile, $ScriptPath) + $ArgsList
            } else {
                $allArgs = @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $ScriptPath) + $ArgsList
            }
            $argLine = ($allArgs | ForEach-Object {
                if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ }
            }) -join ' '
            $proc = Start-Process -FilePath $psExe -ArgumentList $argLine -NoNewWindow -Wait -PassThru -RedirectStandardOutput $stdoutFile -RedirectStandardError $stderrFile
            $outText = if (Test-Path -LiteralPath $stdoutFile) { [System.IO.File]::ReadAllText($stdoutFile, [System.Text.Encoding]::UTF8).Trim() } else { '' }
            $errText = if (Test-Path -LiteralPath $stderrFile) { [System.IO.File]::ReadAllText($stderrFile, [System.Text.Encoding]::UTF8).Trim() } else { '' }
            $jsonObj = if ($outText) { $outText | ConvertFrom-Json } else { $null }
            return [pscustomobject]@{ exitCode = $proc.ExitCode; json = $jsonObj; stdout = $outText; stderr = $errText }
        } finally {
            Remove-Item -LiteralPath $stdoutFile, $stderrFile -Force -ErrorAction SilentlyContinue
            if ($wrapperFile) { Remove-Item -LiteralPath $wrapperFile -Force -ErrorAction SilentlyContinue }
        }
    } finally {
        $ErrorActionPreference = $prev
    }
}

function Add-SandboxAce([string]$DirPath, [bool]$Inheritable) {
    $acl = Get-Acl -LiteralPath $DirPath
    $sid = New-Object System.Security.Principal.SecurityIdentifier('S-1-4-12345')
    $inherit = if ($Inheritable) {
        [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
    } else {
        [System.Security.AccessControl.InheritanceFlags]::None
    }
    $rule = New-Object System.Security.AccessControl.FileSystemAccessRule($sid, [System.Security.AccessControl.FileSystemRights]::Modify, $inherit, [System.Security.AccessControl.PropagationFlags]::None, [System.Security.AccessControl.AccessControlType]::Allow)
    $acl.AddAccessRule($rule)
    Set-Acl -LiteralPath $DirPath -AclObject $acl
}

function Add-EveryoneDenyDeleteChild([string]$DirPath) {
    $acl = Get-Acl -LiteralPath $DirPath
    $sid = New-Object System.Security.Principal.SecurityIdentifier('S-1-1-0')
    $rule = New-Object System.Security.AccessControl.FileSystemAccessRule($sid, [System.Security.AccessControl.FileSystemRights]::DeleteSubdirectoriesAndFiles, [System.Security.AccessControl.InheritanceFlags]::None, [System.Security.AccessControl.PropagationFlags]::None, [System.Security.AccessControl.AccessControlType]::Deny)
    $acl.AddAccessRule($rule)
    Set-Acl -LiteralPath $DirPath -AclObject $acl
}

function Run-TestCase([string]$Name, [scriptblock]$Body) {
    try {
        & $Body
        $script:passedTests++
        Write-Host ("[PASS] {0}" -f $Name)
    } catch {
        [void]$failedTests.Add(("{0}: {1}" -f $Name, $_.Exception.Message))
        Write-Host ("[FAIL] {0}: {1}" -f $Name, $_.Exception.Message)
    }
}

$sandbox = Join-Path $env:TEMP ('dsh-fic-e2e-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $sandbox -Force | Out-Null

try {
    Run-TestCase 'script_has_utf8_bom_lf_and_zero_parse_errors' {
        $bytes = [System.IO.File]::ReadAllBytes($ScriptPath)
        Assert-True ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) 'UTF-8 BOM missing'
        $raw = [System.Text.Encoding]::UTF8.GetString($bytes)
        Assert-True (-not $raw.Contains("`r`n")) 'CRLF detected'
        $tokens = $null; $parseErrors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($ScriptPath, [ref]$tokens, [ref]$parseErrors)
        Assert-True ($parseErrors.Count -eq 0) ("Parse errors: " + ($parseErrors -join '; '))
    }

    Run-TestCase 'scan_fix_verify_rollback_and_direct_file_low_cleanup' {
        $ws = Join-Path $sandbox 'ws main'
        $sub = Join-Path $ws 'sub dir'
        $ext = Join-Path $sandbox 'external'
        $link = Join-Path $ws 'link-out'
        $backup = Join-Path $sandbox 'backup-main'
        New-Item -ItemType Directory -Path $sub, $ext -Force | Out-Null
        $directFile = Join-Path $ws 'direct.txt'
        [System.IO.File]::WriteAllText($directFile, 'probe')
        cmd.exe /c "mklink /J `"$link`" `"$ext`"" | Out-Null

        Add-SandboxAce $ws $true
        Add-EveryoneDenyDeleteChild $ws
        & icacls.exe $ws /setintegritylevel '(OI)(CI)L' /Q | Out-Null
        & icacls.exe $directFile /setintegritylevel 'L' /Q | Out-Null

        $scan = Invoke-Engine @('-Action', 'scan', '-Path', $ws, '-Deep', '-Json')
        Assert-True ($scan.exitCode -eq 0 -and $scan.json.ok) 'scan ok'
        Assert-True ($scan.json.totals.low -ge 1 -and $scan.json.totals.sid -eq 1) ("unexpected scan totals: " + $scan.stdout)
        Assert-True ($scan.json.totals.skipped -ge 1) 'junction not skipped'

        $fix = Invoke-Engine @('-Action', 'fix', '-Path', $ws, '-Apply', '-BackupDir', $backup, '-Json')
        Assert-True ($fix.exitCode -eq 0 -and $fix.json.ok) ("fix failed: " + $fix.stdout + ' ' + $fix.stderr)
        Assert-True ($fix.json.verify.low -eq 0 -and $fix.json.verify.sid -eq 0) 'verify counts non-zero'
        $fileAclOut = (& icacls.exe $directFile 2>&1) -join ' '
        Assert-True ($fileAclOut -notmatch 'Low Mandatory Level') ("direct file stayed Low: " + $fileAclOut)

        $tempBackups = @(Get-ChildItem -LiteralPath $backup -Directory -Filter 'backup-*' -ErrorAction SilentlyContinue)
        Assert-True ($tempBackups.Count -eq 0) 'temp backup dir not cleaned up'
        $recs = Invoke-Engine @('-Action', 'records', '-BackupDir', $backup, '-Json')
        Assert-True ($recs.json.ok -and @($recs.json.records).Count -eq 1) 'rollback record missing'
        $recDir = @($recs.json.records)[0].dir

        $rb = Invoke-Engine @('-Action', 'rollback', '-BackupDir', $recDir, '-Json')
        Assert-True ($rb.exitCode -eq 0 -and $rb.json.ok -and $rb.json.restored -eq 1) ("rollback failed: " + $rb.stdout)
        $afterRb = Invoke-Engine @('-Action', 'scan', '-Path', $ws, '-Deep', '-Json')
        Assert-True ($afterRb.json.totals.low -ge 1 -and $afterRb.json.totals.sid -eq 1) 'rollback did not restore Low + S-1-4'

        $del = Invoke-Engine @('-Action', 'delete-record', '-Path', $ws, '-BackupDir', $backup, '-Json')
        Assert-True ($del.json.ok -and $del.json.removed) 'delete-record failed'
        Assert-True (-not (Test-Path -LiteralPath $recDir)) 'record dir still exists'
    }

    Run-TestCase 'inherited_sandbox_sid_excluded_from_explicit_findings' {
        $outer = Join-Path $sandbox 'outer-parent'
        $child = Join-Path $outer 'child-ws'
        $backup = Join-Path $sandbox 'backup-inh'
        New-Item -ItemType Directory -Path $child -Force | Out-Null
        Add-SandboxAce $outer $true

        $scan = Invoke-Engine @('-Action', 'scan', '-Path', $child, '-Deep', '-Json')
        Assert-True ($scan.exitCode -eq 0 -and $scan.json.ok) 'scan failed'
        Assert-True ($scan.json.totals.sid -eq 0 -and $scan.json.totals.inheritedSid -ge 1) ("inherited mismatch: " + $scan.stdout)

        $fix = Invoke-Engine @('-Action', 'fix', '-Path', $child, '-Apply', '-BackupDir', $backup, '-Json')
        Assert-True ($fix.exitCode -eq 0 -and $fix.json.ok -and $fix.json.totals.dirs -ge 1) ("no-op fix mismatch: " + $fix.stdout)
        Assert-True (-not (Test-Path -LiteralPath $backup)) 'no-op fix should not create backup dir'

        $verify = Invoke-Engine @('-Action', 'verify', '-Path', $child, '-Json')
        Assert-True ($verify.exitCode -eq 0 -and $verify.json.ok -and $verify.json.totals.sid -eq 0) 'verify should pass for inherited-only S-1-4'
    }

    Run-TestCase 'icacls_restore_fallback_restores_when_sddl_cleared' {
        $ws = Join-Path $sandbox 'ws fallback'
        $backup = Join-Path $sandbox 'backup-fb'
        New-Item -ItemType Directory -Path $ws -Force | Out-Null
        Add-SandboxAce $ws $false
        & icacls.exe $ws /setintegritylevel '(OI)(CI)L' /Q | Out-Null

        $fix = Invoke-Engine @('-Action', 'fix', '-Path', $ws, '-Apply', '-BackupDir', $backup, '-Json')
        Assert-True ($fix.json.ok) 'fix failed'
        $recDir = @($fix.json.backup.records)[0].dir
        $manifestPath = Join-Path $recDir 'manifest.json'
        $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $manifest.roots[0].sddl = $null
        [System.IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Depth 12), (New-Object System.Text.UTF8Encoding($false)))

        $rb = Invoke-Engine @('-Action', 'rollback', '-BackupDir', $recDir, '-Json')
        Assert-True ($rb.exitCode -eq 0 -and $rb.json.ok -and $rb.json.restored -eq 1) ("icacls fallback rollback failed: " + $rb.stdout)
        $after = Invoke-Engine @('-Action', 'scan', '-Path', $ws, '-Deep', '-Json')
        Assert-True ($after.json.totals.low -ge 1 -and $after.json.totals.sid -eq 1) 'icacls restore did not restore ACL'
    }

    Run-TestCase 'rollback_fails_closed_when_backup_payload_missing' {
        $badDir = Join-Path $sandbox 'bad-record'
        New-Item -ItemType Directory -Path $badDir -Force | Out-Null
        $manifest = @{ createdAt = (Get-Date).ToString('o'); roots = @(@{ root = (Join-Path $sandbox 'nonexistent'); sddl = $null; aclFile = $null; label = 'L' }) }
        [System.IO.File]::WriteAllText((Join-Path $badDir 'manifest.json'), ($manifest | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))

        $rb = Invoke-Engine @('-Action', 'rollback', '-BackupDir', $badDir, '-Json')
        Assert-True ($rb.exitCode -eq 0 -and (-not $rb.json.ok) -and @($rb.json.failed).Count -ge 1) ("expected fail-closed rollback: " + $rb.stdout)
    }

    Run-TestCase 'denied_subdirectory_reported_without_false_success' {
        $ws = Join-Path $sandbox 'ws-denied'
        $locked = Join-Path $ws 'locked'
        $backup = Join-Path $sandbox 'backup-denied'
        New-Item -ItemType Directory -Path $locked -Force | Out-Null
        & icacls.exe $ws /setintegritylevel '(OI)(CI)L' /Q | Out-Null
        & icacls.exe $locked /setintegritylevel '(OI)(CI)L' /Q | Out-Null
        & icacls.exe $locked /inheritance:r /grant '*S-1-5-32-544:(RX)' /grant '*S-1-5-18:(F)' /Q | Out-Null
        & icacls.exe $locked /setowner '*S-1-5-18' /Q | Out-Null
        try {
            $fix = Invoke-Engine @('-Action', 'fix', '-Path', $ws, '-Apply', '-BackupDir', $backup, '-Json')
            Assert-True ($fix.exitCode -eq 0) ("engine crashed: " + $fix.stderr)
            Assert-True (-not $fix.json.ok) ("expected ok=false on denied subdir: " + $fix.stdout)
            $failedList = @($fix.json.backup.changes.failed)
            Assert-True ($failedList.Count -ge 1) 'expected failure detail entry'
            Assert-True ($failedList[0].message -match '=5|denied|拒绝访问') ("unexpected failure message: " + $failedList[0].message)
        } finally {
            & takeown.exe /F $locked /A | Out-Null
            & icacls.exe $locked /reset /Q | Out-Null
        }
    }

    Run-TestCase 'keeps_existing_explicit_grant_unchanged_when_fixing_file_label' {
        $ws = Join-Path $sandbox 'ws-explicit-grant'
        $backup = Join-Path $sandbox 'backup-explicit'
        New-Item -ItemType Directory -Path $ws -Force | Out-Null
        $f = Join-Path $ws 'direct.txt'
        [System.IO.File]::WriteAllText($f, 'probe')
        Add-SandboxAce $ws $false
        $userSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
        & icacls.exe $f /setintegritylevel 'L' /Q | Out-Null
        & icacls.exe $f /inheritance:r /grant '*S-1-5-18:(F)' /Q | Out-Null
        $fAcl = Get-Acl -LiteralPath $f
        $fAcl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($userSid, ([System.Security.AccessControl.FileSystemRights]::ReadAndExecute -bor [System.Security.AccessControl.FileSystemRights]::ChangePermissions), 'Allow')))
        Set-Acl -LiteralPath $f -AclObject $fAcl
        & icacls.exe $f /setowner '*S-1-5-18' /Q | Out-Null
        $beforeMask = ((Get-Acl -LiteralPath $f).Access | Where-Object { -not $_.IsInherited -and $_.AccessControlType -eq 'Allow' -and $_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq $userSid.Value } | Select-Object -First 1).FileSystemRights.value__
        try {
            $fix = Invoke-Engine @('-Action', 'fix', '-Path', $ws, '-Apply', '-BackupDir', $backup, '-Json') -DropPrivileges
            Assert-True ($fix.exitCode -eq 0 -and $null -ne $fix.json) ("engine error: " + $fix.stderr)
            $afterMask = ((Get-Acl -LiteralPath $f).Access | Where-Object { -not $_.IsInherited -and $_.AccessControlType -eq 'Allow' -and $_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq $userSid.Value } | Select-Object -First 1).FileSystemRights.value__
            Assert-True ($afterMask -eq $beforeMask) ("mask escalated: $beforeMask -> $afterMask")
            Assert-True (($fix.json.backup.changes.labelsFixed + @($fix.json.backup.changes.failed).Count) -eq 1) ("unexpected counts: " + $fix.stdout)
        } finally {
            & takeown.exe /F $f /A | Out-Null
            & icacls.exe $f /reset /Q | Out-Null
        }
    }

    Run-TestCase 'keeps_mixed_everyone_deny_mask_on_sandbox_hit_directory' {
        $ws = Join-Path $sandbox 'ws-mixed-deny'
        $mixDir = Join-Path $ws 'mixed'
        $pureDir = Join-Path $ws 'pure'
        $backup = Join-Path $sandbox 'backup-mixed'
        New-Item -ItemType Directory -Path $mixDir, $pureDir -Force | Out-Null
        Add-SandboxAce $mixDir $false
        Add-SandboxAce $pureDir $false
        Add-EveryoneDenyDeleteChild $pureDir
        $mAcl = Get-Acl -LiteralPath $mixDir
        $ev = New-Object System.Security.Principal.SecurityIdentifier('S-1-1-0')
        $mAcl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($ev, ([System.Security.AccessControl.FileSystemRights]::DeleteSubdirectoriesAndFiles -bor [System.Security.AccessControl.FileSystemRights]::CreateFiles), 'None', 'None', 'Deny')))
        Set-Acl -LiteralPath $mixDir -AclObject $mAcl
        $fix = Invoke-Engine @('-Action', 'fix', '-Path', $ws, '-Apply', '-BackupDir', $backup, '-Json')
        Assert-True ($fix.exitCode -eq 0 -and $fix.json.ok) ("fix failed: " + $fix.stdout)
        $mixDeny = @((Get-Acl -LiteralPath $mixDir).Access | Where-Object { -not $_.IsInherited -and $_.AccessControlType -eq 'Deny' -and $_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq 'S-1-1-0' })
        $pureDeny = @((Get-Acl -LiteralPath $pureDir).Access | Where-Object { -not $_.IsInherited -and $_.AccessControlType -eq 'Deny' -and $_.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq 'S-1-1-0' })
        Assert-True ($mixDeny.Count -eq 1 -and ($mixDeny[0].FileSystemRights.value__ -band 0x42) -eq 0x42) 'mixed deny ACE altered'
        Assert-True ($pureDeny.Count -eq 0) 'pure DC deny ACE not removed'
    }

    Run-TestCase 'does_not_traverse_junction_when_saving_acl_backup' {
        $ws = Join-Path $sandbox 'ws-junc-bak'
        $ext = Join-Path $sandbox 'ext-junc-target'
        $link = Join-Path $ws 'jn'
        $backup = Join-Path $sandbox 'backup-junc'
        New-Item -ItemType Directory -Path $ws, $ext -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $ext 'marker-outside-unique.txt'), 'x')
        cmd.exe /c "mklink /J `"$link`" `"$ext`"" | Out-Null
        Add-SandboxAce $ws $false
        $fix = Invoke-Engine @('-Action', 'fix', '-Path', $ws, '-Apply', '-BackupDir', $backup, '-Json')
        Assert-True ($fix.exitCode -eq 0 -and $fix.json.ok -and $fix.json.roots[0].skipped -ge 1) 'fix or skip failed'
        $aclFile = Join-Path @($fix.json.backup.records)[0].dir 'root.acl'
        $aclText = [System.IO.File]::ReadAllText($aclFile, [System.Text.Encoding]::Unicode)
        Assert-True (-not $aclText.Contains('marker-outside-unique.txt')) 'root.acl traversed junction target'
    }

    Run-TestCase 'reports_incomplete_when_directory_acl_is_unreadable' {
        $ws = Join-Path $sandbox 'ws-unreadable'
        $sub = Join-Path $ws 'blind'
        $backup = Join-Path $sandbox 'backup-unreadable'
        New-Item -ItemType Directory -Path $sub -Force | Out-Null
        & icacls.exe $sub /inheritance:r /grant '*S-1-5-18:(F)' /Q | Out-Null
        & icacls.exe $sub /setowner '*S-1-5-18' /Q | Out-Null
        try {
            $s = Invoke-Engine @('-Action', 'scan', '-Path', $ws, '-Deep', '-Json') -DropPrivileges
            $v = Invoke-Engine @('-Action', 'verify', '-Path', $ws, '-Json') -DropPrivileges
            $f = Invoke-Engine @('-Action', 'fix', '-Path', $ws, '-Apply', '-BackupDir', $backup, '-Json') -DropPrivileges
            Assert-True ($s.exitCode -eq 0 -and $null -ne $s.json -and (-not $s.json.ok) -and $s.json.totals.errors -ge 1) ("scan false ok: " + $s.stdout + $s.stderr)
            Assert-True ($v.exitCode -eq 0 -and $null -ne $v.json -and (-not $v.json.ok) -and $v.json.totals.errors -ge 1) ("verify false ok: " + $v.stdout + $v.stderr)
            Assert-True ($f.exitCode -eq 0 -and $null -ne $f.json -and (-not $f.json.ok) -and $f.json.totals.errors -ge 1) ("fix false ok: " + $f.stdout + $f.stderr)
        } finally {
            & takeown.exe /F $sub /A | Out-Null
            & icacls.exe $sub /reset /Q | Out-Null
        }
    }

    Run-TestCase 'keeps_previous_rollback_record_after_failed_zero_change_retry' {
        $ws = Join-Path $sandbox 'ws-zero-retry'
        $sub = Join-Path $ws 'locked-sub'
        $backup = Join-Path $sandbox 'backup-retry'
        New-Item -ItemType Directory -Path $sub -Force | Out-Null
        Add-SandboxAce $ws $false
        $fix1 = Invoke-Engine @('-Action', 'fix', '-Path', $ws, '-Apply', '-BackupDir', $backup, '-Json')
        Assert-True ($fix1.json.ok) 'first fix failed'
        $recDir = @($fix1.json.backup.records)[0].dir
        $origManifest = [System.IO.File]::ReadAllText((Join-Path $recDir 'manifest.json'), [System.Text.Encoding]::UTF8)
        $origSddl = [System.IO.File]::ReadAllText((Join-Path $recDir 'root.sddl'), [System.Text.Encoding]::UTF8)
        Add-SandboxAce $sub $false
        & icacls.exe $sub /inheritance:r /grant '*S-1-5-32-544:(RX)' /grant '*S-1-5-18:(F)' /Q | Out-Null
        & icacls.exe $sub /setowner '*S-1-5-18' /Q | Out-Null
        try {
            $fix2 = Invoke-Engine @('-Action', 'fix', '-Path', $ws, '-Apply', '-BackupDir', $backup, '-Json') -DropPrivileges
            Assert-True ($fix2.exitCode -eq 0 -and $null -ne $fix2.json -and (-not $fix2.json.ok)) ("second fix should fail: " + $fix2.stdout + $fix2.stderr)
            Assert-True (([System.IO.File]::ReadAllText((Join-Path $recDir 'manifest.json'), [System.Text.Encoding]::UTF8)) -eq $origManifest) 'manifest overwritten'
            Assert-True (([System.IO.File]::ReadAllText((Join-Path $recDir 'root.sddl'), [System.Text.Encoding]::UTF8)) -eq $origSddl) 'sddl overwritten'
            $rb = Invoke-Engine @('-Action', 'rollback', '-BackupDir', $recDir, '-Json')
            Assert-True ($rb.json.ok) 'rollback from preserved record failed'
            Assert-True ((Invoke-Engine @('-Action', 'scan', '-Path', $ws, '-Deep', '-Json')).json.totals.sid -ge 1) 'original root SID not restored'
        } finally {
            & takeown.exe /F $sub /A | Out-Null
            & icacls.exe $sub /reset /Q | Out-Null
        }
    }

    Run-TestCase 'keeps_old_record_intact_when_record_file_is_locked' {
        $ws = Join-Path $sandbox 'ws-locked-rec'
        $backup = Join-Path $sandbox 'backup-lock'
        New-Item -ItemType Directory -Path $ws -Force | Out-Null
        Add-SandboxAce $ws $false
        $fix1 = Invoke-Engine @('-Action', 'fix', '-Path', $ws, '-Apply', '-BackupDir', $backup, '-Json')
        Assert-True ($fix1.json.ok) 'first fix failed'
        $recDir = @($fix1.json.backup.records)[0].dir
        $lockStream = [System.IO.File]::Open((Join-Path $recDir 'root.sddl'), [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
        try {
            Add-SandboxAce $ws $false
            $fix2 = Invoke-Engine @('-Action', 'fix', '-Path', $ws, '-Apply', '-BackupDir', $backup, '-Json')
            Assert-True (-not $fix2.json.ok) 'fix2 should report saveRecord failure'
            Assert-True (@($fix2.json.backup.changes.failed | Where-Object { $_.stage -eq 'saveRecord' }).Count -eq 1) 'missing saveRecord failure'
            $recs = Invoke-Engine @('-Action', 'records', '-BackupDir', $backup, '-Json')
            Assert-True (@($recs.json.records).Count -eq 1) 'old record disappeared'
            Assert-True ((Test-Path -LiteralPath (Join-Path $recDir 'manifest.json')) -and (Test-Path -LiteralPath (Join-Path $recDir 'root.acl'))) 'old record files damaged'
            Assert-True (Test-Path -LiteralPath (Join-Path $fix2.json.backup.backupDir 'manifest.json')) 'temp backup not preserved'
            $rb = Invoke-Engine @('-Action', 'rollback', '-BackupDir', $fix2.json.backup.backupDir, '-Json')
            Assert-True ($rb.json.ok) 'rollback from preserved temp backup failed'
        } finally {
            $lockStream.Dispose()
        }
    }

    Run-TestCase 'rollback_counts_zero_restored_when_label_restore_fails' {
        $ws = Join-Path $sandbox 'ws-rb-label-fail'
        $backup = Join-Path $sandbox 'backup-rb-lf'
        New-Item -ItemType Directory -Path $ws -Force | Out-Null
        $userSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
        Add-SandboxAce $ws $false
        & icacls.exe $ws /setintegritylevel '(OI)(CI)L' /Q | Out-Null
        $fix = Invoke-Engine @('-Action', 'fix', '-Path', $ws, '-Apply', '-BackupDir', $backup, '-Json')
        Assert-True ($fix.exitCode -eq 0 -and $fix.json.ok) 'initial fix failed'
        $recDir = @($fix.json.backup.records)[0].dir
        & icacls.exe $ws /inheritance:r /grant '*S-1-5-18:(F)' /Q | Out-Null
        $wAcl = Get-Acl -LiteralPath $ws
        $wAcl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule($userSid, ([System.Security.AccessControl.FileSystemRights]::ReadAndExecute -bor [System.Security.AccessControl.FileSystemRights]::ChangePermissions), 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
        Set-Acl -LiteralPath $ws -AclObject $wAcl
        & icacls.exe $ws /setowner '*S-1-5-18' /Q | Out-Null
        $manifestPath = Join-Path $recDir 'manifest.json'
        $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $manifest.roots[0].sddl = (Get-Acl -LiteralPath $ws).Sddl
        [System.IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Depth 12), (New-Object System.Text.UTF8Encoding($false)))
        try {
            $rb = Invoke-Engine @('-Action', 'rollback', '-BackupDir', $recDir, '-Json') -DropPrivileges
            Assert-True ($rb.exitCode -eq 0 -and $null -ne $rb.json) ("engine error: " + $rb.stderr)
            Assert-True ((-not $rb.json.ok) -and $rb.json.restored -eq 0 -and @($rb.json.failed).Count -eq 1 -and $rb.json.failed[0].message -match '^label:') ("unexpected rollback result: " + $rb.stdout)
        } finally {
            & takeown.exe /F $ws /A | Out-Null
            & icacls.exe $ws /reset /Q | Out-Null
        }
    }

    Run-TestCase 'records_does_not_invoke_default_root_enumeration' {
        $emptyBase = Join-Path $sandbox 'empty-records-base'
        New-Item -ItemType Directory -Path $emptyBase -Force | Out-Null
        $bp = Set-PSBreakpoint -Script $ScriptPath -Command 'Get-DefaultRoots' -Action { throw 'Get-DefaultRoots should not be called' }
        $origOut = [Console]::Out
        $sw = New-Object System.IO.StringWriter
        try {
            [Console]::SetOut($sw)
            & $ScriptPath -Action records -BackupDir $emptyBase -Json 2>$null
            $parsed = $sw.ToString().Trim() | ConvertFrom-Json
            Assert-True ($parsed.ok -and @($parsed.records).Count -eq 0) 'records call failed'
        } finally {
            [Console]::SetOut($origOut)
            $sw.Dispose()
            Remove-PSBreakpoint -Breakpoint $bp -ErrorAction SilentlyContinue
        }
    }
} finally {
    Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ("SUMMARY: engine={0} passed={1} failed={2}" -f $PSVersionTable.PSVersion, $passedTests, $failedTests.Count)
if ($failedTests.Count -gt 0) {
    foreach ($f in $failedTests) { Write-Host ("  ! " + $f) }
    exit 1
}
