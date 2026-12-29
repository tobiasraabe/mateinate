#Requires -Version 5.1
<#
.SYNOPSIS
    Builds the Windows release artifacts for Mateinate:
      dist/Mateinate-<version>-windows-x64.zip         portable (mateinate.exe, README.md, LICENSE)
      dist/Mateinate-<version>-windows-x64-setup.exe   Inno Setup per-user installer (unsigned)

.DESCRIPTION
    Runs `blood build` (Blood must be on PATH), zips the portable files and compiles
    packaging/windows/mateinate.iss with Inno Setup 6 (ISCC.exe). ISCC is looked up via
    -Iscc, PATH, or the standard per-machine/per-user install locations.

.EXAMPLE
    pwsh -File packaging/windows/package.ps1 -Version 0.1.0
#>
[CmdletBinding()]
param(
    [string]$Version = "",
    [string]$RepoRoot = "",
    [string]$DistDir = "",
    [string]$Iscc = ""
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($RepoRoot)) {
    $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
}
if ([string]::IsNullOrWhiteSpace($DistDir)) {
    $DistDir = Join-Path $RepoRoot "dist"
}
if ([string]::IsNullOrWhiteSpace($Version)) {
    # Read the package version from package.blood (first top-level `version: "..."`).
    $manifest = Get-Content -LiteralPath (Join-Path $RepoRoot "package.blood") -Raw
    if ($manifest -notmatch '(?m)^\s*version:\s*"([^"]+)"') {
        throw "Could not read version from package.blood"
    }
    $Version = $Matches[1]
}
if ($Version -notmatch '^\d+\.\d+\.\d+$') {
    throw "Invalid version '$Version' (expected X.Y.Z)"
}

$outDir = Join-Path $RepoRoot "out\windows"
if (Test-Path -LiteralPath $outDir) { Remove-Item -LiteralPath $outDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
New-Item -ItemType Directory -Force -Path $DistDir | Out-Null

$exePath = Join-Path $outDir "mateinate.exe"
Write-Host "==> blood build -o $exePath"
& blood build -o $exePath
if ($LASTEXITCODE -ne 0) { throw "blood build failed with exit code $LASTEXITCODE" }
if (-not (Test-Path -LiteralPath $exePath)) { throw "Missing built executable: $exePath" }

# ---------------------------------------------------------------- portable zip
$portableStage = Join-Path $outDir "portable"
New-Item -ItemType Directory -Force -Path $portableStage | Out-Null
Copy-Item -LiteralPath $exePath -Destination (Join-Path $portableStage "mateinate.exe")
Copy-Item -LiteralPath (Join-Path $RepoRoot "README.md") -Destination (Join-Path $portableStage "README.md")
Copy-Item -LiteralPath (Join-Path $RepoRoot "LICENSE") -Destination (Join-Path $portableStage "LICENSE")

$zipPath = Join-Path $DistDir "Mateinate-$Version-windows-x64.zip"
if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
Compress-Archive -Path (Join-Path $portableStage "*") -DestinationPath $zipPath -CompressionLevel Optimal
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    $entries = @($zip.Entries | ForEach-Object { $_.FullName } | Sort-Object)
} finally {
    $zip.Dispose()
}
$expectedEntries = @("LICENSE", "mateinate.exe", "README.md")
if (($entries -join "|") -ne ($expectedEntries -join "|")) {
    throw "Unexpected portable zip entries: $($entries -join ', ')"
}

# ---------------------------------------------------------------- Inno Setup
function Find-Iscc {
    param([string]$Explicit)
    if (-not [string]::IsNullOrWhiteSpace($Explicit)) {
        if (Test-Path -LiteralPath $Explicit) { return $Explicit }
        throw "ISCC not found at -Iscc '$Explicit'"
    }
    $cmd = Get-Command "iscc.exe" -ErrorAction SilentlyContinue
    if ($null -ne $cmd) { return $cmd.Source }
    $candidates = @(
        (Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"),
        (Join-Path $env:ProgramFiles "Inno Setup 6\ISCC.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe")
    )
    foreach ($candidate in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate)) {
            return $candidate
        }
    }
    throw "Inno Setup 6 (ISCC.exe) not found. Install it or pass -Iscc <path>."
}

$isccPath = Find-Iscc -Explicit $Iscc
$issPath = Join-Path $PSScriptRoot "mateinate.iss"
$setupPath = Join-Path $DistDir "Mateinate-$Version-windows-x64-setup.exe"
if (Test-Path -LiteralPath $setupPath) { Remove-Item -LiteralPath $setupPath -Force }

Write-Host "==> $isccPath $issPath"
& $isccPath "/DAppVersion=$Version" "/DRepoRoot=$RepoRoot" "/DBuildDir=$outDir" "/DDistDir=$DistDir" $issPath
if ($LASTEXITCODE -ne 0) { throw "ISCC failed with exit code $LASTEXITCODE" }
if (-not (Test-Path -LiteralPath $setupPath)) { throw "Missing installer output: $setupPath" }

# ---------------------------------------------------------------- summary
foreach ($file in @($zipPath, $setupPath)) {
    $item = Get-Item -LiteralPath $file
    $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
    Write-Host ("{0,-58} {1,10} bytes  sha256={2}" -f $item.Name, $item.Length, $hash)
}
