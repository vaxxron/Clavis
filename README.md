<p align="right">
  <sub>Русский &nbsp;·&nbsp; <a href="github/README.en.md">English</a></sub>
</p>

<div align="center">
  <p>
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="github/assets/logo_full.svg">
      <img src="github/assets/logo_full_dark.svg" alt="Clavis" width="184">
    </picture>
  </p>

  <p>
    <strong>Ваши серверы. Ваши ключи.</strong><br>
    Локальный SSH-клиент для Windows и Linux.
  </p>

  <p>
    <a href="https://clavis.vaxore.ru"><img src="github/assets/download-ru.svg" alt="Скачать Clavis" width="196" height="44"></a><br>
    <sub>v1.2.2 &nbsp;·&nbsp; Windows 10 / 11 (x64 · EXE и ZIP) &nbsp;·&nbsp; Linux (x64 · DEB и TAR.GZ) &nbsp;·&nbsp; <a href="https://github.com/vaxxron/Clavis/releases/latest">GitHub Releases</a></sub>
  </p>

  <img src="github/assets/3dinterface.png" alt="Главное окно Clavis со списком серверов и кнопкой нового подключения" width="88%">
</div>

В **Clavis** можно открыть несколько SSH-сессий во вкладках, передавать файлы по SFTP, управлять ключами, туннелями и aaPanel. Ключи и настройки хранятся на вашем компьютере. Регистрация не нужна.

<details>
<summary><strong>Установка и первый запуск</strong></summary>

Откройте [последний релиз](https://github.com/vaxxron/Clavis/releases/latest) и выберите файл в разделе **Assets**.

- **Windows (установщик)** — запустите `Clavis_SetupWindows_v1.2.2.exe` и следуйте инструкциям.
- **Windows (без установки)** — полностью распакуйте `Clavis_v1.2.2_portable.zip` и запустите `clavis.exe` из этой папки.
- **Linux (Debian / Ubuntu)** — установите `Clavis_SetupLinux_v1.2.2_amd64.deb` (`sudo apt install ./Clavis_SetupLinux_v1.2.2_amd64.deb`).
- **Linux (архив)** — распакуйте `Clavis_v1.2.2_linux_x64.tar.gz` и запустите `./run.sh` (или `./install.sh`).

После первоначальной настройки нажмите <kbd>Ctrl</kbd> + <kbd>N</kbd>, чтобы добавить сервер.

</details>

<details>
<summary><strong>Защита данных</strong></summary>

Для защиты хранилища мастер-паролем Clavis использует Argon2id и AES-256-GCM. При первом подключении сверьте отпечаток ключа сервера с администратором. Clavis запомнит его и предупредит, если ключ изменится.

</details>

<details>
<summary><strong>Исходный код и сборка</strong></summary>

Требуются Flutter 3.41.6 (Dart 3.11.4) и системные инструменты сборки (Visual Studio с C++ и Windows SDK для Windows, либо GTK 3 / `libsecret-1-dev` / `cmake` / `ninja` для Linux).

```bash
flutter pub get --enforce-lockfile
flutter gen-l10n
flutter analyze lib
flutter build windows --release --no-pub   # или: flutter build linux --release --no-pub
```

Сборка предназначена только для ознакомления и проверки; условия использования кода указаны в [`LICENSE.md`](LICENSE.md).

</details>

## Лицензия

**© 2026 vaxxron. Все права защищены.**

Исходный код Clavis опубликован **только для чтения и проверки** — это **не** open-source лицензия. Без предварительного письменного разрешения правообладателя запрещены копирование, изменение, повторное использование, пересборка и распространение кода (кроме прав, прямо предусмотренных условиями GitHub Terms of Service для публичных репозиториев).

Полный текст условий: [`LICENSE.md`](LICENSE.md).

---

<p align="center">
  <sub>
    <a href="https://github.com/vaxxron/Clavis/releases">Релизы</a>
    &nbsp; · &nbsp;
    <a href="https://github.com/vaxxron/Clavis/issues/new?template=bug_report.yml">Сообщить об ошибке</a>
    &nbsp; · &nbsp;
    <a href="https://github.com/vaxxron/Clavis/issues/new?template=feature_request.yml">Идеи</a>
    &nbsp; · &nbsp;
    <a href="LICENSE.md">Лицензия</a>
  </sub>
</p>
