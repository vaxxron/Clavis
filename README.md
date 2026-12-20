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
    Локальный SSH-клиент для Windows.
  </p>

  <p>
    <a href="https://github.com/vaxxron/Clavis/releases/latest"><img src="github/assets/download-ru.svg" alt="Скачать для Windows" width="222" height="44"></a><br>
    <sub>Windows 10 / 11 &nbsp;·&nbsp; x64 &nbsp;·&nbsp; EXE и ZIP</sub>
  </p>

  <img src="github/assets/3dinterface.png" alt="Главное окно Clavis со списком серверов и кнопкой нового подключения" width="88%">
</div>

В **Clavis** можно открыть несколько SSH-сессий во вкладках, передавать файлы и управлять туннелями. Ключи и настройки хранятся на вашем компьютере. Регистрация не нужна.

<details>
<summary><strong>Установка и первый запуск</strong></summary>

Откройте [последний релиз](https://github.com/vaxxron/Clavis/releases/latest) и выберите файл в разделе **Assets**.

- **Установщик** — запустите файл `.exe` и следуйте инструкциям.
- **Без установки** — полностью распакуйте архив с окончанием `_portable.zip` и запустите `clavis.exe` из этой папки.

После первоначальной настройки нажмите <kbd>Ctrl</kbd> + <kbd>N</kbd>, чтобы добавить сервер.

</details>

<details>
<summary><strong>Защита данных</strong></summary>

Для защиты хранилища мастер-паролем Clavis использует Argon2id и AES-256-GCM. При первом подключении сверьте отпечаток ключа сервера с администратором. Clavis запомнит его и предупредит, если ключ изменится.

</details>

---

<p align="center">
  <sub>
    <a href="https://github.com/vaxxron/Clavis/releases">Релизы</a>
    &nbsp; · &nbsp;
    <a href="https://github.com/vaxxron/Clavis/issues/new?template=bug_report.yml">Сообщить об ошибке</a>
    &nbsp; · &nbsp;
    <a href="https://github.com/vaxxron/Clavis/issues/new?template=feature_request.yml">Идеи</a>
  </sub>
</p>
