# Clavis Windows Installer & Distribution System

This folder contains the automated build and packaging scripts to produce a production-ready Windows installer and portable distribution package for **Clavis**.

---

## Deliverables

Running the packaging pipeline produces two distribution artifacts in `dist/`:

1. **Windows Setup Installer (`ClavisSetup_v1.0.0.exe`)**
   - Built with **Inno Setup 6**
   - High-ratio LZMA2 solid compression (~11.6 MB)
   - Modern setup wizard with custom app icon
   - Clean Start Menu and Desktop shortcuts (checked by default)
   - Post-install "Launch Clavis" option (suppressed in silent mode)
   - Supports 64-bit Windows architecture (`x64compatible`)
   - Clean, complete uninstallation removing all binaries, assets, and folders
   - Full command-line silent install/uninstall support

2. **Standalone Portable Bundle (`Clavis_v1.0.0_portable.zip`)**
   - Self-contained, zero-install portable application
   - Includes all runtime binaries, Flutter engine, native plugins, and assets
   - Includes launcher script `Clavis.bat` and `README_PORTABLE.txt`

---

## File Structure

```
installer/
├── clavis_setup.iss       # Inno Setup 6 installer definition script
├── build_installer.ps1    # Main automated PowerShell build and packaging script
├── build_portable.ps1     # Standalone portable package builder script
└── README.md              # Documentation and usage guide
```

---

## Prerequisites

1. **Windows 10 / 11 (x64)**
2. **Flutter SDK** (if rebuilding from source: `flutter build windows --release`)
3. **Inno Setup 6+** (compiler `ISCC.exe`):
   - Via winget: `winget install --id JRSoftware.InnoSetup -e`
   - Via scoop: `scoop install inno-setup`
   - Via chocolatey: `choco install innosetup`
   - Or direct download: [jrsoftware.org](https://jrsoftware.org/isinfo.php)

---

## Usage Guide

### 1. Build Both Installer and Portable Bundle (Recommended)

From the repository root or `installer/` directory:

```powershell
powershell -ExecutionPolicy Bypass -File installer\build_installer.ps1
```

### 2. Useful Script Flags

- **Force re-compiling Flutter release**:
  ```powershell
  .\installer\build_installer.ps1 -ForceRebuild
  ```

- **Skip Flutter build (require existing release files)**:
  ```powershell
  .\installer\build_installer.ps1 -SkipBuild
  ```

- **Build installer only (skip portable zip)**:
  ```powershell
  .\installer\build_installer.ps1 -NoPortable
  ```

- **Build portable zip only (skip Inno Setup compilation)**:
  ```powershell
  .\installer\build_installer.ps1 -PortableOnly
  # or invoke directly:
  .\installer\build_portable.ps1
  ```

- **Specify custom output directory**:
  ```powershell
  .\installer\build_installer.ps1 -OutputDir "C:\MyReleases"
  ```

- **Specify explicit path to Inno Setup Compiler**:
  ```powershell
  .\installer\build_installer.ps1 -IsccPath "D:\Tools\InnoSetup\ISCC.exe"
  ```

---

## Command-Line Installation Switches (Silent Deployment)

The generated `ClavisSetup_v1.0.0.exe` installer supports standard Inno Setup switches:

- **Silent installation (shows progress bar, no dialogs)**:
  ```cmd
  ClavisSetup_v1.0.0.exe /SILENT /NORESTART
  ```

- **Completely silent / headless installation**:
  ```cmd
  ClavisSetup_v1.0.0.exe /VERYSILENT /NORESTART /SP- /SUPPRESSMSGBOXES
  ```

- **Custom installation directory**:
  ```cmd
  ClavisSetup_v1.0.0.exe /VERYSILENT /DIR="D:\Apps\Clavis"
  ```

- **Silent uninstallation**:
  ```cmd
  "%ProgramFiles%\Clavis\unins000.exe" /VERYSILENT /NORESTART
  ```
