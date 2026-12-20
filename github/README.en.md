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
    A local-first SSH client for Windows.
  </p>

  <p>
    <a href="https://github.com/vaxxron/Clavis/releases/latest"><img src="assets/download-en.svg" alt="Download for Windows" width="228" height="44"></a><br>
    <sub>Windows 10 / 11 &nbsp;·&nbsp; x64 &nbsp;·&nbsp; EXE and ZIP</sub>
  </p>

  <img src="assets/3dinterface.png" alt="Clavis home screen with recent servers and the New connection button" width="88%">
</div>

Use **Clavis** to open SSH sessions in tabs, transfer files and manage tunnels. Your keys and connection settings stay on your computer. No account required.

<details>
<summary><strong>Installation and first connection</strong></summary>

Open the [latest release](https://github.com/vaxxron/Clavis/releases/latest) and choose a file under **Assets**.

- **Installer** — run the `.exe` file and follow the prompts.
- **Portable** — extract the entire archive ending in `_portable.zip` and run `clavis.exe` from that folder.

After setup, press <kbd>Ctrl</kbd> + <kbd>N</kbd> to add a server.

</details>

<details>
<summary><strong>Data protection</strong></summary>

Clavis uses Argon2id and AES-256-GCM to protect your vault when you set a master password. On first connection, confirm the server’s host key fingerprint with its administrator. Clavis remembers the fingerprint and warns you if the key changes.

</details>

---

<p align="center">
  <sub>
    <a href="https://github.com/vaxxron/Clavis/releases">Releases</a>
    &nbsp; · &nbsp;
    <a href="https://github.com/vaxxron/Clavis/issues/new?template=bug_report.yml">Report a bug</a>
    &nbsp; · &nbsp;
    <a href="https://github.com/vaxxron/Clavis/issues/new?template=feature_request.yml">Feature requests</a>
  </sub>
</p>
