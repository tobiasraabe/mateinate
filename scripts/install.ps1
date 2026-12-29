#Requires -Version 5.1
<#
.SYNOPSIS
    Per-user installer for Mateinate on Windows (x64). Works in Windows PowerShell 5.1 and PowerShell 7.

.DESCRIPTION
    Downloads the official Mateinate setup executable from GitHub Releases, verifies its
    SHA-256 against the release's SHA256SUMS.txt (fail-closed, before running anything), and
    runs the Inno Setup installer silently as the current user: no admin rights, no UAC.

    One-liner (run in Windows PowerShell 5.1 or PowerShell 7):

        irm https://github.com/tobiasraabe/mateinate/releases/latest/download/install.ps1 | iex

    `irm | iex` cannot pass arguments, so configure it with environment variables:

        $env:MATEINATE_VERSION = "0.1.0"          # default: latest release
        $env:MATEINATE_INSTALL_DIR = "D:\Apps\Mateinate"
        $env:MATEINATE_NO_AUTOSTART = "1"         # do not start Mateinate when signing in
        $env:MATEINATE_UNINSTALL = "1"            # uninstall instead of installing
        irm https://github.com/tobiasraabe/mateinate/releases/latest/download/install.ps1 | iex

    Or save this file and run it with parameters:

        .\install.ps1 [-Version 0.1.0] [-InstallDir <dir>] [-NoAutostart] [-Autostart]
                      [-Uninstall] [-ReleaseBaseUrl <url>]

    Options:
      -Version <X.Y.Z>       Install a specific release instead of the latest one.
                             (env: MATEINATE_VERSION; a leading "v" is accepted.)
      -InstallDir <dir>      Install directory. Default: %LOCALAPPDATA%\Programs\Mateinate.
                             (env: MATEINATE_INSTALL_DIR.)
      -Autostart             Force the "Start Mateinate when I sign in" HKCU Run entry on.
                             (env: MATEINATE_AUTOSTART=1.)
      -NoAutostart           Do not start Mateinate at sign-in. (env: MATEINATE_NO_AUTOSTART=1.)
      -Uninstall             Run the registered per-user uninstaller and exit.
                             (env: MATEINATE_UNINSTALL=1.)
      -ReleaseBaseUrl <url>  Override https://github.com/tobiasraabe/mateinate/releases
                             (mirrors or local testing). SHA-256 verification always stays on.
                             (env: MATEINATE_RELEASE_BASE_URL.)

    Autostart policy: a fresh install turns autostart ON by default, matching the setup
    wizard's checked "Start Mateinate when I sign in" task. On an upgrade the existing choice
    is kept unless -Autostart or -NoAutostart is passed. Silent installs never launch the app.
    A running Mateinate, including one hidden in the notification area, is closed cleanly by
    the installer/uninstaller before files are replaced or removed.

.NOTES
    The setup programme is unsigned. Windows SmartScreen may warn about an unknown publisher
    when run interactively; this script runs it with /VERYSILENT after verifying the checksum.
#>
[CmdletBinding()]
param(
    [string]$Version = $env:MATEINATE_VERSION,
    [string]$InstallDir = $env:MATEINATE_INSTALL_DIR,
    [string]$ReleaseBaseUrl = $(if ($env:MATEINATE_RELEASE_BASE_URL) { $env:MATEINATE_RELEASE_BASE_URL } else { 'https://github.com/tobiasraabe/mateinate/releases' }),
    [switch]$Autostart = [bool]($env:MATEINATE_AUTOSTART -match '^(1|true|yes|on)$'),
    [switch]$NoAutostart = [bool]($env:MATEINATE_NO_AUTOSTART -match '^(1|true|yes|on)$'),
    [switch]$Uninstall = [bool]($env:MATEINATE_UNINSTALL -match '^(1|true|yes|on)$')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Keep in sync with packaging/windows/mateinate.iss (AppId) and the HKCU Run value name.
$script:AppName = 'Mateinate'
$script:AppId = '{89DFB33A-39D9-4AD6-9273-97C04BC87C25}'
$script:RunKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$script:UninstallKeyPaths = @(
    "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$($script:AppId)_is1",
    "HKCU:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$($script:AppId)_is1"
)

# Windows PowerShell 5.1 defaults to older TLS on some machines; GitHub requires TLS 1.2+.
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch {
    # Newer .NET runtimes may not allow changing this; their defaults are already fine.
}

function Get-FileSha256Lower {
    param([Parameter(Mandatory = $true)][string]$LiteralPath)
    return (Get-FileHash -LiteralPath $LiteralPath -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-ManifestSha256 {
    <#
      Returns the lowercase SHA-256 for FileName from SHA256SUMS.txt content, failing closed when
      the entry is missing, malformed, or duplicated with conflicting digests.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Content,
        [Parameter(Mandatory = $true)][string]$FileName
    )
    $found = $null
    foreach ($rawLine in ($Content -split "`r?`n")) {
        $line = $rawLine.Trim()
        if ($line.Length -eq 0 -or $line.StartsWith('#')) { continue }
        if ($line -notmatch '^([0-9a-fA-F]{64}) [ *](.+)$') { continue }
        $digest = $Matches[1].ToLowerInvariant()
        $name = $Matches[2].Trim()
        if (-not [string]::Equals($name, $FileName, [System.StringComparison]::Ordinal)) { continue }
        if ($null -ne $found -and $found -ne $digest) {
            throw "Fail-closed checksum verification: conflicting SHA-256 entries for '$FileName' in SHA256SUMS.txt."
        }
        $found = $digest
    }
    if ($null -eq $found) {
        throw "Fail-closed checksum verification: SHA256SUMS.txt has no valid entry for '$FileName'."
    }
    return $found
}

function Get-LatestVersionFromManifest {
    param([Parameter(Mandatory = $true)][string]$Content)
    $best = $null
    $bestText = $null
    foreach ($rawLine in ($Content -split "`r?`n")) {
        $line = $rawLine.Trim()
        if ($line -notmatch '^[0-9a-fA-F]{64} [ *]Mateinate-([0-9]+\.[0-9]+\.[0-9]+)-windows-x64-setup\.exe$') { continue }
        $text = $Matches[1]
        $parsed = [version]$text
        if ($null -eq $best -or $parsed -gt $best) {
            $best = $parsed
            $bestText = $text
        }
    }
    if ($null -eq $bestText) {
        throw 'Could not determine the latest Mateinate version from SHA256SUMS.txt (no Windows setup asset listed).'
    }
    return $bestText
}

function Resolve-MateinateVersion {
    param([string]$Requested, [string]$ChecksumsContent)
    if ([string]::IsNullOrWhiteSpace($Requested) -or $Requested.Trim() -eq 'latest') {
        return Get-LatestVersionFromManifest -Content $ChecksumsContent
    }
    $v = $Requested.Trim()
    if ($v.StartsWith('v') -or $v.StartsWith('V')) { $v = $v.Substring(1) }
    if ($v -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') {
        throw "Invalid version '$Requested' (expected X.Y.Z, e.g. 0.1.0)."
    }
    return $v
}

function Resolve-UserPath {
    param([Parameter(Mandatory = $true)][string]$Path)
    $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if ($resolved.StartsWith('\\?\')) { return $resolved }
    return [System.IO.Path]::GetFullPath($resolved)
}

function Get-MateinateUninstallInfo {
    foreach ($key in $script:UninstallKeyPaths) {
        if (-not (Test-Path -LiteralPath $key)) { continue }
        $props = Get-ItemProperty -LiteralPath $key
        $info = [ordered]@{
            Key             = $key
            UninstallString = $null
            InstallLocation = $null
            DisplayVersion  = $null
        }
        foreach ($name in @('UninstallString', 'InstallLocation', 'DisplayVersion')) {
            $prop = $props.PSObject.Properties[$name]
            if ($null -ne $prop -and $null -ne $prop.Value) { $info[$name] = [string]$prop.Value }
        }
        return [pscustomobject]$info
    }
    return $null
}

function ConvertTo-ExecutablePath {
    param([Parameter(Mandatory = $true)][string]$CommandLine)
    $s = $CommandLine.Trim()
    if ($s.StartsWith('"')) {
        $end = $s.IndexOf('"', 1)
        if ($end -gt 1) { return $s.Substring(1, $end - 1) }
    }
    if (Test-Path -LiteralPath $s) { return $s }
    $m = [regex]::Match($s, '^(.+?\.exe)(\s|$)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if ($m.Success) { return $m.Groups[1].Value }
    return $s
}

function Invoke-MateinateUninstall {
    $info = Get-MateinateUninstallInfo
    $uninstaller = $null
    if ($null -ne $info) {
        if (-not [string]::IsNullOrWhiteSpace($info.UninstallString)) {
            $candidate = ConvertTo-ExecutablePath -CommandLine $info.UninstallString
            if (Test-Path -LiteralPath $candidate) { $uninstaller = $candidate }
        }
        if ($null -eq $uninstaller -and -not [string]::IsNullOrWhiteSpace($info.InstallLocation)) {
            $candidate = Join-Path $info.InstallLocation 'unins000.exe'
            if (Test-Path -LiteralPath $candidate) { $uninstaller = $candidate }
        }
    }
    if ($null -eq $uninstaller) {
        $dir = if (-not [string]::IsNullOrWhiteSpace($InstallDir)) { Resolve-UserPath -Path $InstallDir } else { Join-Path $env:LOCALAPPDATA 'Programs\Mateinate' }
        $candidate = Join-Path $dir 'unins000.exe'
        if (Test-Path -LiteralPath $candidate) { $uninstaller = $candidate }
    }
    if ($null -eq $uninstaller -or -not (Test-Path -LiteralPath $uninstaller)) {
        Write-Host 'Mateinate is not installed for the current user (no uninstaller found). Nothing to do.'
        return
    }

    Write-Host "Uninstalling Mateinate via $uninstaller ..."
    $proc = Start-Process -FilePath $uninstaller -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-' -Wait -PassThru
    if ($proc.ExitCode -ne 0) {
        throw "Mateinate uninstaller exited with code $($proc.ExitCode)."
    }
    Start-Sleep -Milliseconds 500
    if ($null -ne (Get-MateinateUninstallInfo)) {
        Write-Warning "The uninstaller finished but Mateinate is still listed at $($info.Key). Check $env:LOCALAPPDATA\Programs\Mateinate or run the uninstaller again."
    } else {
        Write-Host 'Mateinate was uninstalled.'
    }
}

if ($Autostart -and $NoAutostart) {
    throw 'Pass only one of -Autostart or -NoAutostart (MATEINATE_AUTOSTART / MATEINATE_NO_AUTOSTART).'
}

if ($Uninstall) {
    Invoke-MateinateUninstall
    return
}

# ----------------------------------------------------------------------------- resolve release
$base = $ReleaseBaseUrl.Trim().TrimEnd('/')
if ($base -notmatch '^https?://') { throw "ReleaseBaseUrl must start with https:// (or http:// for local testing): '$base'" }

$requestedVersion = $null
if (-not [string]::IsNullOrWhiteSpace($Version) -and $Version.Trim() -ne 'latest') {
    $requestedVersion = Resolve-MateinateVersion -Requested $Version -ChecksumsContent ''
}

$tmpRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("mateinate-install-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmpRoot -Force | Out-Null
try {
    $checksumsPath = Join-Path $tmpRoot 'SHA256SUMS.txt'
    if ($null -eq $requestedVersion) {
        $checksumsUrl = "$base/latest/download/SHA256SUMS.txt"
    } else {
        $checksumsUrl = "$base/download/v$requestedVersion/SHA256SUMS.txt"
    }
    Write-Host "Fetching release checksums: $checksumsUrl"
    Invoke-WebRequest -UseBasicParsing -Uri $checksumsUrl -OutFile $checksumsPath
    $checksumsText = [System.IO.File]::ReadAllText($checksumsPath)

    $resolvedVersion = Resolve-MateinateVersion -Requested $Version -ChecksumsContent $checksumsText
    $assetName = "Mateinate-$resolvedVersion-windows-x64-setup.exe"
    $expectedSha = Get-ManifestSha256 -Content $checksumsText -FileName $assetName

    $assetUrl = "$base/download/v$resolvedVersion/$assetName"
    $setupPath = Join-Path $tmpRoot $assetName
    Write-Host "Downloading Mateinate $resolvedVersion (Windows x64 setup)..."
    Invoke-WebRequest -UseBasicParsing -Uri $assetUrl -OutFile $setupPath

    $actualSha = Get-FileSha256Lower -LiteralPath $setupPath
    if ($actualSha -ne $expectedSha) {
        throw "SHA-256 mismatch for ${assetName}: expected $expectedSha, got $actualSha. Refusing to run the installer."
    }
    Write-Host "Verified SHA-256: $actualSha"

    # ------------------------------------------------------------------------- install
    $existing = Get-MateinateUninstallInfo
    $runProps = Get-ItemProperty -LiteralPath $script:RunKey -Name $script:AppName -ErrorAction SilentlyContinue
    $hasRunValue = $false
    if ($null -ne $runProps) {
        $runProp = $runProps.PSObject.Properties[$script:AppName]
        $hasRunValue = ($null -ne $runProp -and -not [string]::IsNullOrWhiteSpace([string]$runProp.Value))
    }

    if ($Autostart) {
        $wantAutostart = $true
    } elseif ($NoAutostart) {
        $wantAutostart = $false
    } elseif ($null -ne $existing) {
        # Upgrade: keep whatever the user chose previously.
        $wantAutostart = $hasRunValue
    } else {
        # Fresh install: match the wizard's default (task checked).
        $wantAutostart = $true
    }

    $tasks = if ($wantAutostart) { 'autostart,!desktopicon' } else { '!autostart,!desktopicon' }
    $logPath = Join-Path $tmpRoot 'setup.log'
    $argList = @(
        '/CURRENTUSER',
        '/VERYSILENT',
        '/SUPPRESSMSGBOXES',
        '/NORESTART',
        '/SP-',
        '/CLOSEAPPLICATIONS',
        '/FORCECLOSEAPPLICATIONS',
        "/MERGETASKS=$tasks",
        "/LOG=`"$logPath`""
    )
    $resolvedInstallDir = $null
    if (-not [string]::IsNullOrWhiteSpace($InstallDir)) {
        $resolvedInstallDir = Resolve-UserPath -Path $InstallDir
        $argList += "/DIR=`"$resolvedInstallDir`""
    }

    Write-Host "Installing Mateinate $resolvedVersion for the current user (no admin required)..."
    $proc = Start-Process -FilePath $setupPath -ArgumentList ($argList -join ' ') -Wait -PassThru
    if ($proc.ExitCode -ne 0) {
        $tail = ''
        if (Test-Path -LiteralPath $logPath) {
            try { $tail = ((Get-Content -LiteralPath $logPath -Tail 15) -join [Environment]::NewLine) } catch { $tail = '' }
        }
        throw "Mateinate setup failed with exit code $($proc.ExitCode)." + $(if ($tail) { "`n--- setup.log (tail) ---`n$tail" } else { '' })
    }

    $installed = Get-MateinateUninstallInfo
    if ($null -eq $installed) {
        throw 'Setup reported success but no per-user uninstall entry was registered.'
    }
    $location = if (-not [string]::IsNullOrWhiteSpace($installed.InstallLocation)) { $installed.InstallLocation } elseif ($resolvedInstallDir) { $resolvedInstallDir } else { Join-Path $env:LOCALAPPDATA 'Programs\Mateinate' }
    $installedVersion = if (-not [string]::IsNullOrWhiteSpace($installed.DisplayVersion)) { $installed.DisplayVersion } else { $resolvedVersion }

    # Enforce the requested autostart state. Inno writes the Run value for the selected task, but
    # deselecting the task during an upgrade does not remove a value left by an earlier install.
    if ($wantAutostart) {
        $exeForRun = '"' + (Join-Path $location.TrimEnd('\') 'mateinate.exe') + '"'
        if (-not (Test-Path -LiteralPath $script:RunKey)) {
            $null = New-Item -Path $script:RunKey
        }
        $null = New-ItemProperty -LiteralPath $script:RunKey -Name $script:AppName -Value $exeForRun -PropertyType String -Force
    } else {
        $staleRun = Get-ItemProperty -LiteralPath $script:RunKey -Name $script:AppName -ErrorAction SilentlyContinue
        if ($null -ne $staleRun -and $null -ne $staleRun.PSObject.Properties[$script:AppName]) {
            Remove-ItemProperty -LiteralPath $script:RunKey -Name $script:AppName
        }
    }

    Write-Host ''
    Write-Host "Mateinate $installedVersion installed to: $location"
    Write-Host "  Start Menu shortcut: created"
    if ($wantAutostart) {
        Write-Host "  Autostart:           on (HKCU Run value '$($script:AppName)')"
    } else {
        Write-Host '  Autostart:           off'
    }
    Write-Host '  Uninstall:           Apps & Features, or re-run this script with MATEINATE_UNINSTALL=1 / -Uninstall'
    Write-Host 'Silent install: Mateinate was not launched. Start it from the Start Menu.'
} finally {
    if (Test-Path -LiteralPath $tmpRoot) {
        Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
