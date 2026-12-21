param(
    [ValidateSet('scan', 'fix', 'verify', 'rollback', 'records', 'delete-record')]
    [string]$Action = 'scan',

    [string]$Path,

    [string[]]$Roots,

    [switch]$Deep,

    [switch]$Apply,

    [switch]$Json,

    [string]$BackupDir
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [Console]::OutputEncoding = $utf8
    $OutputEncoding = $utf8
} catch { }

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class AclEngine
{
    const int SE_FILE_OBJECT = 1;
    const uint OWNER_SECURITY_INFORMATION = 0x1;
    const uint GROUP_SECURITY_INFORMATION = 0x2;
    const uint DACL_SECURITY_INFORMATION = 0x4;
    const uint SACL_SECURITY_INFORMATION = 0x8;
    const uint LABEL_SECURITY_INFORMATION = 0x10;
    const int ACL_SIZE_INFORMATION_CLASS = 2;
    const uint INHERITED_ACE = 0x10;
    const uint FILE_DELETE_CHILD = 0x40;

    [StructLayout(LayoutKind.Sequential)]
    struct ACL_SIZE_INFORMATION
    {
        public uint AceCount;
        public uint AclBytesInUse;
        public uint AclBytesFree;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct ACE_HEADER
    {
        public byte AceType;
        public byte AceFlags;
        public ushort AceSize;
    }

    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern uint GetNamedSecurityInfoW(
        string pObjectName, int ObjectType, uint SecurityInfo,
        out IntPtr ppsidOwner, out IntPtr ppsidGroup,
        out IntPtr ppDacl, out IntPtr ppSacl, out IntPtr ppSecurityDescriptor);

    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern uint SetNamedSecurityInfoW(
        string pObjectName, int ObjectType, uint SecurityInfo,
        IntPtr psidOwner, IntPtr psidGroup, IntPtr pDacl, IntPtr pSacl);

    [DllImport("advapi32.dll")]
    static extern bool GetAclInformation(IntPtr pAcl, out ACL_SIZE_INFORMATION pAclInformation, uint nAclInformationLength, int dwAclInformationClass);

    [DllImport("advapi32.dll")]
    static extern bool GetAce(IntPtr pAcl, uint dwAceIndex, out IntPtr pAce);

    [DllImport("advapi32.dll")]
    static extern bool AddAce(IntPtr pAcl, uint dwAceRevision, uint dwStartingAceIndex, IntPtr pAceList, uint nAceListLength);

    [DllImport("advapi32.dll")]
    static extern bool InitializeAcl(IntPtr pAcl, uint nAclLength, uint dwAclRevision);

    [DllImport("advapi32.dll")]
    static extern IntPtr GetSidIdentifierAuthority(IntPtr pSid);

    [DllImport("advapi32.dll")]
    static extern IntPtr GetSidSubAuthority(IntPtr pSid, uint nSubAuthority);

    [DllImport("advapi32.dll")]
    static extern IntPtr GetSidSubAuthorityCount(IntPtr pSid);

    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool ConvertSecurityDescriptorToStringSecurityDescriptorW(
        IntPtr SecurityDescriptor, uint StringSDRevision, uint SecurityInformation,
        out IntPtr StringSecurityDescriptor, out uint StringSecurityDescriptorLen);

    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool ConvertStringSecurityDescriptorToSecurityDescriptorW(
        string StringSecurityDescriptor, uint StringSDRevision,
        out IntPtr SecurityDescriptor, IntPtr SecurityDescriptorSize);

    [DllImport("advapi32.dll")]
    static extern bool GetSecurityDescriptorDacl(IntPtr pSecurityDescriptor, out bool lpbDaclPresent, out IntPtr pDacl, out bool lpbDaclDefaulted);

    [DllImport("advapi32.dll")]
    static extern bool GetSecurityDescriptorSacl(IntPtr pSecurityDescriptor, out bool lpbSaclPresent, out IntPtr pSacl, out bool lpbSaclDefaulted);

    [DllImport("kernel32.dll")]
    static extern IntPtr LocalFree(IntPtr hMem);

    static bool IsAuthority(IntPtr sid, byte authority)
    {
        IntPtr ia = GetSidIdentifierAuthority(sid);
        for (int i = 0; i < 5; i++)
        {
            if (Marshal.ReadByte(ia, i) != 0) return false;
        }
        return Marshal.ReadByte(ia, 5) == authority;
    }

    static bool IsEveryone(IntPtr sid)
    {
        if (!IsAuthority(sid, 1)) return false;
        byte count = Marshal.ReadByte(GetSidSubAuthorityCount(sid));
        if (count != 1) return false;
        return Marshal.ReadInt32(GetSidSubAuthority(sid, 0)) == 0;
    }

    static uint ReadLabelFromSacl(IntPtr sacl)
    {
        if (sacl == IntPtr.Zero) return 0;
        ACL_SIZE_INFORMATION si;
        if (!GetAclInformation(sacl, out si, (uint)Marshal.SizeOf(typeof(ACL_SIZE_INFORMATION)), ACL_SIZE_INFORMATION_CLASS))
            return 0;
        for (uint i = 0; i < si.AceCount; i++)
        {
            IntPtr ace;
            if (!GetAce(sacl, i, out ace)) continue;
            ACE_HEADER h = (ACE_HEADER)Marshal.PtrToStructure(ace, typeof(ACE_HEADER));
            if (h.AceType != 0x11) continue;
            IntPtr sid = new IntPtr(ace.ToInt64() + 8);
            byte count = Marshal.ReadByte(GetSidSubAuthorityCount(sid));
            if (count == 0) continue;
            return (uint)Marshal.ReadInt32(GetSidSubAuthority(sid, (uint)(count - 1)));
        }
        return 0;
    }

    static bool IsPureEveryoneDeleteChildDeny(IntPtr ace, ACE_HEADER h)
    {
        if ((h.AceFlags & INHERITED_ACE) != 0 || h.AceType != 1) return false;
        IntPtr sid = new IntPtr(ace.ToInt64() + 8);
        return IsEveryone(sid) && ((uint)Marshal.ReadInt32(ace, 4) == FILE_DELETE_CHILD);
    }

    static void ReadDaclFlags(IntPtr dacl, out bool sandboxSid, out bool inheritedSandboxSid, out bool everyoneDeny)
    {
        sandboxSid = false;
        inheritedSandboxSid = false;
        everyoneDeny = false;
        if (dacl == IntPtr.Zero) return;
        ACL_SIZE_INFORMATION si;
        if (!GetAclInformation(dacl, out si, (uint)Marshal.SizeOf(typeof(ACL_SIZE_INFORMATION)), ACL_SIZE_INFORMATION_CLASS))
            return;
        for (uint i = 0; i < si.AceCount; i++)
        {
            IntPtr ace;
            if (!GetAce(dacl, i, out ace)) continue;
            ACE_HEADER h = (ACE_HEADER)Marshal.PtrToStructure(ace, typeof(ACE_HEADER));
            if (h.AceType != 0 && h.AceType != 1) continue;
            bool inherited = (h.AceFlags & INHERITED_ACE) != 0;
            IntPtr sid = new IntPtr(ace.ToInt64() + 8);
            if (h.AceType == 0 && IsAuthority(sid, 4))
            {
                if (inherited) inheritedSandboxSid = true;
                else sandboxSid = true;
            }
            if (IsPureEveryoneDeleteChildDeny(ace, h)) everyoneDeny = true;
        }
    }

    public static uint Inspect(string path, out uint level, out bool sandboxSid, out bool inheritedSandboxSid, out bool everyoneDeny, out string error)
    {
        level = 0;
        sandboxSid = false;
        inheritedSandboxSid = false;
        everyoneDeny = false;
        error = null;
        IntPtr owner, group, dacl, sacl, sd;
        uint rc = GetNamedSecurityInfoW(path, SE_FILE_OBJECT, DACL_SECURITY_INFORMATION | LABEL_SECURITY_INFORMATION,
            out owner, out group, out dacl, out sacl, out sd);
        if (rc == 0)
        {
            try
            {
                level = ReadLabelFromSacl(sacl);
                ReadDaclFlags(dacl, out sandboxSid, out inheritedSandboxSid, out everyoneDeny);
                return 0;
            }
            finally { if (sd != IntPtr.Zero) LocalFree(sd); }
        }

        // Fallback: some systems refuse a combined LABEL+DACL query. Ask separately.
        string errParts = null;
        IntPtr o2, g2, d2, s2, sd2;
        uint rc2 = GetNamedSecurityInfoW(path, SE_FILE_OBJECT, DACL_SECURITY_INFORMATION,
            out o2, out g2, out d2, out s2, out sd2);
        if (rc2 == 0)
        {
            try { ReadDaclFlags(d2, out sandboxSid, out inheritedSandboxSid, out everyoneDeny); }
            finally { if (sd2 != IntPtr.Zero) LocalFree(sd2); }
        }
        else
        {
            errParts = "dacl=" + rc2;
        }

        IntPtr o3, g3, d3, s3, sd3;
        uint rc3 = GetNamedSecurityInfoW(path, SE_FILE_OBJECT, LABEL_SECURITY_INFORMATION,
            out o3, out g3, out d3, out s3, out sd3);
        if (rc3 == 0)
        {
            try { level = ReadLabelFromSacl(s3); }
            finally { if (sd3 != IntPtr.Zero) LocalFree(sd3); }
        }
        else
        {
            errParts = (errParts == null ? "" : errParts + "; ") + "label=" + rc3;
        }
        if (errParts != null) error = "combined=" + rc + "; " + errParts;
        return 0;
    }

    static bool ShouldRemove(IntPtr ace, ACE_HEADER h, bool removeEveryone)
    {
        if ((h.AceFlags & INHERITED_ACE) != 0) return false;
        if (h.AceType != 0 && h.AceType != 1) return false;
        IntPtr sid = new IntPtr(ace.ToInt64() + 8);
        if (h.AceType == 0 && IsAuthority(sid, 4)) return true;
        if (removeEveryone && IsPureEveryoneDeleteChildDeny(ace, h)) return true;
        return false;
    }

    public static int RemoveAces(string path, bool removeEveryone, out int removed, out string error)
    {
        removed = 0;
        error = null;
        IntPtr owner, group, dacl, sacl, sd;
        uint rc = GetNamedSecurityInfoW(path, SE_FILE_OBJECT, DACL_SECURITY_INFORMATION,
            out owner, out group, out dacl, out sacl, out sd);
        if (rc != 0)
        {
            error = "GetNamedSecurityInfoW=" + rc;
            return -1;
        }
        IntPtr newAcl = IntPtr.Zero;
        try
        {
            if (dacl == IntPtr.Zero) return 0;
            ACL_SIZE_INFORMATION si;
            if (!GetAclInformation(dacl, out si, (uint)Marshal.SizeOf(typeof(ACL_SIZE_INFORMATION)), ACL_SIZE_INFORMATION_CLASS))
            {
                error = "GetAclInformation failed";
                return -1;
            }

            int keepBytes = 8;
            for (uint i = 0; i < si.AceCount; i++)
            {
                IntPtr ace;
                if (!GetAce(dacl, i, out ace)) continue;
                ACE_HEADER h = (ACE_HEADER)Marshal.PtrToStructure(ace, typeof(ACE_HEADER));
                if (ShouldRemove(ace, h, removeEveryone)) removed++;
                else keepBytes += h.AceSize;
            }
            if (removed == 0) return 0;

            newAcl = Marshal.AllocHGlobal(keepBytes + 16);
            byte revision = Marshal.ReadByte(dacl);
            if (!InitializeAcl(newAcl, (uint)(keepBytes + 16), revision))
            {
                error = "InitializeAcl failed";
                return -1;
            }
            for (uint i = 0; i < si.AceCount; i++)
            {
                IntPtr ace;
                if (!GetAce(dacl, i, out ace)) continue;
                ACE_HEADER h = (ACE_HEADER)Marshal.PtrToStructure(ace, typeof(ACE_HEADER));
                if (ShouldRemove(ace, h, removeEveryone)) continue;
                if (!AddAce(newAcl, revision, 0xFFFFFFFF, ace, h.AceSize))
                {
                    error = "AddAce failed at " + i;
                    return -1;
                }
            }
            uint setRc = SetNamedSecurityInfoW(path, SE_FILE_OBJECT, DACL_SECURITY_INFORMATION,
                IntPtr.Zero, IntPtr.Zero, newAcl, IntPtr.Zero);
            if (setRc != 0)
            {
                error = "SetNamedSecurityInfoW=" + setRc;
                return -1;
            }
            return 0;
        }
        finally
        {
            if (newAcl != IntPtr.Zero) Marshal.FreeHGlobal(newAcl);
            if (sd != IntPtr.Zero) LocalFree(sd);
        }
    }

    public static int SaveSddl(string path, out string sddl, out string error)
    {
        sddl = null;
        error = null;
        IntPtr owner, group, dacl, sacl, sd;
        uint rc = GetNamedSecurityInfoW(path, SE_FILE_OBJECT,
            OWNER_SECURITY_INFORMATION | DACL_SECURITY_INFORMATION,
            out owner, out group, out dacl, out sacl, out sd);
        if (rc != 0)
        {
            error = "GetNamedSecurityInfoW=" + rc;
            return -1;
        }
        try
        {
            IntPtr str;
            uint len;
            if (!ConvertSecurityDescriptorToStringSecurityDescriptorW(sd, 1,
                OWNER_SECURITY_INFORMATION | DACL_SECURITY_INFORMATION,
                out str, out len))
            {
                error = "ConvertSecurityDescriptorToStringSecurityDescriptorW failed";
                return -1;
            }
            try { sddl = Marshal.PtrToStringUni(str); }
            finally { if (str != IntPtr.Zero) LocalFree(str); }
            return 0;
        }
        finally { if (sd != IntPtr.Zero) LocalFree(sd); }
    }

    public static int RestoreSddl(string path, string sddl, out string error)
    {
        error = null;
        IntPtr sd;
        if (!ConvertStringSecurityDescriptorToSecurityDescriptorW(sddl, 1, out sd, IntPtr.Zero))
        {
            error = "ConvertStringSecurityDescriptorToSecurityDescriptorW failed";
            return -1;
        }
        try
        {
            bool daclPresent, saclPresent, daclDefaulted, saclDefaulted;
            IntPtr dacl, sacl;
            GetSecurityDescriptorDacl(sd, out daclPresent, out dacl, out daclDefaulted);
            GetSecurityDescriptorSacl(sd, out saclPresent, out sacl, out saclDefaulted);
            uint rc = SetNamedSecurityInfoW(path, SE_FILE_OBJECT,
                DACL_SECURITY_INFORMATION,
                IntPtr.Zero, IntPtr.Zero,
                daclPresent ? dacl : IntPtr.Zero,
                IntPtr.Zero);
            if (rc != 0)
            {
                error = "SetNamedSecurityInfoW=" + rc;
                return -1;
            }
            return 0;
        }
        finally { if (sd != IntPtr.Zero) LocalFree(sd); }
    }
}
'@

$script:SkipNames = @(
    'node_modules', '.git', '.svn', '.hg', 'dist', 'build', 'out', '.next', '.nuxt',
    '.venv', 'venv', 'env', '__pycache__', '.pytest_cache', '.mypy_cache', '.ruff_cache',
    '.cache', '.gradle', '.idea', '.vs', 'obj', 'bin', 'target', 'coverage',
    '$Recycle.Bin', 'System Volume Information', 'AppData'
)

$script:StartTime = Get-Date
$script:ProgressEvery = 300
$script:LastProgress = Get-Date
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }

function Now-Ms {
    [int][Math]::Round(((Get-Date) - $script:StartTime).TotalMilliseconds)
}

function Write-Progress-Line([string]$Phase, [string]$Message) {
    $payload = [ordered]@{ phase = $Phase; message = $Message; elapsedMs = (Now-Ms) }
    $line = 'PROGRESS ' + ($payload | ConvertTo-Json -Compress)
    [Console]::Error.WriteLine($line)
}

function Write-Stage([string]$Message) {
    if (-not $Json) { Write-Host $Message }
    [Console]::Error.WriteLine("[阶段] $Message")
}

function ConvertTo-LongPath([string]$p) {
    if ($p.StartsWith('\\?\')) { return $p }
    if ($p.StartsWith('\\')) { return '\\?\UNC\' + $p.Substring(2) }
    return '\\?\' + $p
}

function ConvertFrom-LongPath([string]$p) {
    if ($p.StartsWith('\\?\UNC\')) { return '\\' + $p.Substring(8) }
    if ($p.StartsWith('\\?\')) { return $p.Substring(4) }
    return $p
}

function Normalize-IcaclsPath([string]$p) {
    $native = ConvertFrom-LongPath $p
    if ($native -match '^[A-Za-z]:\\+$') { return $native.Substring(0, 3) }
    return $native.TrimEnd('\')
}

function Get-Inspect([string]$p) {
    $level = [uint32]0
    $sid = $false
    $inheritedSid = $false
    $deny = $false
    $err = $null
    [void][AclEngine]::Inspect((ConvertTo-LongPath $p), [ref]$level, [ref]$sid, [ref]$inheritedSid, [ref]$deny, [ref]$err)
    [pscustomobject]@{
        Path = (ConvertFrom-LongPath $p)
        Level = [int]$level
        Low = ($level -eq 0x1000)
        SandboxSid = [bool]$sid
        InheritedSandboxSid = [bool]$inheritedSid
        EveryoneDenyDeleteChild = [bool]$deny
        Error = $err
    }
}

function Test-Reparse([string]$p) {
    try {
        $attr = [System.IO.File]::GetAttributes($p)
        return (($attr -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)
    } catch {
        return $true
    }
}

function Test-SkipDir([string]$p, [string]$root) {
    $name = [System.IO.Path]::GetFileName($p)
    if ($script:SkipNames -contains $name) { return $true }
    $lower = $p.ToLowerInvariant()
    $rootLower = ''
    if ($root) { $rootLower = $root.ToLowerInvariant() }
    $insideRoot = $rootLower -and ($lower.StartsWith($rootLower + '\'))
    if (-not $insideRoot) {
        if ($lower -match '\\appdata\\local\\temp(\\|$)') { return $true }
        if ($lower -match '\\appdata\\local\\packages(\\|$)') { return $true }
    }
    return $false
}

function Add-Hit($list, $info) {
    if ($info.Low -or $info.SandboxSid) {
        [void]$list.Add([pscustomobject]@{
            path = $info.Path
            low = [bool]$info.Low
            sandboxSid = [bool]$info.SandboxSid
            everyoneDeny = [bool]$info.EveryoneDenyDeleteChild
        })
        return $true
    }
    return $false
}

function Scan-Root([string]$root, [bool]$deep) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $hits = New-Object System.Collections.ArrayList
    $errors = New-Object System.Collections.ArrayList
    $skipped = 0
    $dirs = 0
    $inheritedSid = 0

    if (Test-Reparse $root) {
        $sw.Stop()
        return [pscustomobject]@{
            path = (ConvertFrom-LongPath $root)
            dirs = 0
            low = 0
            sid = 0
            inheritedSid = 0
            skipped = 1
            elapsedMs = 1
            hits = @()
            errors = @()
            reparseSkipped = $true
        }
    }

    $rootInfo = Get-Inspect $root
    if ($rootInfo.Error) { [void]$errors.Add(@{ path = $root; message = $rootInfo.Error }) }
    if ($rootInfo.InheritedSandboxSid) { $inheritedSid++ }
    [void](Add-Hit $hits $rootInfo)

    if ($deep) {
        $stack = New-Object System.Collections.Stack
        $stack.Push((ConvertTo-LongPath $root))
        while ($stack.Count -gt 0) {
            $dir = $stack.Pop()
            $children = $null
            try {
                $children = [System.IO.Directory]::EnumerateDirectories($dir)
                foreach ($child in $children) {
                    if (Test-SkipDir (ConvertFrom-LongPath $child) $root) { $skipped++; continue }
                    if (Test-Reparse $child) { $skipped++; continue }
                    $dirs++
                    $info = Get-Inspect $child
                    if ($info.Error) {
                        [void]$errors.Add(@{ path = $info.Path; message = $info.Error })
                    }
                    if ($info.InheritedSandboxSid) { $inheritedSid++ }
                    [void](Add-Hit $hits $info)
                    $stack.Push($child)
                    if (($dirs % $script:ProgressEvery) -eq 0) {
                        $msg = "已检查 $dirs 个目录，Low=$((@($hits | Where-Object { $_.low })).Count)，S-1-4=$((@($hits | Where-Object { $_.sandboxSid })).Count)"
                        Write-Progress-Line 'scan' $msg
                        if (-not $Json) {
                            Write-Host ("  [扫描] {0}" -f $msg)
                        }
                    }
                }
            } catch {
                [void]$errors.Add(@{ path = (ConvertFrom-LongPath $dir); message = $_.Exception.Message })
                continue
            }
        }
    }

    $sw.Stop()
    $lowCount = @($hits | Where-Object { $_.low }).Count
    $sidCount = @($hits | Where-Object { $_.sandboxSid }).Count
    [pscustomobject]@{
        path = (ConvertFrom-LongPath $root)
        dirs = ($dirs + 1)
        low = [int]$lowCount
        sid = [int]$sidCount
        inheritedSid = [int]$inheritedSid
        skipped = [int]$skipped
        elapsedMs = [int]$sw.Elapsed.TotalMilliseconds
        hits = @($hits)
        errors = @($errors)
    }
}

function Get-DefaultRoots {
    $roots = New-Object System.Collections.ArrayList
    foreach ($name in @('Desktop', 'Documents', 'Downloads', 'Pictures')) {
        $p = Join-Path $env:USERPROFILE $name
        if (Test-Path -LiteralPath $p) { [void]$roots.Add($p) }
    }
    $systemDrive = ($env:SystemDrive).TrimEnd(':')
    foreach ($drive in [System.IO.DriveInfo]::GetDrives()) {
        if (-not $drive.IsReady) { continue }
        if ($drive.DriveType -ne [System.IO.DriveType]::Fixed) { continue }
        if ($drive.Name.TrimEnd('\').TrimEnd(':') -eq $systemDrive) { continue }
        try {
            foreach ($first in [System.IO.Directory]::EnumerateDirectories($drive.RootDirectory.FullName)) {
                if (Test-Reparse $first) { continue }
                [void]$roots.Add($first)
                try {
                    foreach ($second in [System.IO.Directory]::EnumerateDirectories($first)) {
                        if (Test-Reparse $second) { continue }
                        [void]$roots.Add($second)
                    }
                } catch { }
            }
        } catch { }
    }
    return @($roots | Select-Object -Unique)
}

function Invoke-Scan([string[]]$targetRoots, [bool]$deep) {
    $results = New-Object System.Collections.ArrayList
    foreach ($r in $targetRoots) {
        Write-Stage ("扫描根目录: {0}" -f $r)
        $res = Scan-Root $r $deep
        if (-not $deep -and ($res.low -gt 0 -or $res.sid -gt 0)) {
            Write-Stage ("根目录命中，自动深扫: {0}" -f $r)
            $res = Scan-Root $r $true
        }
        [void]$results.Add($res)
        if (-not $Json) {
            Write-Host ("  目录数={0}  Low={1}  S-1-4={2}  用时={3:N1}s" -f $res.dirs, $res.low, $res.sid, ($res.elapsedMs / 1000.0))
        }
    }
    return @($results)
}

function New-BackupDir([string]$Base) {
    if (-not $Base) { $Base = Join-Path $env:LOCALAPPDATA 'dsh-lowlabel-fix' }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $suffix = [guid]::NewGuid().ToString('N').Substring(0, 6)
    $dir = Join-Path $Base ("backup-" + $stamp + "-" + $suffix)
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return $dir
}

function Invoke-Icacls([string[]]$Arguments) {
    $prevEap = $ErrorActionPreference
    $prevOut = $null
    try { $prevOut = [Console]::OutputEncoding } catch { }
    $ErrorActionPreference = 'Continue'
    try {
        try {
            $oemCp = [System.Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage
            [Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding($oemCp)
        } catch { }
        $global:LASTEXITCODE = 0
        $raw = & icacls.exe @Arguments 2>&1
        $code = $LASTEXITCODE
        $lines = foreach ($item in @($raw)) {
            if ($null -eq $item) { continue }
            if ($item -is [System.Management.Automation.ErrorRecord]) { $item.ToString() }
            else { [string]$item }
        }
        return [pscustomobject]@{
            exitCode = [int]$code
            output = (($lines -join "`n").Trim())
        }
    } finally {
        if ($prevOut) {
            try { [Console]::OutputEncoding = $prevOut } catch { }
        }
        $ErrorActionPreference = $prevEap
    }
}

function Test-LabelSatisfied([string]$dir, [string]$flags) {
    $info = Get-Inspect $dir
    if ($info.Error) { return $false }
    if ($flags -match 'M$') { return (-not $info.Low) }
    if ($flags -match 'L$') { return [bool]$info.Low }
    return $true
}

function Backup-Root([string]$root, [string]$backupDir, [int]$index, $scanResult) {
    $record = [ordered]@{
        root = $root
        aclFile = $null
        sddlFile = $null
        sddl = $null
        label = 'M'
        hits = (New-Object System.Collections.ArrayList)
        errors = (New-Object System.Collections.ArrayList)
        initErrorCount = @($scanResult.errors).Count
    }
    $safe = 'root-' + $index
    $aclPath = Join-Path $backupDir ($safe + '.acl')
    $native = Normalize-IcaclsPath $root
    try {
        $saveRes = Invoke-Icacls @($native, '/save', $aclPath, '/C', '/Q')
        if (Test-Path -LiteralPath $aclPath) { $record.aclFile = $aclPath }
        if ($saveRes.exitCode -ne 0 -and $saveRes.output) {
            [void]$record.errors.Add($saveRes.output)
        }
    } catch {
        [void]$record.errors.Add($_.Exception.Message)
    }
    $sddl = $null
    $err = $null
    $rc = [AclEngine]::SaveSddl((ConvertTo-LongPath $root), [ref]$sddl, [ref]$err)
    if ($rc -eq 0 -and $sddl) {
        $sddlPath = Join-Path $backupDir ($safe + '.sddl')
        [System.IO.File]::WriteAllText($sddlPath, $sddl, (New-Object System.Text.UTF8Encoding($false)))
        $record.sddlFile = $sddlPath
        $record.sddl = $sddl
    } else {
        [void]$record.errors.Add("SDDL 备份失败: $err")
    }
    foreach ($hit in $scanResult.hits) {
        [void]$record.hits.Add($hit)
    }
    $rootLow = @($scanResult.hits | Where-Object { $_.path -eq $root -and $_.low }).Count -gt 0
    if ($rootLow) { $record.label = 'L' }
    return [pscustomobject]$record
}

function Set-Label([string]$dir, [string]$flags) {
    $native = Normalize-IcaclsPath $dir
    $r1 = Invoke-Icacls @($native, '/setintegritylevel', $flags, '/Q')
    if ($r1.exitCode -eq 0 -and $r1.output -notmatch 'denied|拒绝访问' -and (Test-LabelSatisfied $dir $flags)) {
        return [pscustomobject]@{ ok = $true; message = $r1.output; temporaryGrant = $false }
    }

    $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $user = $identity.Name
    $userSid = if ($identity.User) { $identity.User.Value } else { '' }
    $hadUserAce = $false
    $aclReadOk = $false
    try {
        $acl = Get-Acl -LiteralPath $native
        $aclReadOk = $true
        foreach ($ace in $acl.Access) {
            if ($ace.IsInherited) { continue }
            $same = ($ace.IdentityReference.Value -eq $user)
            if (-not $same -and $userSid) {
                try { $same = ($ace.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value -eq $userSid) } catch { }
            }
            if ($same) { $hadUserAce = $true; break }
        }
    } catch { }

    if ((-not $aclReadOk) -or $hadUserAce) {
        $reason = if (-not $aclReadOk) { '无法读取原 ACL，已跳过临时授权' } else { '存在当前用户显式授权，已跳过临时授权以保留原权限' }
        return [pscustomobject]@{ ok = $false; message = ($r1.output + ' / ' + $reason).Trim(); temporaryGrant = $false }
    }

    $isFile = [System.IO.File]::Exists($native)
    $grantSpec = if ($isFile) { $user + ':(F)' } else { $user + ':(OI)(CI)(F)' }
    $grant = Invoke-Icacls @($native, '/grant', $grantSpec, '/Q')
    if ($grant.exitCode -ne 0 -or $grant.output -match 'denied|拒绝访问') {
        return [pscustomobject]@{ ok = $false; message = ($r1.output + ' / grant: ' + $grant.output).Trim(); temporaryGrant = $false }
    }

    $r2 = $null
    $ok = $false
    $revokeErr = $null
    try {
        $r2 = Invoke-Icacls @($native, '/setintegritylevel', $flags, '/Q')
        $ok = ($r2.exitCode -eq 0 -and $r2.output -notmatch 'denied|拒绝访问' -and (Test-LabelSatisfied $dir $flags))
    } finally {
        $rev = Invoke-Icacls @($native, '/remove:g', $user, '/Q')
        if ($rev.exitCode -ne 0 -or $rev.output -match 'denied|拒绝访问') {
            $revokeErr = 'revoke: ' + $rev.output
            $ok = $false
        }
    }
    $msg2 = if ($r2) { $r2.output } else { '' }
    $detail = if ($revokeErr) { ($msg2 + ' / ' + $revokeErr).Trim() } elseif ($ok) { $msg2 } else { ($r1.output + ' / ' + $msg2).Trim() }
    return [pscustomobject]@{ ok = $ok; message = $detail; temporaryGrant = $true }
}

function Invoke-Fix([string[]]$targetRoots, $scanResults, [string]$backupDir) {
    $changes = [ordered]@{
        removedAces = 0
        labelsFixed = 0
        failed = (New-Object System.Collections.ArrayList)
        backups = (New-Object System.Collections.ArrayList)
        rollbackCommand = $null
    }
    $backupDir = New-BackupDir $backupDir
    Write-Stage ("备份目录: {0}" -f $backupDir)

    $index = 0
    $backupRecords = New-Object System.Collections.ArrayList
    foreach ($res in $scanResults) {
        if ($res.hits.Count -eq 0) { continue }
        $index++
        Write-Stage ("备份 ACL: {0}" -f $res.path)
        $rec = Backup-Root $res.path $backupDir $index $res
        [void]$changes.backups.Add([ordered]@{
            root = $rec.root
            aclFile = $rec.aclFile
            sddlFile = $rec.sddlFile
            errors = @($rec.errors)
        })
        $hasBackup = [bool](($rec.aclFile -and (Test-Path -LiteralPath $rec.aclFile)) -or $rec.sddl)
        if (-not $hasBackup) {
            $bMsg = if ($rec.errors.Count -gt 0) { ($rec.errors -join '; ') } else { '无法生成 ACL 或 SDDL 备份' }
            [void]$changes.failed.Add([ordered]@{ path = $res.path; stage = 'backup'; message = $bMsg })
            continue
        }
        [void]$backupRecords.Add($rec)
    }

    foreach ($rec in $backupRecords) {
        $root = $rec.root
        $rootModified = 0
        $rootFailed = 0
        Write-Stage ("清除授权项: {0}" -f $root)
        foreach ($hit in $rec.hits) {
            if (-not ($hit.sandboxSid -or $hit.everyoneDeny)) { continue }
            $removed = 0
            $err = $null
            $rc = [AclEngine]::RemoveAces((ConvertTo-LongPath $hit.path), [bool]$hit.everyoneDeny, [ref]$removed, [ref]$err)
            if ($rc -eq 0) {
                $changes.removedAces += $removed
                $rootModified += $removed
            } else {
                $rootFailed++
                [void]$changes.failed.Add([ordered]@{ path = $hit.path; stage = 'removeAce'; message = $err })
            }
        }

        $rootHit = @($rec.hits | Where-Object { $_.path -eq $root -and $_.low })
        if ($rootHit.Count -gt 0) {
            Write-Stage ("恢复根目录完整性为 Medium（可继承）: {0}" -f $root)
            $r = Set-Label $root '(OI)(CI)M'
            if ($r.ok) { $changes.labelsFixed++; $rootModified++ }
            else { $rootFailed++; [void]$changes.failed.Add([ordered]@{ path = $root; stage = 'label'; message = $r.message }) }
        }

        try {
            foreach ($file in [System.IO.Directory]::EnumerateFiles((ConvertTo-LongPath $root))) {
                if (Test-Reparse $file) { continue }
                $fInfo = Get-Inspect $file
                if ($fInfo.Error) {
                    $rootFailed++
                    [void]$changes.failed.Add([ordered]@{ path = $fInfo.Path; stage = 'label'; message = $fInfo.Error })
                    continue
                }
                if ($fInfo.Low) {
                    $fr = Set-Label $fInfo.Path 'M'
                    if ($fr.ok) { $changes.labelsFixed++; $rootModified++ }
                    else { $rootFailed++; [void]$changes.failed.Add([ordered]@{ path = $fInfo.Path; stage = 'label'; message = $fr.message }) }
                }
            }
        } catch {
            $rootFailed++
            [void]$changes.failed.Add([ordered]@{ path = $root; stage = 'label'; message = $_.Exception.Message })
        }

        Write-Stage ("复扫根目录，处理显式 Low 标签: {0}" -f $root)
        $again = Scan-Root $root $true
        $remainingLow = @($again.hits | Where-Object { $_.low } | Sort-Object { $_.path.Length })
        foreach ($hit in $remainingLow) {
            if ($hit.path -eq $root) { continue }
            if (-not (Get-Inspect $hit.path).Low) { continue }
            $r = Set-Label $hit.path '(OI)(CI)M'
            if ($r.ok) { $changes.labelsFixed++; $rootModified++ }
            else { $rootFailed++; [void]$changes.failed.Add([ordered]@{ path = $hit.path; stage = 'label'; message = $r.message }) }
        }
        $rec | Add-Member -NotePropertyName modifiedCount -NotePropertyValue $rootModified -Force
        $rec | Add-Member -NotePropertyName failedCount -NotePropertyValue $rootFailed -Force
    }

    $scriptPath = $PSCommandPath
    if (-not $scriptPath) { $scriptPath = $MyInvocation.MyCommand.Path }
    $changes.rollbackCommand = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' + $scriptPath + '" -Action rollback -BackupDir "' + $backupDir + '"'
    $manifest = [ordered]@{
        createdAt = (Get-Date).ToString('o')
        backupDir = $backupDir
        roots = @($backupRecords)
        changes = $changes
    }
    $manifestPath = Join-Path $backupDir 'manifest.json'
    [System.IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Depth 10), (New-Object System.Text.UTF8Encoding($false)))

    return [pscustomobject]@{
        backupDir = $backupDir
        manifest = $manifestPath
        changes = $changes
        roots = @($backupRecords)
    }
}

function Get-RollbackRoot([string]$Base) {
    if (-not $Base) { $Base = Join-Path $env:LOCALAPPDATA 'dsh-lowlabel-fix' }
    $dir = Join-Path $Base 'rollback'
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    return $dir
}

function Get-RootKey([string]$Root) {
    $norm = (ConvertFrom-LongPath $Root).TrimEnd('\').ToLowerInvariant()
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hash = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($norm))
        $hex = -join ($hash | ForEach-Object { $_.ToString('x2') })
        return $hex.Substring(0, 16)
    } finally {
        $sha.Dispose()
    }
}

function Get-RecordDir([string]$Root, [string]$Base) {
    return (Join-Path (Get-RollbackRoot $Base) (Get-RootKey $Root))
}

function Save-RollbackRecords($FixResult, [string]$Base, $VerifyResults) {
    $rollbackRoot = Get-RollbackRoot $Base
    $records = New-Object System.Collections.ArrayList
    $verifyByKey = @{}
    foreach ($vr in @($VerifyResults)) {
        if ($vr -and $vr.path) { $verifyByKey[(Get-RootKey $vr.path)] = $vr }
    }
    $keepTemp = (@($FixResult.changes.failed).Count -gt 0)
    foreach ($rec in @($FixResult.roots)) {
        if (-not $rec -or -not $rec.root) { continue }
        $vr = $verifyByKey[(Get-RootKey $rec.root)]
        $verifiedClean = ($null -ne $vr) -and ($vr.low -eq 0) -and ($vr.sid -eq 0) -and (@($vr.errors).Count -eq 0) -and ($rec.initErrorCount -eq 0)
        if (($rec.modifiedCount -le 0) -or ($rec.failedCount -gt 0) -or (-not $verifiedClean)) {
            $keepTemp = $true
            continue
        }
        $final = Get-RecordDir $rec.root $Base
        $temp = Join-Path $rollbackRoot ('.tmp-' + [guid]::NewGuid().ToString('N'))
        $stagedOld = $null
        $movedNew = $false
        New-Item -ItemType Directory -Path $temp -Force | Out-Null
        try {
            $aclName = $null
            if ($rec.aclFile -and (Test-Path -LiteralPath $rec.aclFile)) {
                Copy-Item -LiteralPath $rec.aclFile -Destination (Join-Path $temp 'root.acl') -Force
                $aclName = 'root.acl'
            }
            $sddlName = $null
            if ($rec.sddlFile -and (Test-Path -LiteralPath $rec.sddlFile)) {
                Copy-Item -LiteralPath $rec.sddlFile -Destination (Join-Path $temp 'root.sddl') -Force
                $sddlName = 'root.sddl'
            } elseif ($rec.sddl) {
                [System.IO.File]::WriteAllText((Join-Path $temp 'root.sddl'), [string]$rec.sddl, (New-Object System.Text.UTF8Encoding($false)))
                $sddlName = 'root.sddl'
            }

            $one = [ordered]@{
                root = $rec.root
                aclFile = $(if ($aclName) { Join-Path $final $aclName } else { $null })
                sddlFile = $(if ($sddlName) { Join-Path $final $sddlName } else { $null })
                sddl = $rec.sddl
                label = $rec.label
                hits = @($rec.hits)
            }
            $manifest = [ordered]@{
                createdAt = (Get-Date).ToString('o')
                backupDir = $final
                roots = @($one)
                changes = $FixResult.changes
            }
            [System.IO.File]::WriteAllText(
                (Join-Path $temp 'manifest.json'),
                ($manifest | ConvertTo-Json -Depth 12),
                (New-Object System.Text.UTF8Encoding($false))
            )

            if (Test-Path -LiteralPath $final) {
                $stagedOld = Join-Path $rollbackRoot ('.old-' + [guid]::NewGuid().ToString('N'))
                [System.IO.Directory]::Move($final, $stagedOld)
            }
            [System.IO.Directory]::Move($temp, $final)
            $movedNew = $true
            if ($stagedOld -and (Test-Path -LiteralPath $stagedOld)) {
                Remove-Item -LiteralPath $stagedOld -Recurse -Force -ErrorAction SilentlyContinue
            }

            [void]$records.Add([pscustomobject]@{
                root = $rec.root
                dir = $final
                createdAt = $manifest.createdAt
                label = $rec.label
            })
        } catch {
            $keepTemp = $true
            if ((-not $movedNew) -and $stagedOld -and (Test-Path -LiteralPath $stagedOld) -and (-not (Test-Path -LiteralPath $final))) {
                try { [System.IO.Directory]::Move($stagedOld, $final) } catch { }
            }
            if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
            [void]$FixResult.changes.failed.Add([ordered]@{ path = $rec.root; stage = 'saveRecord'; message = $_.Exception.Message })
            Write-Stage ("保存回滚记录失败: {0} - {1}" -f $rec.root, $_.Exception.Message)
        }
    }

    $old = $FixResult.backupDir
    if ((-not $keepTemp) -and $old -and (Test-Path -LiteralPath $old)) {
        $oldFull = [System.IO.Path]::GetFullPath($old).TrimEnd('\')
        $rbFull = [System.IO.Path]::GetFullPath($rollbackRoot).TrimEnd('\')
        $isSameOrAncestor = $rbFull.Equals($oldFull, [System.StringComparison]::OrdinalIgnoreCase) -or
            $rbFull.StartsWith($oldFull + '\', [System.StringComparison]::OrdinalIgnoreCase)
        if (-not $isSameOrAncestor) {
            try { Remove-Item -LiteralPath $old -Recurse -Force } catch { }
        }
    }
    return [pscustomobject]@{ records = @($records); keptTemp = $keepTemp }
}

function Get-Records([string]$Base) {
    $rollbackRoot = Get-RollbackRoot $Base
    $items = New-Object System.Collections.ArrayList
    foreach ($dir in @(Get-ChildItem -LiteralPath $rollbackRoot -Directory -Force -ErrorAction SilentlyContinue)) {
        if ($dir.Name -like '.tmp-*' -or $dir.Name -like '.old-*') { continue }
        $manifestPath = Join-Path $dir.FullName 'manifest.json'
        if (-not (Test-Path -LiteralPath $manifestPath)) { continue }
        try {
            $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $rec = @($manifest.roots)[0]
            if (-not $rec) { continue }
            [void]$items.Add([pscustomobject]@{
                root = $rec.root
                dir = $dir.FullName
                createdAt = $manifest.createdAt
                label = $rec.label
                changes = $manifest.changes
            })
        } catch { }
    }
    return @($items | Sort-Object { $_.createdAt } -Descending)
}

function Remove-Record([string]$Root, [string]$Base) {
    $dir = Get-RecordDir $Root $Base
    if (-not (Test-Path -LiteralPath $dir)) { return $false }
    Remove-Item -LiteralPath $dir -Recurse -Force
    $rollbackRoot = Split-Path -Parent $dir
    $baseDir = Split-Path -Parent $rollbackRoot
    if ((Test-Path -LiteralPath $rollbackRoot) -and (@(Get-ChildItem -LiteralPath $rollbackRoot -Force).Count -eq 0)) {
        Remove-Item -LiteralPath $rollbackRoot -Force
    }
    if ((Test-Path -LiteralPath $baseDir) -and (@(Get-ChildItem -LiteralPath $baseDir -Force).Count -eq 0)) {
        Remove-Item -LiteralPath $baseDir -Force
    }
    return $true
}

function Invoke-Rollback([string]$dir) {
    if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { throw "备份目录不存在: $dir" }
    $manifestPath = Join-Path $dir 'manifest.json'
    if (-not (Test-Path -LiteralPath $manifestPath)) { throw "找不到 manifest.json: $manifestPath" }
    $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $rootRecords = @($manifest.roots)
    if ($rootRecords.Count -eq 0 -and $manifest.root) { $rootRecords = @($manifest) }
    if ($rootRecords.Count -eq 0) { throw "回滚记录里没有根目录: $dir" }
    $failed = New-Object System.Collections.ArrayList
    $restored = 0
    foreach ($rec in $rootRecords) {
        Write-Stage ("回滚: {0}" -f $rec.root)
        if ($rec.aclFile -and -not [System.IO.Path]::IsPathRooted([string]$rec.aclFile)) {
            $rec.aclFile = Join-Path $dir $rec.aclFile
        }
        $daclRestored = $false
        if ($rec.sddl) {
            $err = $null
            $rc = [AclEngine]::RestoreSddl((ConvertTo-LongPath $rec.root), $rec.sddl, [ref]$err)
            if ($rc -eq 0) { $daclRestored = $true }
            else { [void]$failed.Add(@{ path = $rec.root; message = "SDDL: $err" }) }
        } elseif ($rec.aclFile -and (Test-Path -LiteralPath $rec.aclFile)) {
            $nativeRoot = Normalize-IcaclsPath $rec.root
            $restoreTarget = Split-Path -Parent $nativeRoot
            if (-not $restoreTarget) { $restoreTarget = $nativeRoot }
            $restoreTarget = Normalize-IcaclsPath $restoreTarget
            $res = Invoke-Icacls @($restoreTarget, '/restore', $rec.aclFile, '/C', '/Q')
            if ($res.exitCode -eq 0) { $daclRestored = $true }
            else { [void]$failed.Add(@{ path = $rec.root; message = $(if ($res.output) { $res.output } else { 'icacls restore failed' }) }) }
        } else {
            [void]$failed.Add(@{ path = $rec.root; message = '回滚记录缺少可用的 SDDL 或 ACL 备份文件' })
        }
        if ($daclRestored) {
            $labelOk = $true
            if ($rec.label -eq 'L') {
                $lbl = Set-Label $rec.root '(OI)(CI)L'
                if (-not $lbl.ok) {
                    $labelOk = $false
                    [void]$failed.Add(@{ path = $rec.root; message = ('label: ' + $lbl.message) })
                }
            }
            if ($labelOk) { $restored++ }
        }
    }
    return [pscustomobject]@{ restored = $restored; failed = @($failed) }
}

function Get-ScanTotals($Results) {
    $dirs = 0; $low = 0; $sid = 0; $inh = 0; $errs = 0; $skipped = 0
    foreach ($r in @($Results)) {
        $dirs += $r.dirs; $low += $r.low; $sid += $r.sid
        $inh += $r.inheritedSid; $errs += @($r.errors).Count; $skipped += $r.skipped
    }
    return [ordered]@{ dirs = $dirs; low = $low; sid = $sid; inheritedSid = $inh; errors = $errs; skipped = $skipped }
}

function Show-TextReport($scanResults, $fixResult, $verifyResults, [string]$mode) {
    Write-Host ''
    Write-Host '============================================================'
    Write-Host (' DSH 工作区完整性检查 / ' + $mode)
    Write-Host '============================================================'
    Write-Host ''
    Write-Host '【一、要改什么】'
    $totalLow = 0
    $totalSid = 0
    foreach ($res in $scanResults) {
        $totalLow += $res.low
        $totalSid += $res.sid
        Write-Host ("根目录: {0}" -f $res.path)
        Write-Host ("  目录数: {0}    Low 标签: {1}    S-1-4 授权: {2}    跳过: {3}" -f $res.dirs, $res.low, $res.sid, $res.skipped)
        $hitDirs = @($res.hits)
        if ($hitDirs.Count -eq 0) {
            Write-Host '  命中: 无'
        } else {
            $shown = 0
            foreach ($hit in $hitDirs) {
                if ($shown -ge 200) { Write-Host ("  ... 另有 {0} 个命中目录未列出" -f ($hitDirs.Count - 200)); break }
                $tags = @()
                if ($hit.low) { $tags += 'Low' }
                if ($hit.sandboxSid) { $tags += 'S-1-4' }
                if ($hit.everyoneDeny) { $tags += 'Everyone-DENY(DC)' }
                Write-Host ("  [{0}] {1}" -f ($tags -join '+'), $hit.path)
                $shown++
            }
        }
        if ($res.errors.Count -gt 0) {
            Write-Host ("  无法读取: {0} 个" -f $res.errors.Count)
            foreach ($e in ($res.errors | Select-Object -First 10)) { Write-Host ("    ! {0}: {1}" -f $e.path, $e.message) }
        }
        Write-Host ''
    }

    if ($fixResult) {
        Write-Host '【二、改了什么】'
        Write-Host ("备份目录: {0}" -f $fixResult.backupDir)
        Write-Host ("清除 S-1-4 / Everyone-DENY ACE: {0} 条" -f $fixResult.changes.removedAces)
        Write-Host ("恢复 Medium 标签: {0} 个目录" -f $fixResult.changes.labelsFixed)
        Write-Host ("失败: {0} 项" -f @($fixResult.changes.failed).Count)
        foreach ($f in (@($fixResult.changes.failed) | Select-Object -First 20)) {
            Write-Host ("  ! [{0}] {1}: {2}" -f $f.stage, $f.path, $f.message)
        }
        Write-Host ''
        Write-Host '回滚命令:'
        Write-Host ('  ' + $fixResult.changes.rollbackCommand)
        Write-Host ''
    }

    if ($verifyResults) {
        Write-Host '【三、校验结果】'
        Write-Host ('{0,-6} {1,-12} {2,-10} {3,-10}' -f '序号', '根目录', 'Low', 'S-1-4')
        $i = 0
        foreach ($res in $verifyResults) {
            $i++
            Write-Host ('{0,-6} {1,-12} {2,-10} {3,-10}' -f $i, (Split-Path $res.path -Leaf), $res.low, $res.sid)
            Write-Host ('       {0}' -f $res.path)
        }
        $vt = Get-ScanTotals $verifyResults
        $st = Get-ScanTotals $scanResults
        $failCount = if ($fixResult) { @($fixResult.changes.failed).Count } else { 0 }
        $passed = ($vt.low -eq 0 -and $vt.sid -eq 0 -and $vt.errors -eq 0 -and $st.errors -eq 0 -and $failCount -eq 0)
        Write-Host ''
        Write-Host ("合计: Low={0}  S-1-4={1}  无法读取={2}  ->  {3}" -f $vt.low, $vt.sid, $vt.errors, $(if ($passed) { '通过' } else { '未通过' }))
    } else {
        $st = Get-ScanTotals $scanResults
        $suffix = if ($st.errors -gt 0) { '  ->  扫描不完整' } else { '' }
        Write-Host ("合计: Low={0}  S-1-4={1}  无法读取={2}{3}" -f $st.low, $st.sid, $st.errors, $suffix)
    }
    Write-Host ''
}

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

$targetRoots = @()
$deepScan = [bool]$Deep
if ($Path -and $Action -notin @('records', 'rollback', 'delete-record')) {
    if (-not (Test-Path -LiteralPath $Path)) { throw "路径不存在: $Path" }
    $targetRoots = @((Resolve-Path -LiteralPath $Path).ProviderPath)
    $deepScan = $true
} elseif ($Path) {
    $targetRoots = @($Path)
} elseif ($Roots) {
    $targetRoots = @($Roots -split '\|' | ForEach-Object { Normalize-IcaclsPath $_.Trim() } | Where-Object { $_ })
} elseif ($Action -in @('scan', 'fix', 'verify')) {
    $targetRoots = @(Get-DefaultRoots)
}

$scanResults = @()
$fixResult = $null
$verifyResults = $null

switch ($Action) {
    'rollback' {
        Write-Stage '开始回滚'
        $recordDir = $BackupDir
        if (-not $recordDir -and $Path) { $recordDir = Get-RecordDir $Path $null }
        if (-not $recordDir) { throw 'rollback 需要 -Path <工作区根目录> 或 -BackupDir <回滚记录目录>' }
        $rb = Invoke-Rollback $recordDir
        $obj = [ordered]@{ ok = (@($rb.failed).Count -eq 0); action = 'rollback'; recordDir = $recordDir; restored = $rb.restored; failed = @($rb.failed); elapsedMs = (Now-Ms) }
    }
    'records' {
        $recs = @(Get-Records $BackupDir)
        $obj = [ordered]@{
            ok = $true
            action = 'records'
            records = @($recs | ForEach-Object {
                [ordered]@{ root = $_.root; dir = $_.dir; createdAt = $_.createdAt; label = $_.label }
            })
            elapsedMs = (Now-Ms)
        }
    }
    'delete-record' {
        if (-not $Path) { throw 'delete-record 需要 -Path <工作区根目录>' }
        $removed = Remove-Record $Path $BackupDir
        $obj = [ordered]@{ ok = $true; action = 'delete-record'; path = $Path; removed = $removed; elapsedMs = (Now-Ms) }
    }
    'scan' {
        Write-Stage ('开始扫描，共 {0} 个根目录' -f $targetRoots.Count)
        $scanResults = @(Invoke-Scan $targetRoots $deepScan)
        $t = Get-ScanTotals $scanResults
        $obj = [ordered]@{
            ok = ($t.errors -eq 0)
            action = 'scan'
            mode = $(if ($Apply) { 'apply' } else { 'dry-run' })
            path = $Path
            roots = @($scanResults | ForEach-Object {
                [ordered]@{ path = $_.path; dirs = $_.dirs; low = $_.low; sid = $_.sid; inheritedSid = $_.inheritedSid; skipped = $_.skipped; elapsedMs = $_.elapsedMs; hits = @($_.hits); errors = @($_.errors) }
            })
            totals = $t
            elapsedMs = (Now-Ms)
        }
        if (-not $Json) { Show-TextReport $scanResults $null $null '扫描（只读）' }
    }
    'fix' {
        if (-not $Apply) { throw 'fix 需要 -Apply（默认只读）' }
        Write-Stage ('开始扫描，共 {0} 个根目录' -f $targetRoots.Count)
        $scanResults = @(Invoke-Scan $targetRoots $deepScan)
        $st = Get-ScanTotals $scanResults
        $hitCount = 0
        foreach ($r in $scanResults) { $hitCount += @($r.hits).Count }
        if ($hitCount -eq 0) {
            if (-not $Json) { Show-TextReport $scanResults $null $null '修复（无需修改）' }
            $obj = [ordered]@{ ok = ($st.errors -eq 0); action = 'fix'; mode = 'apply'; roots = @($scanResults); totals = $st; message = $(if ($st.errors -gt 0) { '扫描未完整完成，存在无法读取的目录' } else { '未发现需要修复的目录' }); elapsedMs = (Now-Ms) }
        } else {
            $fixResult = Invoke-Fix $targetRoots $scanResults $BackupDir
            Write-Stage '修复完成，开始校验'
            $verifyResults = @(Invoke-Scan $targetRoots $true)
            $vt = Get-ScanTotals $verifyResults
            $saved = Save-RollbackRecords $fixResult $BackupDir $verifyResults
            $fixResult | Add-Member -NotePropertyName records -NotePropertyValue @($saved.records) -Force
            if (-not $saved.keptTemp) {
                $fixResult.backupDir = Get-RollbackRoot $BackupDir
                if (@($fixResult.records).Count -gt 0) {
                    $first = @($fixResult.records)[0]
                    if ($BackupDir) {
                        $fixResult.changes.rollbackCommand = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -Action rollback -BackupDir "' + $first.dir + '"'
                    } else {
                        $fixResult.changes.rollbackCommand = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -Action rollback -Path "' + $first.root + '"'
                    }
                }
            }
            if (-not $Json) { Show-TextReport $scanResults $fixResult $verifyResults '修复（已应用）' }
            $obj = [ordered]@{
                ok = ($vt.low -eq 0 -and $vt.sid -eq 0 -and $vt.errors -eq 0 -and $st.errors -eq 0 -and @($fixResult.changes.failed).Count -eq 0)
                action = 'fix'
                mode = 'apply'
                path = $Path
                roots = @($scanResults)
                backup = $fixResult
                verify = [ordered]@{ low = $vt.low; sid = $vt.sid; inheritedSid = $vt.inheritedSid; errors = $vt.errors; roots = @($verifyResults) }
                elapsedMs = (Now-Ms)
            }
        }
    }
    'verify' {
        Write-Stage ('开始校验，共 {0} 个根目录' -f $targetRoots.Count)
        $verifyResults = @(Invoke-Scan $targetRoots $true)
        $vt = Get-ScanTotals $verifyResults
        if (-not $Json) { Show-TextReport $verifyResults $null $verifyResults '校验' }
        $obj = [ordered]@{ ok = ($vt.low -eq 0 -and $vt.sid -eq 0 -and $vt.errors -eq 0); action = 'verify'; roots = @($verifyResults); totals = [ordered]@{ low = $vt.low; sid = $vt.sid; inheritedSid = $vt.inheritedSid; errors = $vt.errors }; elapsedMs = (Now-Ms) }
    }
}

if ($Json) {
    $jsonText = $obj | ConvertTo-Json -Depth 12
    [Console]::Out.WriteLine($jsonText)
}
