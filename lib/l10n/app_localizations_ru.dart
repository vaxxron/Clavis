// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get languageStepTitle => 'Выберите язык / Choose language';

  @override
  String get languageStepSubtitle => 'Интерфейс CLAVIS адаптируется мгновенно';

  @override
  String get languageRussian => 'Русский';

  @override
  String get languageEnglish => 'English';

  @override
  String get btnContinue => 'Продолжить';

  @override
  String get btnBack => 'Назад';

  @override
  String get btnSkip => 'Пропустить';

  @override
  String get btnCancel => 'Отмена';

  @override
  String get btnCreate => 'Создать';

  @override
  String get btnSave => 'Сохранить';

  @override
  String get btnCopy => 'Копировать';

  @override
  String get btnDelete => 'Удалить';

  @override
  String get btnDisable => 'Отключить';

  @override
  String get btnChange => 'Сменить';

  @override
  String get btnNewConnection => 'Новое подключение';

  @override
  String get sectionRecentServers => 'НЕДАВНИЕ СЕРВЕРЫ';

  @override
  String get searchNoResults => 'Ничего не найдено';

  @override
  String get wordDelete => 'УДАЛИТЬ';

  @override
  String get wordClear => 'ОЧИСТИТЬ';

  @override
  String get wordAccept => 'ПРИНЯТЬ';

  @override
  String get hostKeyNewTitle => 'Новый сервер';

  @override
  String get hostKeyNewSubtitle =>
      'Вы подключаетесь к этому серверу впервые. Проверьте отпечаток ключа перед продолжением:';

  @override
  String get hostKeyBtnTrust => 'Доверять и подключиться';

  @override
  String get hostKeyMismatchTitle => 'ВНИМАНИЕ: отпечаток сервера изменился';

  @override
  String get hostKeyMismatchWarning =>
      'Возможна подмена сервера (Man-in-the-Middle атака). Если вы не переустанавливали сервер и не меняли ключи сами, не продолжайте.';

  @override
  String get hostKeyOldFingerprint => 'Предыдущий отпечаток:';

  @override
  String get hostKeyNewFingerprint => 'Новый полученный отпечаток:';

  @override
  String hostKeyConfirmAcceptPrompt(String word) {
    return 'Для подтверждения введите слово «$word»:';
  }

  @override
  String get hostKeyBtnAcceptNew => 'Принять новый ключ';

  @override
  String get settingsTrustedHostsTitle => 'Доверенные серверы';

  @override
  String get settingsTrustedHostsSubtitle =>
      'Сохранённые отпечатки ключей серверов (Known Hosts)';

  @override
  String get settingsTrustedHostsEmpty => 'Список доверенных серверов пуст';

  @override
  String get btnForget => 'Забыть';

  @override
  String get btnForgetAll => 'Очистить список';

  @override
  String get dialogForgetAllTitle => 'Очистить список доверенных серверов?';

  @override
  String get dialogForgetAllMsg =>
      'При следующем подключении к каждому серверу потребуется подтвердить отпечаток ключа заново.';

  @override
  String get masterPasswordStepTitle => 'Создайте мастер-пароль';

  @override
  String get masterPasswordStepSubtitle =>
      'Он защищает пароли и ключи ваших серверов. Всё хранится только на этом компьютере.';

  @override
  String get passwordLabel => 'Пароль';

  @override
  String get passwordRepeatLabel => 'Повторите пароль';

  @override
  String get passwordHint => 'Минимум 8 символов';

  @override
  String get strengthTooShort => 'Слишком короткий';

  @override
  String get strengthWeak => 'Слабый';

  @override
  String get strengthFair => 'Средний';

  @override
  String get strengthGood => 'Хороший';

  @override
  String get strengthStrong => 'Отличный';

  @override
  String get warningLossHeader =>
      'Если вы забудете мастер-пароль, восстановить данные невозможно.';

  @override
  String get checkboxLossAcknowledge =>
      'Я понимаю, что пароль нельзя восстановить';

  @override
  String get btnWithoutPassword => 'Без пароля';

  @override
  String get withoutPasswordDialogTitle => 'Продолжить без пароля?';

  @override
  String get withoutPasswordDialogBody =>
      'Данные будут защищены только вашей учётной записью Windows. Любой, кто работает под вашим профилем, сможет открыть CLAVIS. Пароль можно включить позже в настройках.';

  @override
  String get btnConfirmWithoutPassword => 'Всё равно продолжить';

  @override
  String get errorPasswordTooShort =>
      'Пароль должен содержать не менее 8 символов';

  @override
  String get errorPasswordTooWeak =>
      'Слишком слабый пароль (требуется как минимум средний)';

  @override
  String get errorPasswordsMismatch => 'Пароли не совпадают';

  @override
  String get errorAcknowledgeRequired =>
      'Подтвердите понимание риска потери данных';

  @override
  String get doneStepTitle => 'Всё готово';

  @override
  String get doneStepSubtitle =>
      'Вы можете настроить первое подключение прямо сейчас или сделать это позже.';

  @override
  String get btnAddFirstServer => 'Добавить первый сервер';

  @override
  String get lockScreenTitle => 'Введите мастер-пароль';

  @override
  String get btnUnlock => 'Разблокировать';

  @override
  String get errorWrongPassword => 'Неверный пароль';

  @override
  String lockCooldownMessage(int seconds) {
    return 'Попробуйте снова через $seconds с';
  }

  @override
  String get settingsSecurityTitle => 'Безопасность';

  @override
  String get settingsMasterPassword => 'Мастер-пароль';

  @override
  String get settingsNoPasswordDesc =>
      'Не задан. Приложение открывается без пароля';

  @override
  String get settingsWithPasswordDesc => 'Запрашивается при запуске';

  @override
  String get btnSetPassword => 'Установить пароль';

  @override
  String get btnChangePassword => 'Сменить пароль';

  @override
  String get btnDisablePassword => 'Отключить пароль';

  @override
  String get currentPasswordLabel => 'Текущий пароль';

  @override
  String get newPasswordLabel => 'Новый пароль';

  @override
  String get confirmNewPasswordLabel => 'Повторите новый пароль';

  @override
  String get modalSetPasswordTitle => 'Установить мастер-пароль';

  @override
  String get modalSetPasswordDesc =>
      'Пароль будет запрашиваться при каждом запуске приложения.';

  @override
  String get modalChangePasswordTitle => 'Сменить мастер-пароль';

  @override
  String get modalDisablePasswordTitle => 'Отключить мастер-пароль?';

  @override
  String get modalDisablePasswordDesc =>
      'Приложение будет открываться без запроса пароля. Данные будут защищены только вашей учётной записью Windows.';

  @override
  String get errorWrongCurrentPassword => 'Неверный текущий пароль';

  @override
  String get navConnect => 'Подключиться';

  @override
  String get navServers => 'Серверы';

  @override
  String get navTunnels => 'Туннели';

  @override
  String get navKeys => 'Ключи';

  @override
  String get navStorage => 'Хранилище';

  @override
  String get navPanel => 'Панель';

  @override
  String get navSettings => 'Настройки';

  @override
  String get searchPlaceholder => 'Поиск серверов...';

  @override
  String get sectionHosts => 'Хосты';

  @override
  String get noSavedHosts => 'Нет сохранённых серверов';

  @override
  String get btnLock => 'Заблокировать';

  @override
  String get tooltipNewConnection => 'Новое подключение (Ctrl+N)';

  @override
  String get settingsTitle => 'Настройки';

  @override
  String get settingsSubtitle =>
      'Конфигурация интерфейса, параметров терминала и безопасности.';

  @override
  String get sectionAppearance => 'Внешний вид';

  @override
  String get settingLanguageTitle => 'Язык интерфейса';

  @override
  String get settingLanguageSubtitle => 'Русский или English';

  @override
  String get settingThemeTitle => 'Тема оформления';

  @override
  String get settingThemeDark => 'Тёмная';

  @override
  String get settingThemeMonochrome => 'Монохромная';

  @override
  String get settingFontTitle => 'Шрифт терминала';

  @override
  String get settingFontSubtitle => 'Моноширинная гарнитура для вывода консоли';

  @override
  String get settingFontSizeTitle => 'Размер шрифта терминала';

  @override
  String get settingFontSizeSubtitle => 'Размер текста в консоли';

  @override
  String get previewConsole => 'Предпросмотр консоли:';

  @override
  String get sectionTerminal => 'Терминал';

  @override
  String get settingCursorTitle => 'Форма курсора';

  @override
  String get settingCursorSubtitle =>
      'Стиль отображения активной позиции в консоли';

  @override
  String get cursorBlock => 'Блок';

  @override
  String get cursorBar => 'Полоска';

  @override
  String get settingScrollbackTitle => 'Буфер строк истории';

  @override
  String get settingScrollbackSubtitle =>
      'Количество строк прокрутки в активной сессии';

  @override
  String get settingEncryptionTitle => 'Шифрование данных';

  @override
  String get settingEncryptionSubtitle =>
      'Данные зашифрованы мастер-паролем (Argon2id + AES-256-GCM)';

  @override
  String get settingEncryptionSubtitleWithPassword =>
      'Данные зашифрованы мастер-паролем (Argon2id + AES-256-GCM)';

  @override
  String get settingEncryptionSubtitleNoPassword =>
      'Данные зашифрованы ключом, защищённым вашей учётной записью Windows';

  @override
  String get encryptionActive => 'Активно';

  @override
  String get settingClearDataTitle => 'Очистить все данные';

  @override
  String get settingClearDataSubtitle =>
      'Безвозвратно стереть все сохранённые хосты, ключи и настройки';

  @override
  String get btnClearData => 'Очистить данные';

  @override
  String get sectionAbout => 'О программе';

  @override
  String get aboutTagline => 'Бесплатный, локальный, твой.';

  @override
  String get dialogDeleteServerTitle => 'Удаление сервера';

  @override
  String dialogDeleteServerMsg(String name, String host, int port) {
    return 'Вы действительно хотите удалить сервер «$name» ($host:$port)? Это действие нельзя отменить.';
  }

  @override
  String dialogConfirmPrompt(String word) {
    return 'Для подтверждения введите слово «$word»:';
  }

  @override
  String get dialogDeleteServerBtn => 'Удалить сервер';

  @override
  String get dialogDeleteTunnelTitle => 'Удаление туннеля';

  @override
  String dialogDeleteTunnelMsg(String name, int port) {
    return 'Вы действительно хотите удалить туннель «$name» (127.0.0.1:$port)? Это действие нельзя отменить.';
  }

  @override
  String get dialogDeleteTunnelBtn => 'Удалить туннель';

  @override
  String get dialogDeleteKeyTitle => 'Удаление SSH-ключа';

  @override
  String dialogDeleteKeyMsg(String name) {
    return 'Вы действительно хотите удалить ключ «$name»? Если ключ используется серверами, доступ по нему станет невозможен.';
  }

  @override
  String get dialogDeleteKeyBtn => 'Удалить ключ';

  @override
  String get dialogClearAllTitle => 'Очистить все локальные данные?';

  @override
  String get dialogClearAllMsg =>
      'Все сохранённые хосты, SSH-ключи, туннели и настройки будут безвозвратно удалены.';

  @override
  String get dialogClearAllBtn => 'Стереть всё';

  @override
  String get snackbarDataCleared => 'Все локальные данные успешно стёрты';

  @override
  String get tunnelsHeaderTitle => 'SSH-туннели';

  @override
  String get tunnelsHeaderSubtitle =>
      'Безопасный проброс портов (Port Forwarding) на базы данных и локальные сервисы.';

  @override
  String get tunnelsBtnNew => 'Новый туннель';

  @override
  String get tunnelsEmptyTitle => 'Нет активных SSH-туннелей';

  @override
  String get tunnelsEmptySubtitle =>
      'Создайте безопасный проброс портов для баз данных или веб-сервисов.';

  @override
  String get tunnelRunning => 'Запущен';

  @override
  String get tunnelStopped => 'Остановлен';

  @override
  String get tunnelBtnStart => 'Запустить';

  @override
  String get tunnelBtnStop => 'Остановить';

  @override
  String get keysHeaderTitle => 'SSH-ключи';

  @override
  String get keysHeaderSubtitle =>
      'Локальное защищённое хранилище приватных ключей для беспарольного доступа.';

  @override
  String get keysBtnCreate => 'Создать ключ';

  @override
  String get keysEmptyTitle => 'Нет сохранённых SSH-ключей';

  @override
  String get keysEmptySubtitle =>
      'Создайте или импортируйте ключ для входа на серверы без пароля.';

  @override
  String get storageColName => 'ИМЯ';

  @override
  String get storageColSize => 'РАЗМЕР';

  @override
  String get storageColModified => 'ИЗМЕНЁН';

  @override
  String get storageEmpty => 'Каталог пуст';

  @override
  String get storageRetry => 'Повторить подключение';

  @override
  String get storageSecurityNote =>
      'SFTP over SSH — сквозное шифрование. Файлы передаются напрямую без сторонних серверов.';

  @override
  String get panelBtnOpen => 'Открыть панель';

  @override
  String get panelBtnConfigure => 'Настроить панель';

  @override
  String get panelTunnelActive => 'активен';

  @override
  String get panelBtnCopyLogin => 'Копировать логин';

  @override
  String get panelBtnCopyPassword => 'Копировать пароль';

  @override
  String get panelBtnOpenBrowser => 'В браузере';

  @override
  String get panelBtnRefresh => 'Обновить';

  @override
  String get panelBtnClose => 'Закрыть панель';

  @override
  String get panelDeleteSettings => 'Удалить настройки';

  @override
  String get panelNotConnectedTitle => 'Для этого сервера панель не подключена';

  @override
  String get panelNotConnectedSubtitle =>
      'Автоматически найдите панель aaPanel на сервере или укажите параметры вручную';

  @override
  String get panelBtnAutoSearch => 'Найти автоматически';

  @override
  String get panelBtnAddManual => 'Добавить вручную';

  @override
  String get panelConfigTitle => 'Настройка aaPanel';

  @override
  String get panelProtocol => 'Протокол';

  @override
  String get panelPort => 'Порт панели';

  @override
  String get panelEntryPath => 'Секретный путь входа (entryPath)';

  @override
  String get panelUsername => 'Логин панели';

  @override
  String get panelPassword => 'Пароль панели';

  @override
  String get panelBtnSaveAndOpen => 'Сохранить и открыть';

  @override
  String get panelSwitchToHttps => 'Переключить на HTTPS';

  @override
  String get panelSwitchToHttp => 'Переключить на HTTP';

  @override
  String get sessionConnecting => 'Подключение...';

  @override
  String get sessionDisconnect => 'Отключить';

  @override
  String get sessionReconnect => 'Переподключить';

  @override
  String get quickConnectPlaceholder => 'user@host:port или имя сервера...';

  @override
  String get quickConnectNoMatches =>
      'Нет совпадений. Введите user@host для подключения.';

  @override
  String get quickConnectNewConnection => 'новое подключение';

  @override
  String get quickConnectHintSelect => '↑↓ Выбрать';

  @override
  String get quickConnectHintConnect => 'Enter Подключиться';

  @override
  String get quickConnectHintComplete => 'Tab Подставить';

  @override
  String get quickConnectHintClose => 'Esc Закрыть';

  @override
  String get addHostTitleNew => 'Новый SSH-сервер';

  @override
  String get addHostTitleEdit => 'Редактировать сервер';

  @override
  String get addHostLabelName => 'Название подключения';

  @override
  String get addHostLabelHost => 'Адрес сервера (IP или домен)';

  @override
  String get addHostLabelPort => 'Порт';

  @override
  String get addHostLabelUser => 'Пользователь';

  @override
  String get addHostLabelAuth => 'Авторизация';

  @override
  String get addHostAuthPassword => 'Пароль';

  @override
  String get addHostAuthKey => 'SSH-ключ';

  @override
  String get addHostLabelUserPassword => 'Пароль пользователя';

  @override
  String get addHostLabelSavedKey => 'Сохранённый SSH-ключ';

  @override
  String get addHostCustomKey => 'Вставить ключ вручную...';

  @override
  String get addHostLabelPrivateKey => 'Приватный ключ (OpenSSH / PEM)';

  @override
  String get addHostLabelPassphrase => 'Парольная фраза ключа (необязательно)';

  @override
  String addHostDupExact(String name) {
    return 'Такой хост уже есть: $name';
  }

  @override
  String get addHostDupOpenExisting => 'Открыть его';

  @override
  String addHostDupSameAddress(String user) {
    return 'На этом сервере уже есть пользователь $user. Добавить ещё одного?';
  }

  @override
  String get windowBtnMinimize => 'Свернуть';

  @override
  String get windowBtnMaximize => 'Развернуть';

  @override
  String get windowBtnRestore => 'Восстановить';

  @override
  String get windowBtnClose => 'Закрыть';

  @override
  String get lockPromptNoPasswordTitle => 'Мастер-пароль не установлен';

  @override
  String get lockPromptNoPasswordMsg =>
      'Вы используете режим без пароля. Чтобы заблокировать приложение и защитить данные серверов от посторонних, сначала установите мастер-пароль.';

  @override
  String get lockPromptSetPasswordBtn => 'Установить пароль';

  @override
  String get lockTooltipWithPassword => 'Заблокировать (Ctrl+L)';

  @override
  String get lockTooltipNoPassword =>
      'Установить пароль и заблокировать (Ctrl+L)';

  @override
  String get panelConfiguredTitle => 'aaPanel настроена';

  @override
  String get panelRemoteAddress => 'Удалённый адрес';

  @override
  String get panelLogin => 'Логин';

  @override
  String get panelPasswordLabel => 'Пароль';

  @override
  String get panelBtnEdit => 'Изменить';

  @override
  String get panelLoginCopied => 'Логин скопирован';

  @override
  String get panelPasswordCopied =>
      'Пароль скопирован (очистится через 30 сек)';

  @override
  String get panelSelectHost => 'Выберите сервер';

  @override
  String panelActiveWithPort(int port) {
    return 'активен :$port';
  }

  @override
  String panelErrorResetHint(int port, String scheme) {
    return 'Соединение с портом $port на сервере отклонено или сброшено. Возможно, aaPanel настроена на другом порту или требует $scheme.';
  }

  @override
  String get keyModalNewTitle => 'Новый SSH-ключ';

  @override
  String get keyTabGenerate => 'Сгенерировать';

  @override
  String get keyTabImport => 'Импортировать';

  @override
  String get keyLabelName => 'Имя ключа';

  @override
  String get keyLabelAlgorithm => 'Алгоритм шифрования';

  @override
  String get keyAlgorithmEd25519 => 'ED25519 (Рекомендуется, надёжный)';

  @override
  String get keyAlgorithmRsa => 'RSA 4096 (Совместимость)';

  @override
  String get keyLabelPassphrase => 'Парольная фраза (необязательно)';

  @override
  String get keyHintPassphrase => 'Оставьте пустым для входа без пароля';

  @override
  String get keyBtnGenerating => 'Создание...';

  @override
  String get keyBtnSave => 'Сохранить';

  @override
  String get keyBtnGenerate => 'Сгенерировать';

  @override
  String get keyErrorNameRequired => 'Укажите имя ключа';

  @override
  String get keyErrorPasteRequired =>
      'Вставьте закрытый ключ или выберите файл';

  @override
  String get keyBtnCopyPublic => 'Копировать открытый ключ';

  @override
  String get keyPublicCopied => 'Открытый ключ скопирован';

  @override
  String get keySearchPlaceholder => 'Поиск ключей...';

  @override
  String get keyImportFromFile => 'Выбрать файл ключа...';

  @override
  String get keyPrivatePasteLabel => 'Приватный ключ (OpenSSH / PEM)';

  @override
  String get tunnelModalNewTitle => 'Новый SSH-туннель';

  @override
  String get tunnelLabelName => 'Название туннеля';

  @override
  String get tunnelLabelTargetServer => 'Целевой сервер';

  @override
  String get tunnelLabelLocalPort => 'Локальный порт';

  @override
  String get tunnelLabelRemotePort => 'Порт на сервере';

  @override
  String get tunnelLabelRemoteHost => 'Удалённый адрес назначения';

  @override
  String get tunnelHintRemoteHost => '127.0.0.1 (локальный сервис)';

  @override
  String get tunnelBtnCreate => 'Создать туннель';

  @override
  String get tunnelErrorNoServer =>
      'Сначала добавьте хотя бы один сервер в Clavis';

  @override
  String get tunnelErrorName => 'Укажите название туннеля';

  @override
  String get tunnelErrorLocalPort => 'Локальный порт должен быть от 1 до 65535';

  @override
  String get tunnelErrorRemotePort =>
      'Удалённый порт должен быть от 1 до 65535';

  @override
  String tunnelErrorLocalPortInUse(int port) {
    return 'Локальный порт $port уже используется другим туннелем';
  }

  @override
  String get tunnelCopied => 'Скопировано';

  @override
  String get tunnelServerDeleted => 'Сервер удалён';

  @override
  String get tunnelServerUnavailable => 'недоступен';

  @override
  String get storageBusy => 'Дождитесь завершения передачи файлов';

  @override
  String get storageUp => 'На уровень выше';

  @override
  String get storageUploadFiles => 'Загрузить файлы';

  @override
  String get storageUploadFolder => 'Загрузить папку';

  @override
  String get storageBtnUpload => 'Загрузить';

  @override
  String get storageBtnNewFolder => 'Папка';

  @override
  String get storageBtnSelect => 'Выбрать';

  @override
  String get storageBtnCancelSelect => 'Отмена';

  @override
  String storageSelectedCount(int count) {
    return 'Выбрано: $count';
  }

  @override
  String storageBtnDownloadSelected(int count) {
    return 'Скачать ($count)';
  }

  @override
  String get storageBtnDeleteSelected => 'Удалить';

  @override
  String storageBtnSelectAll(int count) {
    return 'Выбрать все ($count)';
  }

  @override
  String get storageBtnDeselectAll => 'Снять выбор';

  @override
  String get storagePathPlaceholder => 'Введите путь (Enter)...';

  @override
  String get storageNoHostsTitle => 'Нет подключённых хостов';

  @override
  String get storageNoHostsSubtitle =>
      'Добавьте сервер, чтобы работать с файлами по SFTP.';

  @override
  String get storageContextDownload => 'Скачать на компьютер';

  @override
  String get storageContextEdit => 'Просмотр / Редактировать';

  @override
  String get storageContextCopyPath => 'Копировать путь';

  @override
  String get storageContextRename => 'Переименовать';

  @override
  String get storageContextMove => 'Переместить';

  @override
  String get storageContextProperties => 'Свойства';

  @override
  String get storageContextDelete => 'Удалить';

  @override
  String storagePathCopied(String path) {
    return 'Путь скопирован: $path';
  }

  @override
  String get storageModalNewFolderTitle => 'Новая папка';

  @override
  String get storageModalNewFolderHint => 'Имя папки';

  @override
  String storageModalPropertiesTitle(String name) {
    return 'Свойства: $name';
  }

  @override
  String get storagePropName => 'Имя:';

  @override
  String get storagePropType => 'Тип:';

  @override
  String get storagePropFolder => 'Каталог (Папка)';

  @override
  String get storagePropFile => 'Файл';

  @override
  String get storagePropSize => 'Размер:';

  @override
  String get storagePropFullPath => 'Полный путь:';

  @override
  String get storagePropModified => 'Изменён:';

  @override
  String get storageBtnClose => 'Закрыть';

  @override
  String get storageByteUnitB => 'Б';

  @override
  String get storageByteUnitKB => 'КБ';

  @override
  String get storageByteUnitMB => 'МБ';

  @override
  String get storageByteUnitGB => 'ГБ';

  @override
  String storageFileSaved(String path) {
    return 'Файл успешно сохранён: $path';
  }

  @override
  String storageUploadStatus(String name) {
    return 'Загрузка «$name» на сервер...';
  }

  @override
  String storageDownloadStatus(String name) {
    return 'Скачивание «$name»...';
  }

  @override
  String get terminalSniffUpdateTitle => 'Обновить данные панели?';

  @override
  String terminalSniffUpdateMsg(String name, String scheme, int port) {
    return 'Для сервера «$name» уже настроена aaPanel ($scheme://:$port). Обновить параметры на найденные?';
  }

  @override
  String get terminalSniffFoundTitle =>
      'Найдена aaPanel. Добавить во вкладку Панель?';

  @override
  String get terminalSniffSavedTitle => 'Готово. Данные aaPanel сохранены.';

  @override
  String get terminalSniffBtnOpenPanel => 'Открыть панель';

  @override
  String get terminalSniffBtnAdd => 'Добавить';

  @override
  String get terminalSniffBtnNo => 'Нет';

  @override
  String get panelNoHosts => 'Нет подключённых серверов';

  @override
  String get panelNoHostsSubtitle =>
      'Добавьте SSH-сервер, чтобы открыть его панель управления.';

  @override
  String get panelSearching => 'Поиск параметров aaPanel...';

  @override
  String get panelSearchingDetail =>
      'Выполняем команду bt default через отдельный SSH-канал…';

  @override
  String get panelNotFound => 'aaPanel не найдена на этом сервере';

  @override
  String get panelNotFoundHint =>
      'Убедитесь, что aaPanel установлена на сервере, или задайте порт и путь вручную.';

  @override
  String get panelBack => 'Назад';

  @override
  String get panelTunnelRunning => 'Туннель запущен';

  @override
  String panelTunnelRunningDesc(int port) {
    return 'Панель доступна по адресу 127.0.0.1:$port. Встроенный просмотрщик WebView2 недоступен. Откройте панель в системном браузере.';
  }

  @override
  String get keyLabelPublicKey => 'Публичный ключ (.pub)';

  @override
  String get keyLabelPassphrasePrompt =>
      'Парольная фраза ключа (если он зашифрован)';

  @override
  String get keyHintPassphraseOptional =>
      'Оставьте пустым, если ключ без пароля';

  @override
  String get keyPrivateSaved => 'Приватный ключ сохранён';

  @override
  String storageModalDeleteItemsTitle(int count) {
    return 'Удалить $count элементов?';
  }

  @override
  String storageModalDeleteItemsMsg(int count) {
    return 'Вы уверены, что хотите безвозвратно удалить выбранные элементы ($count шт.) с сервера? Это действие нельзя отменить.';
  }

  @override
  String storageModalDeleteItemTitle(String type) {
    return 'Удалить $type?';
  }

  @override
  String storageModalDeleteItemMsg(String name) {
    return 'Вы уверены, что хотите удалить «$name» с сервера? Это действие нельзя отменить.';
  }

  @override
  String get storageDeleteFolder => 'папку';

  @override
  String get storageDeleteFile => 'файл';

  @override
  String storageConfirmPrompt(String word) {
    return 'Для подтверждения введите слово «$word»:';
  }

  @override
  String storageBtnDeleteCount(int count) {
    return 'Удалить ($count)';
  }

  @override
  String get storageModalRenameTitle => 'Переименовать';

  @override
  String storageModalMoveTitle(String name) {
    return 'Переместить «$name»';
  }

  @override
  String get storageModalMoveHint => 'Укажите целевую папку на сервере:';

  @override
  String get storageBtnMove => 'Переместить';

  @override
  String get storageRenameNoSlashes =>
      'Имя не должно содержать слэшей и относительных путей.';

  @override
  String storageRenameAlreadyExists(String name) {
    return 'Элемент «$name» уже существует на сервере в этой папке.';
  }

  @override
  String get storageModalBinaryTitle => 'Бинарный файл';

  @override
  String storageModalBinaryMsg1(String name, String size) {
    return 'Файл «$name» ($size) является сжатым бинарным файлом или системным образом (не текстовый документ).';
  }

  @override
  String get storageModalBinaryMsg2 =>
      'Попытка открыть его во встроенном редакторе вызовет ошибку декодирования. Рекомендуется скачать файл на компьютер.';

  @override
  String get storageBtnDownloadToPc => 'Скачать на компьютер';

  @override
  String get storageBtnSaveToServer => 'Сохранить на сервер';

  @override
  String get storageBtnSaving => 'Сохранение...';

  @override
  String get storageEditorSaved => 'Файл сохранён на сервере';

  @override
  String storageEditorError(String error) {
    return 'Ошибка сохранения: $error';
  }

  @override
  String get storageErrNoServers => 'Нет доступных серверов';

  @override
  String get storageErrDirsNotSupported =>
      'Выбраны только папки. Скачивание каталогов целиком не поддерживается.';

  @override
  String storageBatchPreparing(int count) {
    return 'Подготовка к скачиванию $count файлов...';
  }

  @override
  String storageBatchDownloading(int current, int total, String name) {
    return 'Скачивание [$current/$total]: «$name»';
  }

  @override
  String storageBatchDone(int saved, int failed) {
    return 'Скачивание завершено: сохранено $saved, с ошибкой: $failed';
  }

  @override
  String storageBatchSuccess(int count, String folder) {
    return 'Успешно скачано файлов: $count в $folder';
  }

  @override
  String get panelFoundTitle => 'Найдена aaPanel';

  @override
  String get panelFoundSubtitle =>
      'Найдены параметры подключения к панели на сервере:';

  @override
  String get panelTunnelBroken => 'Соединение с туннелем разорвано';

  @override
  String panelWebviewUnavailableDesc(int port) {
    return 'Панель доступна по адресу 127.0.0.1:$port. Встроенный просмотрщик WebView2 недоступен. Откройте панель в системном браузере.';
  }

  @override
  String panelErrorForward(int port, String scheme) {
    return 'Соединение с портом $port на сервере отклонено или сброшено. Возможно, aaPanel настроена на другом порту или требует $scheme.';
  }

  @override
  String panelErrorLoad(String error, String scheme, int port) {
    return 'Не удалось открыть страницу aaPanel ($error). Возможно, сервер работает через $scheme или указан неверный порт ($port).';
  }

  @override
  String panelErrorStart(String error) {
    return 'Ошибка запуска туннеля aaPanel: $error';
  }

  @override
  String get panelErrorSearch =>
      'Не удалось подключиться к серверу для поиска aaPanel';

  @override
  String get hostKeyNewDesc =>
      'Вы подключаетесь к этому серверу впервые. Проверьте отпечаток ключа перед продолжением:';

  @override
  String get hostKeyMismatchDesc =>
      'Возможна подмена сервера (Man-in-the-Middle атака). Если вы не переустанавливали сервер и не меняли ключи сами, не продолжайте.';

  @override
  String get vaultCorruptedTitle => 'Данные повреждены';

  @override
  String get vaultCorruptedDesc =>
      'Не удалось проверить подлинность зашифрованных данных (ошибка MAC). Данные могли быть повреждены или изменены посторонней программой.';

  @override
  String vaultCorruptedPrompt(String word) {
    return 'Чтобы продолжить работу, необходимо сбросить хранилище. Для подтверждения сброса введите слово «$word»:';
  }

  @override
  String get vaultCorruptedBtn => 'Сбросить хранилище';

  @override
  String get wordReset => 'СБРОСИТЬ';

  @override
  String get migrationTitle => 'Нужно задать мастер-пароль заново';

  @override
  String get migrationDesc =>
      'В новой версии CLAVIS реализовано настоящее сквозное шифрование хранилища (Argon2id + AES-256-GCM). Ваши серверы, ключи и история сохранены, но мастер-пароль необходимо установить заново.';

  @override
  String get migrationNewPasswordHint => 'Новый мастер-пароль (от 8 символов)';

  @override
  String get migrationConfirmPasswordHint => 'Повторите мастер-пароль';

  @override
  String get migrationBtnNoPassword => 'Использовать без пароля';

  @override
  String get migrationBtnSave => 'Сохранить и войти';

  @override
  String get migrationErrLength =>
      'Пароль должен содержать не менее 8 символов';

  @override
  String get migrationErrMismatch => 'Пароли не совпадают';

  @override
  String get migrationErrUpdate => 'Ошибка обновления профиля';

  @override
  String get keyErrorPastePrivate => 'Вставьте приватный ключ';

  @override
  String get keyPublicNotSpecified => 'Открытая часть не указана';

  @override
  String tunnelErrorStart(String error) {
    return '▲ Ошибка запуска туннеля: $error';
  }

  @override
  String get tooltipCollapseSidebar => 'Скрыть панель (Ctrl+B)';

  @override
  String get tooltipExpandSidebar => 'Показать панель (Ctrl+B)';

  @override
  String get settingSshConfigIntegrationTitle => 'Интеграция с OpenSSH config';

  @override
  String get settingSshConfigIntegrationSubtitle =>
      'Подсказывать серверы из системного файла ~/.ssh/config в окне быстрого подключения';
}
