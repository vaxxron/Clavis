<#
.SYNOPSIS
    Automated build and packaging pipeline for Clavis Windows Installer and Portable Distribution.

.DESCRIPTION
    1. Verifies or triggers 'flutter build windows --release'.
    2. Searches for Inno Setup compiler (ISCC.exe) across PATH, Program Files, LocalAppData, and Registry.
    3. Compiles the modern Inno Setup installer 'ClavisSetup_v<version>.exe'.
    4. Packages the portable distribution 'Clavis_v<version>_portable.zip'.
    5. Verifies all deliverables and prints checksums.

.PARAMETER ForceRebuild
    Re-runs 'flutter build windows --release' even if the release directory exists.

.PARAMETER SkipBuild
    Fails if the release build does not already exist without attempting to run flutter.

.PARAMETER NoPortable
    Skips building the portable zip archive and only creates the Inno Setup installer.

.PARAMETER PortableOnly
    Skips Inno Setup installer compilation and only creates the portable zip distribution.

.PARAMETER OutputDir
    Custom output directory for release artifacts (defaults to '<repoRoot>\dist').

.PARAMETER AppVersion
    Version string for the release (defaults to version from 'pubspec.yaml').

.PARAMETER IsccPath
    Explicit path to ISCC.exe (Inno Setup Compiler).

.EXAMPLE
    .\build_installer.ps1
    .\build_installer.ps1 -ForceRebuild
    .\build_installer.ps1 -OutputDir "C:\Releases" -NoPortable
#>

[CmdletBinding()]
param(
    [switch]$ForceRebuild,
    [switch]$SkipBuild,
    [switch]$NoPortable,
    [switch]$PortableOnly,
    [string]$OutputDir = "",
    [string]$AppVersion = "",
    [string]$IsccPath = ""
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

# 1. Determine App Version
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

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "       Clavis Windows Installer & Packaging Suite         " -ForegroundColor Cyan
Write-Host "                        v$AppVersion                      " -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host "Repository Root:  $RepoRoot"
Write-Host "Output Directory: $OutputDir"

# Ensure output directory exists
if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

# 2. Verify or Execute Flutter Windows Release Build
$ReleaseDir = Join-Path $RepoRoot "build\windows\x64\runner\Release"
$ClavisExe  = Join-Path $ReleaseDir "clavis.exe"
$NeedsBuild = $ForceRebuild -or -not (Test-Path $ClavisExe)

if ($NeedsBuild) {
    if ($SkipBuild) {
        Write-Fail "Release binary not found at '$ClavisExe' and -SkipBuild was specified."
        exit 1
    }

    Write-Step "Building Windows Release binary with Flutter..."
    $FlutterCmd = Get-Command flutter.bat, flutter -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $FlutterCmd) {
        Write-Fail "Flutter SDK was not found in PATH. Please install Flutter or ensure it is accessible in PATH."
        exit 1
    }

    Write-Host "Using Flutter: $($FlutterCmd.Source)"
    Push-Location $RepoRoot
    try {
        $SymbolsDir = Join-Path $RepoRoot "build\windows\symbols"
        if (-not (Test-Path $SymbolsDir)) {
            New-Item -ItemType Directory -Path $SymbolsDir -Force | Out-Null
        }
        Write-Host "Compiling Windows Release binary with code obfuscation (--obfuscate)..." -ForegroundColor Yellow
        & $FlutterCmd.Source build windows --release --obfuscate "--split-debug-info=$SymbolsDir"
        if ($LASTEXITCODE -ne 0) {
            Write-Fail "Flutter build failed with code $LASTEXITCODE."
            exit $LASTEXITCODE
        }
    }
    finally {
        Pop-Location
    }
} else {
    Write-Success "Verified existing release binary at: $ClavisExe"
}

if (-not (Test-Path $ClavisExe)) {
    Write-Fail "Expected executable not found: $ClavisExe"
    exit 1
}

# 3. Locate Inno Setup Compiler (ISCC.exe)
function Find-ISCC {
    param([string]$ExplicitPath)

    if (-not [string]::IsNullOrWhiteSpace($ExplicitPath) -and (Test-Path $ExplicitPath)) {
        return (Resolve-Path $ExplicitPath).Path
    }

    # Check PATH
    $Cmd = Get-Command iscc.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($Cmd) {
        return $Cmd.Source
    }

    # Check Well-known standard paths
    $CandidatePaths = @(
        "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
        "C:\Program Files\Inno Setup 6\ISCC.exe",
        "C:\Program Files (x86)\Inno Setup 7\ISCC.exe",
        "C:\Program Files\Inno Setup 7\ISCC.exe",
        (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 6\ISCC.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\Inno Setup 7\ISCC.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "Inno Setup 6\ISCC.exe"),
        (Join-Path $env:ProgramFiles "Inno Setup 6\ISCC.exe")
    )

    foreach ($Candidate in $CandidatePaths) {
        if (-not [string]::IsNullOrWhiteSpace($Candidate) -and (Test-Path $Candidate)) {
            return (Resolve-Path $Candidate).Path
        }
    }

    # Check Windows Registry for Inno Setup installation
    $RegKeys = @(
        "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    foreach ($Key in $RegKeys) {
        $Entries = Get-ItemProperty -Path $Key -ErrorAction SilentlyContinue | Where-Object {
            $_.DisplayName -like "*Inno Setup*"
        }
        foreach ($Entry in $Entries) {
            if ($Entry.InstallLocation) {
                $Candidate = Join-Path $Entry.InstallLocation "ISCC.exe"
                if (Test-Path $Candidate) {
                    return (Resolve-Path $Candidate).Path
                }
            }
        }
    }

    return $null
}

$GeneratedArtifacts = @()

# 4. Compile Inno Setup Installer
if (-not $PortableOnly) {
    Write-Step "Locating Inno Setup Compiler (ISCC.exe)..."
    $ResolvedIscc = Find-ISCC -ExplicitPath $IsccPath

    if (-not $ResolvedIscc) {
        Write-Fail "Inno Setup Compiler (ISCC.exe) was not found."
        Write-Host "Please install Inno Setup 6 using one of the following methods:" -ForegroundColor Yellow
        Write-Host "  1. Winget:  winget install --id JRSoftware.InnoSetup -e" -ForegroundColor Yellow
        Write-Host "  2. Scoop:   scoop install inno-setup" -ForegroundColor Yellow
        Write-Host "  3. Choco:   choco install innosetup" -ForegroundColor Yellow
        Write-Host "  4. Official installer from: https://jrsoftware.org/isinfo.php" -ForegroundColor Yellow
        Write-Host 'Or specify -IsccPath "<path-to-iscc.exe>"' -ForegroundColor Yellow
        exit 1
    }

    Write-Success "Found Inno Setup Compiler at: $ResolvedIscc"

    $IssFile = Join-Path $ScriptDir "clavis_setup.iss"
    if (-not (Test-Path $IssFile)) {
        Write-Fail "Inno Setup script not found at '$IssFile'."
        exit 1
    }

    $IconPath = Join-Path $RepoRoot "windows\runner\resources\app_icon.ico"
    if (-not (Test-Path $IconPath)) {
        Write-Warn "Application icon not found at '$IconPath'."
    }

    $InstallerName = "ClavisSetup_v$AppVersion"
    $ExpectedExe   = Join-Path $OutputDir "$InstallerName.exe"

    if (Test-Path $ExpectedExe) {
        Remove-Item -Path $ExpectedExe -Force
    }

    Write-Step "Compiling Inno Setup Script: $IssFile"
    $IsccArgs = @(
        "/Qp",
        "/DMyAppVersion=$AppVersion",
        "/DMyAppBuildDir=$ReleaseDir",
        "/DMyAppIcon=$IconPath",
        "/DMyOutputDir=$OutputDir",
        "/O$OutputDir",
        "/F$InstallerName",
        $IssFile
    )

    & $ResolvedIscc $IsccArgs
    if ($LASTEXITCODE -ne 0) {
        Write-Fail "Inno Setup compilation failed with exit code $LASTEXITCODE."
        exit $LASTEXITCODE
    }

    if (Test-Path $ExpectedExe) {
        $ExeItem = Get-Item $ExpectedExe
        $ExeHash = (Get-FileHash -Path $ExpectedExe -Algorithm SHA256).Hash
        $ExeSizeMb = [math]::Round($ExeItem.Length / 1MB, 2)
        Write-Success "Compiled Windows Installer: $($ExeItem.Name) ($ExeSizeMb MB)"
        $GeneratedArtifacts += [PSCustomObject]@{
            Type   = "Installer (Inno Setup)"
            Path   = $ExeItem.FullName
            Size   = "$ExeSizeMb MB"
            SHA256 = $ExeHash
        }
    } else {
        Write-Fail "Installer binary was not found at expected location: $ExpectedExe"
        exit 1
    }
}

# 5. Build Portable Distribution Package
if (-not $NoPortable) {
    Write-Step "Building Standalone Portable Distribution Package..."
    $PortableScript = Join-Path $ScriptDir "build_portable.ps1"
    if (Test-Path $PortableScript) {
        & $PortableScript -OutputDir $OutputDir -AppVersion $AppVersion
        if ($LASTEXITCODE -ne 0) {
            Write-Warn "Portable packaging script finished with exit code $LASTEXITCODE."
        } else {
            $ZipName = "Clavis_v$AppVersion`_portable.zip"
            $ZipPath = Join-Path $OutputDir $ZipName
            if (Test-Path $ZipPath) {
                $ZipItem = Get-Item $ZipPath
                $ZipHash = (Get-FileHash -Path $ZipPath -Algorithm SHA256).Hash
                $ZipSizeMb = [math]::Round($ZipItem.Length / 1MB, 2)
                $GeneratedArtifacts += [PSCustomObject]@{
                    Type   = "Portable Archive (.zip)"
                    Path   = $ZipItem.FullName
                    Size   = "$ZipSizeMb MB"
                    SHA256 = $ZipHash
                }
            }
        }
    } else {
        Write-Warn "Portable packaging script '$PortableScript' was not found. Skipping portable archive."
    }
}

# 6. Summary Output
Write-Host "`n==========================================================" -ForegroundColor Green
Write-Host "           BUILD & PACKAGING COMPLETE!                    " -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Green
foreach ($Artifact in $GeneratedArtifacts) {
    Write-Host "[$($Artifact.Type)]" -ForegroundColor Yellow
    Write-Host "  Path:   $($Artifact.Path)"
    Write-Host "  Size:   $($Artifact.Size)"
    Write-Host "  SHA256: $($Artifact.SHA256)`n"
}
Write-Host "All distribution deliverables are ready in: $OutputDir" -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Green
