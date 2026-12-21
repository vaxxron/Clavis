// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get languageStepTitle => 'Choose language / Выберите язык';

  @override
  String get languageStepSubtitle => 'CLAVIS interface adapts immediately';

  @override
  String get languageRussian => 'Русский';

  @override
  String get languageEnglish => 'English';

  @override
  String get btnContinue => 'Continue';

  @override
  String get btnBack => 'Back';

  @override
  String get btnSkip => 'Skip';

  @override
  String get btnCancel => 'Cancel';

  @override
  String get btnCreate => 'Create';

  @override
  String get btnSave => 'Save';

  @override
  String get btnCopy => 'Copy';

  @override
  String get btnDelete => 'Delete';

  @override
  String get btnDisable => 'Disable';

  @override
  String get btnChange => 'Change';

  @override
  String get btnNewConnection => 'New connection';

  @override
  String get sectionRecentServers => 'RECENT SERVERS';

  @override
  String get searchNoResults => 'Nothing found';

  @override
  String get wordDelete => 'DELETE';

  @override
  String get wordClear => 'CLEAR';

  @override
  String get wordAccept => 'ACCEPT';

  @override
  String get hostKeyNewTitle => 'New server';

  @override
  String get hostKeyNewSubtitle =>
      'You are connecting to this server for the first time. Verify the host key fingerprint before proceeding:';

  @override
  String get hostKeyBtnTrust => 'Trust and connect';

  @override
  String get hostKeyMismatchTitle => 'WARNING: Server fingerprint changed';

  @override
  String get hostKeyMismatchWarning =>
      'Possible server impersonation (MITM attack). If you did not reinstall the server or change keys yourself, do not proceed.';

  @override
  String get hostKeyOldFingerprint => 'Previous fingerprint:';

  @override
  String get hostKeyNewFingerprint => 'New received fingerprint:';

  @override
  String hostKeyConfirmAcceptPrompt(String word) {
    return 'To confirm, enter the word «$word»:';
  }

  @override
  String get hostKeyBtnAcceptNew => 'Accept new key';

  @override
  String get settingsTrustedHostsTitle => 'Trusted servers';

  @override
  String get settingsTrustedHostsSubtitle =>
      'Saved host key fingerprints (Known Hosts)';

  @override
  String get settingsTrustedHostsEmpty => 'Trusted servers list is empty';

  @override
  String get btnForget => 'Forget';

  @override
  String get btnForgetAll => 'Clear all';

  @override
  String get dialogForgetAllTitle => 'Clear trusted servers list?';

  @override
  String get dialogForgetAllMsg =>
      'On your next connection to each server, you will need to re-verify its host key fingerprint.';

  @override
  String get masterPasswordStepTitle => 'Create master password';

  @override
  String get masterPasswordStepSubtitle =>
      'It protects your server passwords and private keys. Everything stays strictly on this computer.';

  @override
  String get passwordLabel => 'Password';

  @override
  String get passwordRepeatLabel => 'Repeat password';

  @override
  String get passwordHint => 'At least 8 characters';

  @override
  String get strengthTooShort => 'Too short';

  @override
  String get strengthWeak => 'Weak';

  @override
  String get strengthFair => 'Fair';

  @override
  String get strengthGood => 'Good';

  @override
  String get strengthStrong => 'Strong';

  @override
  String get warningLossHeader =>
      'If you forget your master password, data recovery is impossible.';

  @override
  String get checkboxLossAcknowledge =>
      'I understand that the password cannot be recovered';

  @override
  String get btnWithoutPassword => 'No password';

  @override
  String get withoutPasswordDialogTitle => 'Continue without password?';

  @override
  String get withoutPasswordDialogBody =>
      'Your data will be protected only by your Windows user account. Anyone logged into your profile will be able to open CLAVIS. You can set a password later in Settings.';

  @override
  String get btnConfirmWithoutPassword => 'Continue anyway';

  @override
  String get errorPasswordTooShort =>
      'Password must be at least 8 characters long';

  @override
  String get errorPasswordTooWeak =>
      'Password is too weak (fair or higher required)';

  @override
  String get errorPasswordsMismatch => 'Passwords do not match';

  @override
  String get errorAcknowledgeRequired =>
      'Please acknowledge that password recovery is impossible';

  @override
  String get doneStepTitle => 'All done';

  @override
  String get doneStepSubtitle =>
      'You can configure your first server connection now or do it later.';

  @override
  String get btnAddFirstServer => 'Add first server';

  @override
  String get lockScreenTitle => 'Enter master password';

  @override
  String get btnUnlock => 'Unlock';

  @override
  String get errorWrongPassword => 'Incorrect password';

  @override
  String lockCooldownMessage(int seconds) {
    return 'Try again in ${seconds}s';
  }

  @override
  String get settingsSecurityTitle => 'Security';

  @override
  String get settingsMasterPassword => 'Master Password';

  @override
  String get settingsNoPasswordDesc =>
      'Not set. The app opens without password prompt';

  @override
  String get settingsWithPasswordDesc => 'Requested on application launch';

  @override
  String get btnSetPassword => 'Set password';

  @override
  String get btnChangePassword => 'Change password';

  @override
  String get btnDisablePassword => 'Disable password';

  @override
  String get currentPasswordLabel => 'Current password';

  @override
  String get newPasswordLabel => 'New password';

  @override
  String get confirmNewPasswordLabel => 'Repeat new password';

  @override
  String get modalSetPasswordTitle => 'Set master password';

  @override
  String get modalSetPasswordDesc =>
      'Password will be requested on each application launch.';

  @override
  String get modalChangePasswordTitle => 'Change master password';

  @override
  String get modalDisablePasswordTitle => 'Disable master password?';

  @override
  String get modalDisablePasswordDesc =>
      'The application will open without password prompt. Data will be protected only by your Windows user account.';

  @override
  String get errorWrongCurrentPassword => 'Incorrect current password';

  @override
  String get navConnect => 'Connect';

  @override
  String get navServers => 'Servers';

  @override
  String get navTunnels => 'Tunnels';

  @override
  String get navKeys => 'Keys';

  @override
  String get navStorage => 'Storage';

  @override
  String get navPanel => 'Panel';

  @override
  String get navSettings => 'Settings';

  @override
  String get searchPlaceholder => 'Search servers...';

  @override
  String get sectionHosts => 'Hosts';

  @override
  String get noSavedHosts => 'No saved servers';

  @override
  String get btnLock => 'Lock';

  @override
  String get tooltipNewConnection => 'New connection (Ctrl+N)';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsSubtitle =>
      'Interface configuration, terminal parameters, and security.';

  @override
  String get sectionAppearance => 'Appearance';

  @override
  String get settingLanguageTitle => 'Interface language';

  @override
  String get settingLanguageSubtitle => 'Russian or English';

  @override
  String get settingThemeTitle => 'Theme';

  @override
  String get settingThemeDark => 'Dark';

  @override
  String get settingThemeMonochrome => 'Monochrome';

  @override
  String get settingFontTitle => 'Terminal font';

  @override
  String get settingFontSubtitle => 'Monospace typeface for console output';

  @override
  String get settingFontSizeTitle => 'Terminal font size';

  @override
  String get settingFontSizeSubtitle => 'Text size in console';

  @override
  String get previewConsole => 'Console preview:';

  @override
  String get sectionTerminal => 'Terminal';

  @override
  String get settingCursorTitle => 'Cursor shape';

  @override
  String get settingCursorSubtitle => 'Active position cursor style in console';

  @override
  String get cursorBlock => 'Block';

  @override
  String get cursorBar => 'Bar';

  @override
  String get settingScrollbackTitle => 'History scrollback buffer';

  @override
  String get settingScrollbackSubtitle =>
      'Number of scroll lines in active session';

  @override
  String get settingEncryptionTitle => 'Data encryption';

  @override
  String get settingEncryptionSubtitle =>
      'Data is encrypted with master password (Argon2id + AES-256-GCM)';

  @override
  String get settingEncryptionSubtitleWithPassword =>
      'Data is encrypted with master password (Argon2id + AES-256-GCM)';

  @override
  String get settingEncryptionSubtitleNoPassword =>
      'Data is encrypted with a key protected by your Windows account';

  @override
  String get encryptionActive => 'Active';

  @override
  String get settingClearDataTitle => 'Clear all data';

  @override
  String get settingClearDataSubtitle =>
      'Permanently erase all saved hosts, keys, and settings';

  @override
  String get btnClearData => 'Clear data';

  @override
  String get sectionAbout => 'About';

  @override
  String get aboutTagline => 'Free, local, yours.';

  @override
  String get dialogDeleteServerTitle => 'Delete server';

  @override
  String dialogDeleteServerMsg(String name, String host, int port) {
    return 'Are you sure you want to delete server «$name» ($host:$port)? This action cannot be undone.';
  }

  @override
  String dialogConfirmPrompt(String word) {
    return 'To confirm, enter the word «$word»:';
  }

  @override
  String get dialogDeleteServerBtn => 'Delete server';

  @override
  String get dialogDeleteTunnelTitle => 'Delete tunnel';

  @override
  String dialogDeleteTunnelMsg(String name, int port) {
    return 'Are you sure you want to delete tunnel «$name» (127.0.0.1:$port)? This action cannot be undone.';
  }

  @override
  String get dialogDeleteTunnelBtn => 'Delete tunnel';

  @override
  String get dialogDeleteKeyTitle => 'Delete SSH key';

  @override
  String dialogDeleteKeyMsg(String name) {
    return 'Are you sure you want to delete key «$name»? If used by servers, access with this key will become impossible.';
  }

  @override
  String get dialogDeleteKeyBtn => 'Delete key';

  @override
  String get dialogClearAllTitle => 'Clear all local data?';

  @override
  String get dialogClearAllMsg =>
      'All saved hosts, SSH keys, tunnels, and settings will be permanently deleted.';

  @override
  String get dialogClearAllBtn => 'Erase all';

  @override
  String get snackbarDataCleared => 'All local data has been erased';

  @override
  String get tunnelsHeaderTitle => 'SSH Tunnels';

  @override
  String get tunnelsHeaderSubtitle =>
      'Secure port forwarding to databases and local services.';

  @override
  String get tunnelsBtnNew => 'New tunnel';

  @override
  String get tunnelsEmptyTitle => 'No active SSH tunnels';

  @override
  String get tunnelsEmptySubtitle =>
      'Create secure port forwarding for databases or web services.';

  @override
  String get tunnelRunning => 'Running';

  @override
  String get tunnelStopped => 'Stopped';

  @override
  String get tunnelBtnStart => 'Start';

  @override
  String get tunnelBtnStop => 'Stop';

  @override
  String get keysHeaderTitle => 'SSH Keys';

  @override
  String get keysHeaderSubtitle =>
      'Local secure storage of private keys for passwordless access.';

  @override
  String get keysBtnCreate => 'Create key';

  @override
  String get keysEmptyTitle => 'No saved SSH keys';

  @override
  String get keysEmptySubtitle =>
      'Create or import a key for passwordless server access.';

  @override
  String get storageColName => 'NAME';

  @override
  String get storageColSize => 'SIZE';

  @override
  String get storageColModified => 'MODIFIED';

  @override
  String get storageEmpty => 'Directory is empty';

  @override
  String get storageRetry => 'Retry connection';

  @override
  String get storageSecurityNote =>
      'SFTP over SSH — end-to-end encryption. Files are transferred directly without third-party servers.';

  @override
  String get panelBtnOpen => 'Open panel';

  @override
  String get panelBtnConfigure => 'Configure panel';

  @override
  String get panelTunnelActive => 'active';

  @override
  String get panelBtnCopyLogin => 'Copy login';

  @override
  String get panelBtnCopyPassword => 'Copy password';

  @override
  String get panelBtnOpenBrowser => 'In browser';

  @override
  String get panelBtnRefresh => 'Refresh';

  @override
  String get panelBtnClose => 'Close panel';

  @override
  String get panelDeleteSettings => 'Delete settings';

  @override
  String get panelNotConnectedTitle => 'Panel not connected for this server';

  @override
  String get panelNotConnectedSubtitle =>
      'Automatically find aaPanel on server or specify settings manually';

  @override
  String get panelBtnAutoSearch => 'Find automatically';

  @override
  String get panelBtnAddManual => 'Add manually';

  @override
  String get panelConfigTitle => 'aaPanel Settings';

  @override
  String get panelProtocol => 'Protocol';

  @override
  String get panelPort => 'Panel port';

  @override
  String get panelEntryPath => 'Secret entrance path (entryPath)';

  @override
  String get panelUsername => 'Panel username';

  @override
  String get panelPassword => 'Panel password';

  @override
  String get panelBtnSaveAndOpen => 'Save and open';

  @override
  String get panelSwitchToHttps => 'Switch to HTTPS';

  @override
  String get panelSwitchToHttp => 'Switch to HTTP';

  @override
  String get sessionConnecting => 'Connecting...';

  @override
  String get sessionDisconnect => 'Disconnect';

  @override
  String get sessionReconnect => 'Reconnect';

  @override
  String get quickConnectPlaceholder => 'user@host:port or server name...';

  @override
  String get quickConnectNoMatches => 'No matches. Enter user@host to connect.';

  @override
  String get quickConnectNewConnection => 'new connection';

  @override
  String get quickConnectHintSelect => '↑↓ Select';

  @override
  String get quickConnectHintConnect => 'Enter Connect';

  @override
  String get quickConnectHintComplete => 'Tab Complete';

  @override
  String get quickConnectHintClose => 'Esc Close';

  @override
  String get addHostTitleNew => 'New SSH Server';

  @override
  String get addHostTitleEdit => 'Edit Server';

  @override
  String get addHostLabelName => 'Connection name';

  @override
  String get addHostLabelHost => 'Server address (IP or domain)';

  @override
  String get addHostLabelPort => 'Port';

  @override
  String get addHostLabelUser => 'Username';

  @override
  String get addHostLabelAuth => 'Authentication';

  @override
  String get addHostAuthPassword => 'Password';

  @override
  String get addHostAuthKey => 'SSH Key';

  @override
  String get addHostLabelUserPassword => 'User password';

  @override
  String get addHostLabelSavedKey => 'Saved SSH Key';

  @override
  String get addHostCustomKey => 'Insert key manually...';

  @override
  String get addHostLabelPrivateKey => 'Private key (OpenSSH / PEM)';

  @override
  String get addHostLabelPassphrase => 'Key passphrase (optional)';

  @override
  String addHostDupExact(String name) {
    return 'Host already exists: $name';
  }

  @override
  String get addHostDupOpenExisting => 'Open it';

  @override
  String addHostDupSameAddress(String user) {
    return 'Server already has user $user. Add another?';
  }

  @override
  String get windowBtnMinimize => 'Minimize';

  @override
  String get windowBtnMaximize => 'Maximize';

  @override
  String get windowBtnRestore => 'Restore';

  @override
  String get windowBtnClose => 'Close';

  @override
  String get lockPromptNoPasswordTitle => 'Master password not set';

  @override
  String get lockPromptNoPasswordMsg =>
      'You are using no-password mode. To lock the application and protect your server data, please set a master password first.';

  @override
  String get lockPromptSetPasswordBtn => 'Set password';

  @override
  String get lockTooltipWithPassword => 'Lock (Ctrl+L)';

  @override
  String get lockTooltipNoPassword => 'Set password and lock (Ctrl+L)';

  @override
  String get panelConfiguredTitle => 'aaPanel configured';

  @override
  String get panelRemoteAddress => 'Remote address';

  @override
  String get panelLogin => 'Username';

  @override
  String get panelPasswordLabel => 'Password';

  @override
  String get panelBtnEdit => 'Edit';

  @override
  String get panelLoginCopied => 'Username copied';

  @override
  String get panelPasswordCopied => 'Password copied (clears in 30 sec)';

  @override
  String get panelSelectHost => 'Select server';

  @override
  String panelActiveWithPort(int port) {
    return 'active :$port';
  }

  @override
  String panelErrorResetHint(int port, String scheme) {
    return 'Connection to port $port on the server was rejected or reset. aaPanel might be running on a different port or require $scheme.';
  }

  @override
  String get keyModalNewTitle => 'New SSH Key';

  @override
  String get keyTabGenerate => 'Generate';

  @override
  String get keyTabImport => 'Import';

  @override
  String get keyLabelName => 'Key name';

  @override
  String get keyLabelAlgorithm => 'Key type';

  @override
  String get keyAlgorithmEd25519 => 'ED25519 (Recommended, secure)';

  @override
  String get keyAlgorithmRsa => 'RSA 4096 (Legacy compatibility)';

  @override
  String get keyLabelPassphrase => 'Passphrase (optional)';

  @override
  String get keyHintPassphrase => 'Leave empty for no passphrase';

  @override
  String get keyBtnGenerating => 'Generating...';

  @override
  String get keyBtnSave => 'Save';

  @override
  String get keyBtnGenerate => 'Generate';

  @override
  String get keyErrorNameRequired => 'Key name is required';

  @override
  String get keyErrorPasteRequired => 'Paste private key or select a file';

  @override
  String get keyBtnCopyPublic => 'Copy public key';

  @override
  String get keyPublicCopied => 'Public key copied to clipboard';

  @override
  String get keySearchPlaceholder => 'Search keys...';

  @override
  String get keyImportFromFile => 'Select key file...';

  @override
  String get keyPrivatePasteLabel => 'Private key (OpenSSH / PEM)';

  @override
  String get tunnelModalNewTitle => 'New SSH Tunnel';

  @override
  String get tunnelLabelName => 'Tunnel name';

  @override
  String get tunnelLabelTargetServer => 'Target server';

  @override
  String get tunnelLabelLocalPort => 'Local port';

  @override
  String get tunnelLabelRemotePort => 'Remote port';

  @override
  String get tunnelLabelRemoteHost => 'Remote destination address';

  @override
  String get tunnelHintRemoteHost => '127.0.0.1 (local service)';

  @override
  String get tunnelBtnCreate => 'Create tunnel';

  @override
  String get tunnelErrorNoServer => 'First add at least one server to Clavis';

  @override
  String get tunnelErrorName => 'Tunnel name is required';

  @override
  String get tunnelErrorLocalPort => 'Local port must be between 1 and 65535';

  @override
  String get tunnelErrorRemotePort => 'Remote port must be between 1 and 65535';

  @override
  String tunnelErrorLocalPortInUse(int port) {
    return 'Local port $port is already in use by another tunnel';
  }

  @override
  String get tunnelCopied => 'Copied';

  @override
  String get tunnelServerDeleted => 'Server deleted';

  @override
  String get tunnelServerUnavailable => 'unavailable';

  @override
  String get storageBusy => 'Wait for the file transfer to finish';

  @override
  String get storageUp => 'Parent directory';

  @override
  String get storageUploadFiles => 'Upload files';

  @override
  String get storageUploadFolder => 'Upload folder';

  @override
  String get storageBtnUpload => 'Upload';

  @override
  String get storageBtnNewFolder => 'Folder';

  @override
  String get storageBtnSelect => 'Select';

  @override
  String get storageBtnCancelSelect => 'Cancel';

  @override
  String storageSelectedCount(int count) {
    return 'Selected: $count';
  }

  @override
  String storageBtnDownloadSelected(int count) {
    return 'Download ($count)';
  }

  @override
  String get storageBtnDeleteSelected => 'Delete';

  @override
  String storageBtnSelectAll(int count) {
    return 'Select all ($count)';
  }

  @override
  String get storageBtnDeselectAll => 'Deselect all';

  @override
  String get storagePathPlaceholder => 'Enter path (Enter)...';

  @override
  String get storageNoHostsTitle => 'No connected hosts';

  @override
  String get storageNoHostsSubtitle =>
      'Add a server to Clavis to access secure SFTP storage.';

  @override
  String get storageContextDownload => 'Download to computer';

  @override
  String get storageContextEdit => 'View / Edit';

  @override
  String get storageContextCopyPath => 'Copy path';

  @override
  String get storageContextRename => 'Rename';

  @override
  String get storageContextMove => 'Move';

  @override
  String get storageContextProperties => 'Properties';

  @override
  String get storageContextDelete => 'Delete';

  @override
  String storagePathCopied(String path) {
    return 'Path copied: $path';
  }

  @override
  String get storageModalNewFolderTitle => 'New folder';

  @override
  String get storageModalNewFolderHint => 'Folder name';

  @override
  String storageModalPropertiesTitle(String name) {
    return 'Properties: $name';
  }

  @override
  String get storagePropName => 'Name:';

  @override
  String get storagePropType => 'Type:';

  @override
  String get storagePropFolder => 'Directory (Folder)';

  @override
  String get storagePropFile => 'File';

  @override
  String get storagePropSize => 'Size:';

  @override
  String get storagePropFullPath => 'Full path:';

  @override
  String get storagePropModified => 'Modified:';

  @override
  String get storageBtnClose => 'Close';

  @override
  String get storageByteUnitB => 'B';

  @override
  String get storageByteUnitKB => 'KB';

  @override
  String get storageByteUnitMB => 'MB';

  @override
  String get storageByteUnitGB => 'GB';

  @override
  String storageFileSaved(String path) {
    return 'File saved successfully: $path';
  }

  @override
  String storageUploadStatus(String name) {
    return 'Uploading «$name» to server...';
  }

  @override
  String storageDownloadStatus(String name) {
    return 'Downloading «$name»...';
  }

  @override
  String get terminalSniffUpdateTitle => 'Update panel data?';

  @override
  String terminalSniffUpdateMsg(String name, String scheme, int port) {
    return 'Server «$name» already has aaPanel configured ($scheme://:$port). Update settings with the detected ones?';
  }

  @override
  String get terminalSniffFoundTitle => 'aaPanel detected. Add to Panel tab?';

  @override
  String get terminalSniffSavedTitle => 'Done. aaPanel credentials saved.';

  @override
  String get terminalSniffBtnOpenPanel => 'Open panel';

  @override
  String get terminalSniffBtnAdd => 'Add';

  @override
  String get terminalSniffBtnNo => 'No';

  @override
  String get panelNoHosts => 'No connected servers';

  @override
  String get panelNoHostsSubtitle =>
      'Add an SSH server to open its control panel.';

  @override
  String get panelSearching => 'Searching for aaPanel credentials...';

  @override
  String get panelSearchingDetail =>
      'Executing bt default command via separate SSH channel...';

  @override
  String get panelNotFound => 'aaPanel was not found on this server';

  @override
  String get panelNotFoundHint =>
      'Ensure aaPanel is installed on the server, or enter port and entry path manually.';

  @override
  String get panelBack => 'Back';

  @override
  String get panelTunnelRunning => 'Tunnel active';

  @override
  String panelTunnelRunningDesc(int port) {
    return 'Panel is available at 127.0.0.1:$port. Embedded WebView2 is unavailable. Open the panel in system browser.';
  }

  @override
  String get keyLabelPublicKey => 'Public key (.pub)';

  @override
  String get keyLabelPassphrasePrompt => 'Key passphrase (if encrypted)';

  @override
  String get keyHintPassphraseOptional => 'Leave empty if key is unencrypted';

  @override
  String get keyPrivateSaved => 'Private key saved';

  @override
  String storageModalDeleteItemsTitle(int count) {
    return 'Delete $count items?';
  }

  @override
  String storageModalDeleteItemsMsg(int count) {
    return 'Are you sure you want to permanently delete selected items ($count pcs) from the server? This action cannot be undone.';
  }

  @override
  String storageModalDeleteItemTitle(String type) {
    return 'Delete $type?';
  }

  @override
  String storageModalDeleteItemMsg(String name) {
    return 'Are you sure you want to delete «$name» from the server? This action cannot be undone.';
  }

  @override
  String get storageDeleteFolder => 'folder';

  @override
  String get storageDeleteFile => 'file';

  @override
  String storageConfirmPrompt(String word) {
    return 'To confirm, enter the word «$word»:';
  }

  @override
  String storageBtnDeleteCount(int count) {
    return 'Delete ($count)';
  }

  @override
  String get storageModalRenameTitle => 'Rename';

  @override
  String storageModalMoveTitle(String name) {
    return 'Move «$name»';
  }

  @override
  String get storageModalMoveHint => 'Specify destination folder on server:';

  @override
  String get storageBtnMove => 'Move';

  @override
  String get storageRenameNoSlashes =>
      'Name must not contain slashes or relative paths.';

  @override
  String storageRenameAlreadyExists(String name) {
    return 'Item «$name» already exists in this folder on the server.';
  }

  @override
  String get storageModalBinaryTitle => 'Binary file';

  @override
  String storageModalBinaryMsg1(String name, String size) {
    return 'File «$name» ($size) is a compressed binary file or disk image (not a text file).';
  }

  @override
  String get storageModalBinaryMsg2 =>
      'Attempting to open it in the built-in editor may cause a decoding error. It is recommended to download the file to your computer.';

  @override
  String get storageBtnDownloadToPc => 'Download to computer';

  @override
  String get storageBtnSaveToServer => 'Save to server';

  @override
  String get storageBtnSaving => 'Saving...';

  @override
  String get storageEditorSaved => 'File saved to server';

  @override
  String storageEditorError(String error) {
    return 'Save error: $error';
  }

  @override
  String get storageErrNoServers => 'No available servers';

  @override
  String get storageErrDirsNotSupported =>
      'Directories selected. Whole folder download is not supported.';

  @override
  String storageBatchPreparing(int count) {
    return 'Preparing to download $count files...';
  }

  @override
  String storageBatchDownloading(int current, int total, String name) {
    return 'Downloading [$current/$total]: «$name»';
  }

  @override
  String storageBatchDone(int saved, int failed) {
    return 'Download finished: saved $saved, failed: $failed';
  }

  @override
  String storageBatchSuccess(int count, String folder) {
    return 'Successfully downloaded $count files to $folder';
  }

  @override
  String get panelFoundTitle => 'Found aaPanel';

  @override
  String get panelFoundSubtitle =>
      'Found connection settings for panel on server:';

  @override
  String get panelTunnelBroken => 'Tunnel connection broken';

  @override
  String panelWebviewUnavailableDesc(int port) {
    return 'Panel is available at 127.0.0.1:$port. Embedded WebView2 is unavailable. Open the panel in system browser.';
  }

  @override
  String panelErrorForward(int port, String scheme) {
    return 'Connection to port $port on server was refused or reset. aaPanel may be running on a different port or requires $scheme.';
  }

  @override
  String panelErrorLoad(String error, String scheme, int port) {
    return 'Failed to load aaPanel page ($error). The server may be running via $scheme or an incorrect port was specified ($port).';
  }

  @override
  String panelErrorStart(String error) {
    return 'Failed to start aaPanel tunnel: $error';
  }

  @override
  String get panelErrorSearch =>
      'Failed to connect to server to search for aaPanel';

  @override
  String get hostKeyNewDesc =>
      'You are connecting to this server for the first time. Check the key fingerprint before proceeding:';

  @override
  String get hostKeyMismatchDesc =>
      'Possible server impersonation (Man-in-the-Middle attack). If you did not reinstall the server or change keys yourself, do not proceed.';

  @override
  String get vaultCorruptedTitle => 'Data corrupted';

  @override
  String get vaultCorruptedDesc =>
      'Failed to authenticate encrypted data (MAC error). Data may have been corrupted or modified by another program.';

  @override
  String vaultCorruptedPrompt(String word) {
    return 'To continue working, you must reset the vault. To confirm reset, enter the word «$word»:';
  }

  @override
  String get vaultCorruptedBtn => 'Reset vault';

  @override
  String get wordReset => 'RESET';

  @override
  String get migrationTitle => 'Master password must be set again';

  @override
  String get migrationDesc =>
      'The new version of CLAVIS features true end-to-end vault encryption (Argon2id + AES-256-GCM). Your servers, keys, and history are preserved, but the master password must be set again.';

  @override
  String get migrationNewPasswordHint =>
      'New master password (at least 8 chars)';

  @override
  String get migrationConfirmPasswordHint => 'Confirm master password';

  @override
  String get migrationBtnNoPassword => 'Continue without password';

  @override
  String get migrationBtnSave => 'Save and enter';

  @override
  String get migrationErrLength => 'Password must be at least 8 characters';

  @override
  String get migrationErrMismatch => 'Passwords do not match';

  @override
  String get migrationErrUpdate => 'Failed to update profile';

  @override
  String get keyErrorPastePrivate => 'Paste private key';

  @override
  String get keyPublicNotSpecified => 'Public key not specified';

  @override
  String tunnelErrorStart(String error) {
    return '▲ Failed to start tunnel: $error';
  }

  @override
  String get tooltipCollapseSidebar => 'Collapse sidebar (Ctrl+B)';

  @override
  String get tooltipExpandSidebar => 'Expand sidebar (Ctrl+B)';

  @override
  String get settingSshConfigIntegrationTitle => 'OpenSSH config integration';

  @override
  String get settingSshConfigIntegrationSubtitle =>
      'Suggest servers from system ~/.ssh/config in the Quick Connect palette';
}
