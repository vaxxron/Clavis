<p align="right">
  <sub><a href="../README.md">Русский</a> &nbsp;·&nbsp; English</sub>
</p>

<div align="center">
  <p>
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="assets/logo_full.svg">
      <img src="assets/logo_full_dark.svg" alt="Clavis" width="184">
    </picture>
  </p>

  <p>
    <strong>Your servers. Your keys.</strong><br>
    A local-first SSH client for Windows and Linux.
  </p>

  <p>
    <a href="https://clavis.vaxore.ru"><img src="assets/download-en.svg" alt="Download Clavis" width="212" height="44"></a><br>
    <sub>v1.2.1 &nbsp;·&nbsp; Windows 10 / 11 (x64 · EXE &amp; ZIP) &nbsp;·&nbsp; Linux (x64 · DEB &amp; TAR.GZ) &nbsp;·&nbsp; <a href="https://github.com/vaxxron/Clavis/releases/latest">GitHub Releases</a></sub>
  </p>

  <img src="assets/3dinterface.png" alt="Clavis home screen with recent servers and the New connection button" width="88%">
</div>

Use **Clavis** to open SSH sessions in tabs, transfer files over SFTP, and manage keys, tunnels and aaPanel. Your keys and connection settings stay on your computer. No account required.

<details>
<summary><strong>Installation and first connection</strong></summary>

Open the [latest release](https://github.com/vaxxron/Clavis/releases/latest) and choose a file under **Assets**.

- **Windows (installer)** — run `Clavis_SetupWindows_v1.2.1.exe` and follow the prompts.
- **Windows (portable)** — extract the entire `Clavis_v1.2.1_portable.zip` archive and run `clavis.exe` from that folder.
- **Linux (Debian / Ubuntu)** — install `Clavis_SetupLinux_v1.2.1_amd64.deb` (`sudo apt install ./Clavis_SetupLinux_v1.2.1_amd64.deb`).
- **Linux (archive)** — extract `Clavis_v1.2.1_linux_x64.tar.gz` and run `./run.sh` (or `./install.sh`).

After setup, press <kbd>Ctrl</kbd> + <kbd>N</kbd> to add a server.

</details>

<details>
<summary><strong>Data protection</strong></summary>

Clavis uses Argon2id and AES-256-GCM to protect your vault when you set a master password. On first connection, confirm the server’s host key fingerprint with its administrator. Clavis remembers the fingerprint and warns you if the key changes.

</details>

<details>
<summary><strong>Source code and build</strong></summary>

Requires Flutter 3.41.6 (Dart 3.11.4) and platform build tools (Visual Studio with C++ and Windows SDK on Windows, or GTK 3 / `libsecret-1-dev` / `cmake` / `ninja` on Linux).

```bash
flutter pub get --enforce-lockfile
flutter gen-l10n
flutter analyze lib
flutter build windows --release --no-pub   # or: flutter build linux --release --no-pub
```

Source code is provided for inspection and review only; see [`LICENSE.md`](../LICENSE.md).

</details>

## License

**© 2026 vaxxron. All rights reserved.**

The Clavis source code is published for **reading and inspection only** — this is **not** an open-source license. Copying, modifying, reusing, rebuilding or redistributing the code without prior written permission is prohibited (except for rights granted under the GitHub Terms of Service for public repositories).

Full terms: [`LICENSE.md`](../LICENSE.md).

---

<p align="center">
  <sub>
    <a href="https://github.com/vaxxron/Clavis/releases">Releases</a>
    &nbsp; · &nbsp;
    <a href="https://github.com/vaxxron/Clavis/issues/new?template=bug_report.yml">Report a bug</a>
    &nbsp; · &nbsp;
    <a href="https://github.com/vaxxron/Clavis/issues/new?template=feature_request.yml">Feature requests</a>
    &nbsp; · &nbsp;
    <a href="../LICENSE.md">License</a>
  </sub>
</p>
