<#
.SYNOPSIS
    Creates a clean, standalone portable distribution package (.zip) for Clavis SSH Manager.

.DESCRIPTION
    Builds (if necessary) and packages Clavis as a self-contained portable application.
    The resulting archive contains all necessary binaries, DLLs, assets, launcher batch script,
    and portable readme documentation.

.PARAMETER OutputDir
    Destination directory for the package (defaults to '<repoRoot>\dist').

.PARAMETER ForceRebuild
    Forces a fresh 'flutter build windows --release' even if Release folder already exists.

.PARAMETER AppVersion
    Version string for the package. If omitted, parsed automatically from pubspec.yaml.

.PARAMETER NoZip
    If specified, creates the staged directory without compressing into .zip.

.EXAMPLE
    .\build_portable.ps1
    .\build_portable.ps1 -ForceRebuild
    .\build_portable.ps1 -OutputDir "C:\Releases"
#>

[CmdletBinding()]
param(
    [string]$OutputDir = "",
    [switch]$ForceRebuild,
    [string]$AppVersion = "",
    [switch]$NoZip
)

$ErrorActionPreference = "Stop"

function Write-Step {
    param([string]$Message)
    Write-Host "`n[+] $Message" -ForegroundColor Cyan
}

function Write-Success {
    param([string]$Message)
    Write-Host "[OK] $Message" -ForegroundColor Green
}

function Write-Warn {
    param([string]$Message)
    Write-Host "[WARN] $Message" -ForegroundColor Yellow
}

function Write-Fail {
    param([string]$Message)
    Write-Host "[ERROR] $Message" -ForegroundColor Red
}

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot  = Resolve-Path (Join-Path $ScriptDir "..")

if ([string]::IsNullOrWhiteSpace($OutputDir)) {
    $OutputDir = Join-Path $RepoRoot "dist"
}

# 1. Determine App Version from pubspec.yaml if not provided
if ([string]::IsNullOrWhiteSpace($AppVersion)) {
    $PubspecPath = Join-Path $RepoRoot "pubspec.yaml"
    if (Test-Path $PubspecPath) {
        $PubspecContent = Get-Content $PubspecPath -Raw
        if ($PubspecContent -match 'version:\s*([0-9]+\.[0-9]+\.[0-9]+)') {
            $AppVersion = $matches[1]
        }
    }
}
if ([string]::IsNullOrWhiteSpace($AppVersion)) {
    $AppVersion = "1.1.0"
}

Write-Host "==========================================================" -ForegroundColor Magenta
Write-Host "    Clavis SSH Manager - Portable Packager v$AppVersion   " -ForegroundColor Magenta
Write-Host "==========================================================" -ForegroundColor Magenta
Write-Host "Repository Root: $RepoRoot"
Write-Host "Output Directory: $OutputDir"

# 2. Check / Build Release Directory
$ReleaseDir = Join-Path $RepoRoot "build\windows\x64\runner\Release"
$ClavisExe  = Join-Path $ReleaseDir "clavis.exe"

$NeedsBuild = $ForceRebuild -or -not (Test-Path $ClavisExe)

if ($NeedsBuild) {
    Write-Step "Building Windows Release binary with Flutter..."
    $FlutterCmd = Get-Command flutter.bat, flutter -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $FlutterCmd) {
        Write-Fail "Flutter SDK was not found in PATH. Please install Flutter or run from a Flutter environment."
        exit 1
    }

    Push-Location $RepoRoot
    try {
        & $FlutterCmd.Source build windows --release
        if ($LASTEXITCODE -ne 0) {
            Write-Fail "Flutter release build failed with exit code $LASTEXITCODE."
            exit $LASTEXITCODE
        }
    }
    finally {
        Pop-Location
    }
} else {
    Write-Success "Found existing release build at: $ReleaseDir"
}

if (-not (Test-Path $ClavisExe)) {
    Write-Fail "Release executable not found at '$ClavisExe'. Aborting packaging."
    exit 1
}

# 3. Create Staging Directory
if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

$StageFolderName = "Clavis_v$AppVersion`_portable"
$StageDir = Join-Path $OutputDir $StageFolderName

if (Test-Path $StageDir) {
    Write-Step "Cleaning previous staging folder: $StageDir"
    Remove-Item -Path $StageDir -Recurse -Force
}
New-Item -ItemType Directory -Path $StageDir -Force | Out-Null

Write-Step "Copying release files to staging directory..."
Copy-Item -Path (Join-Path $ReleaseDir "*") -Destination $StageDir -Recurse -Force

# 4. Add Portable Launcher Script
$LauncherContent = @"
@echo off
setlocal
cd /d "%~dp0"
start "" "%~dp0clavis.exe" %*
"@
$LauncherPath = Join-Path $StageDir "Clavis.bat"
Set-Content -Path $LauncherPath -Value $LauncherContent -Encoding Ascii

# 5. Add Portable README
$ReadmeContent = @"
================================================================================
                           CLAVIS SSH MANAGER (PORTABLE)
================================================================================
Version: $AppVersion
Architecture: x64 Windows
Website: https://github.com/vaxxron/Clavis

QUICK START:
  - Double-click 'clavis.exe' or 'Clavis.bat' to launch.
  - No administrative privileges or installation required.

REQUIREMENTS:
  - 64-bit Windows 10 / 11 (or Windows Server 2019+)
  - Microsoft Edge WebView2 Runtime (pre-installed on Windows 10/11)

FEATURES:
  - Fast, secure SSH, SFTP, and port-forwarding tunnel manager
  - Built-in secure credential storage
  - Clean, modern UI with tabbed terminals

FILES:
  clavis.exe             - Main application binary
  Clavis.bat             - Convenience launch script
  flutter_windows.dll    - Flutter desktop runtime
  data\                  - Application assets, fonts, and shaders
  *.dll                  - Native plugin libraries

================================================================================
"@
$ReadmePath = Join-Path $StageDir "README_PORTABLE.txt"
Set-Content -Path $ReadmePath -Value $ReadmeContent -Encoding UTF8

Write-Success "Portable directory staged at: $StageDir"

# 6. Compress into .zip
if (-not $NoZip) {
    $ZipFilename = "$StageFolderName.zip"
    $ZipPath     = Join-Path $OutputDir $ZipFilename

    if (Test-Path $ZipPath) {
        Remove-Item -Path $ZipPath -Force
    }

    Write-Step "Compressing portable bundle into $ZipFilename..."
    
    # Use .NET ZipFile for reliability and speed
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory(
        $StageDir,
        $ZipPath,
        [System.IO.Compression.CompressionLevel]::Optimal,
        $false
    )

    if (Test-Path $ZipPath) {
        $ZipItem = Get-Item $ZipPath
        $ZipHash = (Get-FileHash -Path $ZipPath -Algorithm SHA256).Hash
        $ZipSizeMb = [math]::Round($ZipItem.Length / 1MB, 2)

        Write-Host ""
        Write-Host "==========================================================" -ForegroundColor Green
        Write-Host "       PORTABLE PACKAGE CREATED SUCCESSFULLY!             " -ForegroundColor Green
        Write-Host "==========================================================" -ForegroundColor Green
        Write-Host "  File:    $($ZipItem.FullName)"
        Write-Host "  Size:    $ZipSizeMb MB ($($ZipItem.Length) bytes)"
        Write-Host "  SHA256:  $ZipHash"
        Write-Host "==========================================================" -ForegroundColor Green
    } else {
        Write-Fail "Failed to generate zip file."
        exit 1
    }
}

return $StageDir
