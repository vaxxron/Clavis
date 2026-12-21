import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru'),
  ];

  /// No description provided for @languageStepTitle.
  ///
  /// In ru, this message translates to:
  /// **'Выберите язык / Choose language'**
  String get languageStepTitle;

  /// No description provided for @languageStepSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Интерфейс CLAVIS адаптируется мгновенно'**
  String get languageStepSubtitle;

  /// No description provided for @languageRussian.
  ///
  /// In ru, this message translates to:
  /// **'Русский'**
  String get languageRussian;

  /// No description provided for @languageEnglish.
  ///
  /// In ru, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @btnContinue.
  ///
  /// In ru, this message translates to:
  /// **'Продолжить'**
  String get btnContinue;

  /// No description provided for @btnBack.
  ///
  /// In ru, this message translates to:
  /// **'Назад'**
  String get btnBack;

  /// No description provided for @btnSkip.
  ///
  /// In ru, this message translates to:
  /// **'Пропустить'**
  String get btnSkip;

  /// No description provided for @btnCancel.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get btnCancel;

  /// No description provided for @btnCreate.
  ///
  /// In ru, this message translates to:
  /// **'Создать'**
  String get btnCreate;

  /// No description provided for @btnSave.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить'**
  String get btnSave;

  /// No description provided for @btnCopy.
  ///
  /// In ru, this message translates to:
  /// **'Копировать'**
  String get btnCopy;

  /// No description provided for @btnDelete.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get btnDelete;

  /// No description provided for @btnDisable.
  ///
  /// In ru, this message translates to:
  /// **'Отключить'**
  String get btnDisable;

  /// No description provided for @btnChange.
  ///
  /// In ru, this message translates to:
  /// **'Сменить'**
  String get btnChange;

  /// No description provided for @btnNewConnection.
  ///
  /// In ru, this message translates to:
  /// **'Новое подключение'**
  String get btnNewConnection;

  /// No description provided for @sectionRecentServers.
  ///
  /// In ru, this message translates to:
  /// **'НЕДАВНИЕ СЕРВЕРЫ'**
  String get sectionRecentServers;

  /// No description provided for @searchNoResults.
  ///
  /// In ru, this message translates to:
  /// **'Ничего не найдено'**
  String get searchNoResults;

  /// No description provided for @wordDelete.
  ///
  /// In ru, this message translates to:
  /// **'УДАЛИТЬ'**
  String get wordDelete;

  /// No description provided for @wordClear.
  ///
  /// In ru, this message translates to:
  /// **'ОЧИСТИТЬ'**
  String get wordClear;

  /// No description provided for @wordAccept.
  ///
  /// In ru, this message translates to:
  /// **'ПРИНЯТЬ'**
  String get wordAccept;

  /// No description provided for @hostKeyNewTitle.
  ///
  /// In ru, this message translates to:
  /// **'Новый сервер'**
  String get hostKeyNewTitle;

  /// No description provided for @hostKeyNewSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Вы подключаетесь к этому серверу впервые. Проверьте отпечаток ключа перед продолжением:'**
  String get hostKeyNewSubtitle;

  /// No description provided for @hostKeyBtnTrust.
  ///
  /// In ru, this message translates to:
  /// **'Доверять и подключиться'**
  String get hostKeyBtnTrust;

  /// No description provided for @hostKeyMismatchTitle.
  ///
  /// In ru, this message translates to:
  /// **'ВНИМАНИЕ: отпечаток сервера изменился'**
  String get hostKeyMismatchTitle;

  /// No description provided for @hostKeyMismatchWarning.
  ///
  /// In ru, this message translates to:
  /// **'Возможна подмена сервера (Man-in-the-Middle атака). Если вы не переустанавливали сервер и не меняли ключи сами, не продолжайте.'**
  String get hostKeyMismatchWarning;

  /// No description provided for @hostKeyOldFingerprint.
  ///
  /// In ru, this message translates to:
  /// **'Предыдущий отпечаток:'**
  String get hostKeyOldFingerprint;

  /// No description provided for @hostKeyNewFingerprint.
  ///
  /// In ru, this message translates to:
  /// **'Новый полученный отпечаток:'**
  String get hostKeyNewFingerprint;

  /// No description provided for @hostKeyConfirmAcceptPrompt.
  ///
  /// In ru, this message translates to:
  /// **'Для подтверждения введите слово «{word}»:'**
  String hostKeyConfirmAcceptPrompt(String word);

  /// No description provided for @hostKeyBtnAcceptNew.
  ///
  /// In ru, this message translates to:
  /// **'Принять новый ключ'**
  String get hostKeyBtnAcceptNew;

  /// No description provided for @settingsTrustedHostsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Доверенные серверы'**
  String get settingsTrustedHostsTitle;

  /// No description provided for @settingsTrustedHostsSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Сохранённые отпечатки ключей серверов (Known Hosts)'**
  String get settingsTrustedHostsSubtitle;

  /// No description provided for @settingsTrustedHostsEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Список доверенных серверов пуст'**
  String get settingsTrustedHostsEmpty;

  /// No description provided for @btnForget.
  ///
  /// In ru, this message translates to:
  /// **'Забыть'**
  String get btnForget;

  /// No description provided for @btnForgetAll.
  ///
  /// In ru, this message translates to:
  /// **'Очистить список'**
  String get btnForgetAll;

  /// No description provided for @dialogForgetAllTitle.
  ///
  /// In ru, this message translates to:
  /// **'Очистить список доверенных серверов?'**
  String get dialogForgetAllTitle;

  /// No description provided for @dialogForgetAllMsg.
  ///
  /// In ru, this message translates to:
  /// **'При следующем подключении к каждому серверу потребуется подтвердить отпечаток ключа заново.'**
  String get dialogForgetAllMsg;

  /// No description provided for @masterPasswordStepTitle.
  ///
  /// In ru, this message translates to:
  /// **'Создайте мастер-пароль'**
  String get masterPasswordStepTitle;

  /// No description provided for @masterPasswordStepSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Он защищает пароли и ключи ваших серверов. Всё хранится только на этом компьютере.'**
  String get masterPasswordStepSubtitle;

  /// No description provided for @passwordLabel.
  ///
  /// In ru, this message translates to:
  /// **'Пароль'**
  String get passwordLabel;

  /// No description provided for @passwordRepeatLabel.
  ///
  /// In ru, this message translates to:
  /// **'Повторите пароль'**
  String get passwordRepeatLabel;

  /// No description provided for @passwordHint.
  ///
  /// In ru, this message translates to:
  /// **'Минимум 8 символов'**
  String get passwordHint;

  /// No description provided for @strengthTooShort.
  ///
  /// In ru, this message translates to:
  /// **'Слишком короткий'**
  String get strengthTooShort;

  /// No description provided for @strengthWeak.
  ///
  /// In ru, this message translates to:
  /// **'Слабый'**
  String get strengthWeak;

  /// No description provided for @strengthFair.
  ///
  /// In ru, this message translates to:
  /// **'Средний'**
  String get strengthFair;

  /// No description provided for @strengthGood.
  ///
  /// In ru, this message translates to:
  /// **'Хороший'**
  String get strengthGood;

  /// No description provided for @strengthStrong.
  ///
  /// In ru, this message translates to:
  /// **'Отличный'**
  String get strengthStrong;

  /// No description provided for @warningLossHeader.
  ///
  /// In ru, this message translates to:
  /// **'Если вы забудете мастер-пароль, восстановить данные невозможно.'**
  String get warningLossHeader;

  /// No description provided for @checkboxLossAcknowledge.
  ///
  /// In ru, this message translates to:
  /// **'Я понимаю, что пароль нельзя восстановить'**
  String get checkboxLossAcknowledge;

  /// No description provided for @btnWithoutPassword.
  ///
  /// In ru, this message translates to:
  /// **'Без пароля'**
  String get btnWithoutPassword;

  /// No description provided for @withoutPasswordDialogTitle.
  ///
  /// In ru, this message translates to:
  /// **'Продолжить без пароля?'**
  String get withoutPasswordDialogTitle;

  /// No description provided for @withoutPasswordDialogBody.
  ///
  /// In ru, this message translates to:
  /// **'Данные будут защищены только вашей учётной записью Windows. Любой, кто работает под вашим профилем, сможет открыть CLAVIS. Пароль можно включить позже в настройках.'**
  String get withoutPasswordDialogBody;

  /// No description provided for @btnConfirmWithoutPassword.
  ///
  /// In ru, this message translates to:
  /// **'Всё равно продолжить'**
  String get btnConfirmWithoutPassword;

  /// No description provided for @errorPasswordTooShort.
  ///
  /// In ru, this message translates to:
  /// **'Пароль должен содержать не менее 8 символов'**
  String get errorPasswordTooShort;

  /// No description provided for @errorPasswordTooWeak.
  ///
  /// In ru, this message translates to:
  /// **'Слишком слабый пароль (требуется как минимум средний)'**
  String get errorPasswordTooWeak;

  /// No description provided for @errorPasswordsMismatch.
  ///
  /// In ru, this message translates to:
  /// **'Пароли не совпадают'**
  String get errorPasswordsMismatch;

  /// No description provided for @errorAcknowledgeRequired.
  ///
  /// In ru, this message translates to:
  /// **'Подтвердите понимание риска потери данных'**
  String get errorAcknowledgeRequired;

  /// No description provided for @doneStepTitle.
  ///
  /// In ru, this message translates to:
  /// **'Всё готово'**
  String get doneStepTitle;

  /// No description provided for @doneStepSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Вы можете настроить первое подключение прямо сейчас или сделать это позже.'**
  String get doneStepSubtitle;

  /// No description provided for @btnAddFirstServer.
  ///
  /// In ru, this message translates to:
  /// **'Добавить первый сервер'**
  String get btnAddFirstServer;

  /// No description provided for @lockScreenTitle.
  ///
  /// In ru, this message translates to:
  /// **'Введите мастер-пароль'**
  String get lockScreenTitle;

  /// No description provided for @btnUnlock.
  ///
  /// In ru, this message translates to:
  /// **'Разблокировать'**
  String get btnUnlock;

  /// No description provided for @errorWrongPassword.
  ///
  /// In ru, this message translates to:
  /// **'Неверный пароль'**
  String get errorWrongPassword;

  /// No description provided for @lockCooldownMessage.
  ///
  /// In ru, this message translates to:
  /// **'Попробуйте снова через {seconds} с'**
  String lockCooldownMessage(int seconds);

  /// No description provided for @settingsSecurityTitle.
  ///
  /// In ru, this message translates to:
  /// **'Безопасность'**
  String get settingsSecurityTitle;

  /// No description provided for @settingsMasterPassword.
  ///
  /// In ru, this message translates to:
  /// **'Мастер-пароль'**
  String get settingsMasterPassword;

  /// No description provided for @settingsNoPasswordDesc.
  ///
  /// In ru, this message translates to:
  /// **'Не задан. Приложение открывается без пароля'**
  String get settingsNoPasswordDesc;

  /// No description provided for @settingsWithPasswordDesc.
  ///
  /// In ru, this message translates to:
  /// **'Запрашивается при запуске'**
  String get settingsWithPasswordDesc;

  /// No description provided for @btnSetPassword.
  ///
  /// In ru, this message translates to:
  /// **'Установить пароль'**
  String get btnSetPassword;

  /// No description provided for @btnChangePassword.
  ///
  /// In ru, this message translates to:
  /// **'Сменить пароль'**
  String get btnChangePassword;

  /// No description provided for @btnDisablePassword.
  ///
  /// In ru, this message translates to:
  /// **'Отключить пароль'**
  String get btnDisablePassword;

  /// No description provided for @currentPasswordLabel.
  ///
  /// In ru, this message translates to:
  /// **'Текущий пароль'**
  String get currentPasswordLabel;

  /// No description provided for @newPasswordLabel.
  ///
  /// In ru, this message translates to:
  /// **'Новый пароль'**
  String get newPasswordLabel;

  /// No description provided for @confirmNewPasswordLabel.
  ///
  /// In ru, this message translates to:
  /// **'Повторите новый пароль'**
  String get confirmNewPasswordLabel;

  /// No description provided for @modalSetPasswordTitle.
  ///
  /// In ru, this message translates to:
  /// **'Установить мастер-пароль'**
  String get modalSetPasswordTitle;

  /// No description provided for @modalSetPasswordDesc.
  ///
  /// In ru, this message translates to:
  /// **'Пароль будет запрашиваться при каждом запуске приложения.'**
  String get modalSetPasswordDesc;

  /// No description provided for @modalChangePasswordTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сменить мастер-пароль'**
  String get modalChangePasswordTitle;

  /// No description provided for @modalDisablePasswordTitle.
  ///
  /// In ru, this message translates to:
  /// **'Отключить мастер-пароль?'**
  String get modalDisablePasswordTitle;

  /// No description provided for @modalDisablePasswordDesc.
  ///
  /// In ru, this message translates to:
  /// **'Приложение будет открываться без запроса пароля. Данные будут защищены только вашей учётной записью Windows.'**
  String get modalDisablePasswordDesc;

  /// No description provided for @errorWrongCurrentPassword.
  ///
  /// In ru, this message translates to:
  /// **'Неверный текущий пароль'**
  String get errorWrongCurrentPassword;

  /// No description provided for @navConnect.
  ///
  /// In ru, this message translates to:
  /// **'Подключиться'**
  String get navConnect;

  /// No description provided for @navServers.
  ///
  /// In ru, this message translates to:
  /// **'Серверы'**
  String get navServers;

  /// No description provided for @navTunnels.
  ///
  /// In ru, this message translates to:
  /// **'Туннели'**
  String get navTunnels;

  /// No description provided for @navKeys.
  ///
  /// In ru, this message translates to:
  /// **'Ключи'**
  String get navKeys;

  /// No description provided for @navStorage.
  ///
  /// In ru, this message translates to:
  /// **'Хранилище'**
  String get navStorage;

  /// No description provided for @navPanel.
  ///
  /// In ru, this message translates to:
  /// **'Панель'**
  String get navPanel;

  /// No description provided for @navSettings.
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get navSettings;

  /// No description provided for @searchPlaceholder.
  ///
  /// In ru, this message translates to:
  /// **'Поиск серверов...'**
  String get searchPlaceholder;

  /// No description provided for @sectionHosts.
  ///
  /// In ru, this message translates to:
  /// **'Хосты'**
  String get sectionHosts;

  /// No description provided for @noSavedHosts.
  ///
  /// In ru, this message translates to:
  /// **'Нет сохранённых серверов'**
  String get noSavedHosts;

  /// No description provided for @btnLock.
  ///
  /// In ru, this message translates to:
  /// **'Заблокировать'**
  String get btnLock;

  /// No description provided for @tooltipNewConnection.
  ///
  /// In ru, this message translates to:
  /// **'Новое подключение (Ctrl+N)'**
  String get tooltipNewConnection;

  /// No description provided for @settingsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get settingsTitle;

  /// No description provided for @settingsSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Конфигурация интерфейса, параметров терминала и безопасности.'**
  String get settingsSubtitle;

  /// No description provided for @sectionAppearance.
  ///
  /// In ru, this message translates to:
  /// **'Внешний вид'**
  String get sectionAppearance;

  /// No description provided for @settingLanguageTitle.
  ///
  /// In ru, this message translates to:
  /// **'Язык интерфейса'**
  String get settingLanguageTitle;

  /// No description provided for @settingLanguageSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Русский или English'**
  String get settingLanguageSubtitle;

  /// No description provided for @settingThemeTitle.
  ///
  /// In ru, this message translates to:
  /// **'Тема оформления'**
  String get settingThemeTitle;

  /// No description provided for @settingThemeDark.
  ///
  /// In ru, this message translates to:
  /// **'Тёмная'**
  String get settingThemeDark;

  /// No description provided for @settingThemeMonochrome.
  ///
  /// In ru, this message translates to:
  /// **'Монохромная'**
  String get settingThemeMonochrome;

  /// No description provided for @settingFontTitle.
  ///
  /// In ru, this message translates to:
  /// **'Шрифт терминала'**
  String get settingFontTitle;

  /// No description provided for @settingFontSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Моноширинная гарнитура для вывода консоли'**
  String get settingFontSubtitle;

  /// No description provided for @settingFontSizeTitle.
  ///
  /// In ru, this message translates to:
  /// **'Размер шрифта терминала'**
  String get settingFontSizeTitle;

  /// No description provided for @settingFontSizeSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Размер текста в консоли'**
  String get settingFontSizeSubtitle;

  /// No description provided for @previewConsole.
  ///
  /// In ru, this message translates to:
  /// **'Предпросмотр консоли:'**
  String get previewConsole;

  /// No description provided for @sectionTerminal.
  ///
  /// In ru, this message translates to:
  /// **'Терминал'**
  String get sectionTerminal;

  /// No description provided for @settingCursorTitle.
  ///
  /// In ru, this message translates to:
  /// **'Форма курсора'**
  String get settingCursorTitle;

  /// No description provided for @settingCursorSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Стиль отображения активной позиции в консоли'**
  String get settingCursorSubtitle;

  /// No description provided for @cursorBlock.
  ///
  /// In ru, this message translates to:
  /// **'Блок'**
  String get cursorBlock;

  /// No description provided for @cursorBar.
  ///
  /// In ru, this message translates to:
  /// **'Полоска'**
  String get cursorBar;

  /// No description provided for @settingScrollbackTitle.
  ///
  /// In ru, this message translates to:
  /// **'Буфер строк истории'**
  String get settingScrollbackTitle;

  /// No description provided for @settingScrollbackSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Количество строк прокрутки в активной сессии'**
  String get settingScrollbackSubtitle;

  /// No description provided for @settingEncryptionTitle.
  ///
  /// In ru, this message translates to:
  /// **'Шифрование данных'**
  String get settingEncryptionTitle;

  /// No description provided for @settingEncryptionSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Данные зашифрованы мастер-паролем (Argon2id + AES-256-GCM)'**
  String get settingEncryptionSubtitle;

  /// No description provided for @settingEncryptionSubtitleWithPassword.
  ///
  /// In ru, this message translates to:
  /// **'Данные зашифрованы мастер-паролем (Argon2id + AES-256-GCM)'**
  String get settingEncryptionSubtitleWithPassword;

  /// No description provided for @settingEncryptionSubtitleNoPassword.
  ///
  /// In ru, this message translates to:
  /// **'Данные зашифрованы ключом, защищённым вашей учётной записью Windows'**
  String get settingEncryptionSubtitleNoPassword;

  /// No description provided for @encryptionActive.
  ///
  /// In ru, this message translates to:
  /// **'Активно'**
  String get encryptionActive;

  /// No description provided for @settingClearDataTitle.
  ///
  /// In ru, this message translates to:
  /// **'Очистить все данные'**
  String get settingClearDataTitle;

  /// No description provided for @settingClearDataSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Безвозвратно стереть все сохранённые хосты, ключи и настройки'**
  String get settingClearDataSubtitle;

  /// No description provided for @btnClearData.
  ///
  /// In ru, this message translates to:
  /// **'Очистить данные'**
  String get btnClearData;

  /// No description provided for @sectionAbout.
  ///
  /// In ru, this message translates to:
  /// **'О программе'**
  String get sectionAbout;

  /// No description provided for @aboutTagline.
  ///
  /// In ru, this message translates to:
  /// **'Бесплатный, локальный, твой.'**
  String get aboutTagline;

  /// No description provided for @dialogDeleteServerTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удаление сервера'**
  String get dialogDeleteServerTitle;

  /// No description provided for @dialogDeleteServerMsg.
  ///
  /// In ru, this message translates to:
  /// **'Вы действительно хотите удалить сервер «{name}» ({host}:{port})? Это действие нельзя отменить.'**
  String dialogDeleteServerMsg(String name, String host, int port);

  /// No description provided for @dialogConfirmPrompt.
  ///
  /// In ru, this message translates to:
  /// **'Для подтверждения введите слово «{word}»:'**
  String dialogConfirmPrompt(String word);

  /// No description provided for @dialogDeleteServerBtn.
  ///
  /// In ru, this message translates to:
  /// **'Удалить сервер'**
  String get dialogDeleteServerBtn;

  /// No description provided for @dialogDeleteTunnelTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удаление туннеля'**
  String get dialogDeleteTunnelTitle;

  /// No description provided for @dialogDeleteTunnelMsg.
  ///
  /// In ru, this message translates to:
  /// **'Вы действительно хотите удалить туннель «{name}» (127.0.0.1:{port})? Это действие нельзя отменить.'**
  String dialogDeleteTunnelMsg(String name, int port);

  /// No description provided for @dialogDeleteTunnelBtn.
  ///
  /// In ru, this message translates to:
  /// **'Удалить туннель'**
  String get dialogDeleteTunnelBtn;

  /// No description provided for @dialogDeleteKeyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удаление SSH-ключа'**
  String get dialogDeleteKeyTitle;

  /// No description provided for @dialogDeleteKeyMsg.
  ///
  /// In ru, this message translates to:
  /// **'Вы действительно хотите удалить ключ «{name}»? Если ключ используется серверами, доступ по нему станет невозможен.'**
  String dialogDeleteKeyMsg(String name);

  /// No description provided for @dialogDeleteKeyBtn.
  ///
  /// In ru, this message translates to:
  /// **'Удалить ключ'**
  String get dialogDeleteKeyBtn;

  /// No description provided for @dialogClearAllTitle.
  ///
  /// In ru, this message translates to:
  /// **'Очистить все локальные данные?'**
  String get dialogClearAllTitle;

  /// No description provided for @dialogClearAllMsg.
  ///
  /// In ru, this message translates to:
  /// **'Все сохранённые хосты, SSH-ключи, туннели и настройки будут безвозвратно удалены.'**
  String get dialogClearAllMsg;

  /// No description provided for @dialogClearAllBtn.
  ///
  /// In ru, this message translates to:
  /// **'Стереть всё'**
  String get dialogClearAllBtn;

  /// No description provided for @snackbarDataCleared.
  ///
  /// In ru, this message translates to:
  /// **'Все локальные данные успешно стёрты'**
  String get snackbarDataCleared;

  /// No description provided for @tunnelsHeaderTitle.
  ///
  /// In ru, this message translates to:
  /// **'SSH-туннели'**
  String get tunnelsHeaderTitle;

  /// No description provided for @tunnelsHeaderSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Безопасный проброс портов (Port Forwarding) на базы данных и локальные сервисы.'**
  String get tunnelsHeaderSubtitle;

  /// No description provided for @tunnelsBtnNew.
  ///
  /// In ru, this message translates to:
  /// **'Новый туннель'**
  String get tunnelsBtnNew;

  /// No description provided for @tunnelsEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Нет активных SSH-туннелей'**
  String get tunnelsEmptyTitle;

  /// No description provided for @tunnelsEmptySubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Создайте безопасный проброс портов для баз данных или веб-сервисов.'**
  String get tunnelsEmptySubtitle;

  /// No description provided for @tunnelRunning.
  ///
  /// In ru, this message translates to:
  /// **'Запущен'**
  String get tunnelRunning;

  /// No description provided for @tunnelStopped.
  ///
  /// In ru, this message translates to:
  /// **'Остановлен'**
  String get tunnelStopped;

  /// No description provided for @tunnelBtnStart.
  ///
  /// In ru, this message translates to:
  /// **'Запустить'**
  String get tunnelBtnStart;

  /// No description provided for @tunnelBtnStop.
  ///
  /// In ru, this message translates to:
  /// **'Остановить'**
  String get tunnelBtnStop;

  /// No description provided for @keysHeaderTitle.
  ///
  /// In ru, this message translates to:
  /// **'SSH-ключи'**
  String get keysHeaderTitle;

  /// No description provided for @keysHeaderSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Локальное защищённое хранилище приватных ключей для беспарольного доступа.'**
  String get keysHeaderSubtitle;

  /// No description provided for @keysBtnCreate.
  ///
  /// In ru, this message translates to:
  /// **'Создать ключ'**
  String get keysBtnCreate;

  /// No description provided for @keysEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Нет сохранённых SSH-ключей'**
  String get keysEmptyTitle;

  /// No description provided for @keysEmptySubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Создайте или импортируйте ключ для входа на серверы без пароля.'**
  String get keysEmptySubtitle;

  /// No description provided for @storageColName.
  ///
  /// In ru, this message translates to:
  /// **'ИМЯ'**
  String get storageColName;

  /// No description provided for @storageColSize.
  ///
  /// In ru, this message translates to:
  /// **'РАЗМЕР'**
  String get storageColSize;

  /// No description provided for @storageColModified.
  ///
  /// In ru, this message translates to:
  /// **'ИЗМЕНЁН'**
  String get storageColModified;

  /// No description provided for @storageEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Каталог пуст'**
  String get storageEmpty;

  /// No description provided for @storageRetry.
  ///
  /// In ru, this message translates to:
  /// **'Повторить подключение'**
  String get storageRetry;

  /// No description provided for @storageSecurityNote.
  ///
  /// In ru, this message translates to:
  /// **'SFTP over SSH — сквозное шифрование. Файлы передаются напрямую без сторонних серверов.'**
  String get storageSecurityNote;

  /// No description provided for @panelBtnOpen.
  ///
  /// In ru, this message translates to:
  /// **'Открыть панель'**
  String get panelBtnOpen;

  /// No description provided for @panelBtnConfigure.
  ///
  /// In ru, this message translates to:
  /// **'Настроить панель'**
  String get panelBtnConfigure;

  /// No description provided for @panelTunnelActive.
  ///
  /// In ru, this message translates to:
  /// **'активен'**
  String get panelTunnelActive;

  /// No description provided for @panelBtnCopyLogin.
  ///
  /// In ru, this message translates to:
  /// **'Копировать логин'**
  String get panelBtnCopyLogin;

  /// No description provided for @panelBtnCopyPassword.
  ///
  /// In ru, this message translates to:
  /// **'Копировать пароль'**
  String get panelBtnCopyPassword;

  /// No description provided for @panelBtnOpenBrowser.
  ///
  /// In ru, this message translates to:
  /// **'В браузере'**
  String get panelBtnOpenBrowser;

  /// No description provided for @panelBtnRefresh.
  ///
  /// In ru, this message translates to:
  /// **'Обновить'**
  String get panelBtnRefresh;

  /// No description provided for @panelBtnClose.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть панель'**
  String get panelBtnClose;

  /// No description provided for @panelDeleteSettings.
  ///
  /// In ru, this message translates to:
  /// **'Удалить настройки'**
  String get panelDeleteSettings;

  /// No description provided for @panelNotConnectedTitle.
  ///
  /// In ru, this message translates to:
  /// **'Для этого сервера панель не подключена'**
  String get panelNotConnectedTitle;

  /// No description provided for @panelNotConnectedSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Автоматически найдите панель aaPanel на сервере или укажите параметры вручную'**
  String get panelNotConnectedSubtitle;

  /// No description provided for @panelBtnAutoSearch.
  ///
  /// In ru, this message translates to:
  /// **'Найти автоматически'**
  String get panelBtnAutoSearch;

  /// No description provided for @panelBtnAddManual.
  ///
  /// In ru, this message translates to:
  /// **'Добавить вручную'**
  String get panelBtnAddManual;

  /// No description provided for @panelConfigTitle.
  ///
  /// In ru, this message translates to:
  /// **'Настройка aaPanel'**
  String get panelConfigTitle;

  /// No description provided for @panelProtocol.
  ///
  /// In ru, this message translates to:
  /// **'Протокол'**
  String get panelProtocol;

  /// No description provided for @panelPort.
  ///
  /// In ru, this message translates to:
  /// **'Порт панели'**
  String get panelPort;

  /// No description provided for @panelEntryPath.
  ///
  /// In ru, this message translates to:
  /// **'Секретный путь входа (entryPath)'**
  String get panelEntryPath;

  /// No description provided for @panelUsername.
  ///
  /// In ru, this message translates to:
  /// **'Логин панели'**
  String get panelUsername;

  /// No description provided for @panelPassword.
  ///
  /// In ru, this message translates to:
  /// **'Пароль панели'**
  String get panelPassword;

  /// No description provided for @panelBtnSaveAndOpen.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить и открыть'**
  String get panelBtnSaveAndOpen;

  /// No description provided for @panelSwitchToHttps.
  ///
  /// In ru, this message translates to:
  /// **'Переключить на HTTPS'**
  String get panelSwitchToHttps;

  /// No description provided for @panelSwitchToHttp.
  ///
  /// In ru, this message translates to:
  /// **'Переключить на HTTP'**
  String get panelSwitchToHttp;

  /// No description provided for @sessionConnecting.
  ///
  /// In ru, this message translates to:
  /// **'Подключение...'**
  String get sessionConnecting;

  /// No description provided for @sessionDisconnect.
  ///
  /// In ru, this message translates to:
  /// **'Отключить'**
  String get sessionDisconnect;

  /// No description provided for @sessionReconnect.
  ///
  /// In ru, this message translates to:
  /// **'Переподключить'**
  String get sessionReconnect;

  /// No description provided for @quickConnectPlaceholder.
  ///
  /// In ru, this message translates to:
  /// **'user@host:port или имя сервера...'**
  String get quickConnectPlaceholder;

  /// No description provided for @quickConnectNoMatches.
  ///
  /// In ru, this message translates to:
  /// **'Нет совпадений. Введите user@host для подключения.'**
  String get quickConnectNoMatches;

  /// No description provided for @quickConnectNewConnection.
  ///
  /// In ru, this message translates to:
  /// **'новое подключение'**
  String get quickConnectNewConnection;

  /// No description provided for @quickConnectHintSelect.
  ///
  /// In ru, this message translates to:
  /// **'↑↓ Выбрать'**
  String get quickConnectHintSelect;

  /// No description provided for @quickConnectHintConnect.
  ///
  /// In ru, this message translates to:
  /// **'Enter Подключиться'**
  String get quickConnectHintConnect;

  /// No description provided for @quickConnectHintComplete.
  ///
  /// In ru, this message translates to:
  /// **'Tab Подставить'**
  String get quickConnectHintComplete;

  /// No description provided for @quickConnectHintClose.
  ///
  /// In ru, this message translates to:
  /// **'Esc Закрыть'**
  String get quickConnectHintClose;

  /// No description provided for @addHostTitleNew.
  ///
  /// In ru, this message translates to:
  /// **'Новый SSH-сервер'**
  String get addHostTitleNew;

  /// No description provided for @addHostTitleEdit.
  ///
  /// In ru, this message translates to:
  /// **'Редактировать сервер'**
  String get addHostTitleEdit;

  /// No description provided for @addHostLabelName.
  ///
  /// In ru, this message translates to:
  /// **'Название подключения'**
  String get addHostLabelName;

  /// No description provided for @addHostLabelHost.
  ///
  /// In ru, this message translates to:
  /// **'Адрес сервера (IP или домен)'**
  String get addHostLabelHost;

  /// No description provided for @addHostLabelPort.
  ///
  /// In ru, this message translates to:
  /// **'Порт'**
  String get addHostLabelPort;

  /// No description provided for @addHostLabelUser.
  ///
  /// In ru, this message translates to:
  /// **'Пользователь'**
  String get addHostLabelUser;

  /// No description provided for @addHostLabelAuth.
  ///
  /// In ru, this message translates to:
  /// **'Авторизация'**
  String get addHostLabelAuth;

  /// No description provided for @addHostAuthPassword.
  ///
  /// In ru, this message translates to:
  /// **'Пароль'**
  String get addHostAuthPassword;

  /// No description provided for @addHostAuthKey.
  ///
  /// In ru, this message translates to:
  /// **'SSH-ключ'**
  String get addHostAuthKey;

  /// No description provided for @addHostLabelUserPassword.
  ///
  /// In ru, this message translates to:
  /// **'Пароль пользователя'**
  String get addHostLabelUserPassword;

  /// No description provided for @addHostLabelSavedKey.
  ///
  /// In ru, this message translates to:
  /// **'Сохранённый SSH-ключ'**
  String get addHostLabelSavedKey;

  /// No description provided for @addHostCustomKey.
  ///
  /// In ru, this message translates to:
  /// **'Вставить ключ вручную...'**
  String get addHostCustomKey;

  /// No description provided for @addHostLabelPrivateKey.
  ///
  /// In ru, this message translates to:
  /// **'Приватный ключ (OpenSSH / PEM)'**
  String get addHostLabelPrivateKey;

  /// No description provided for @addHostLabelPassphrase.
  ///
  /// In ru, this message translates to:
  /// **'Парольная фраза ключа (необязательно)'**
  String get addHostLabelPassphrase;

  /// No description provided for @addHostDupExact.
  ///
  /// In ru, this message translates to:
  /// **'Такой хост уже есть: {name}'**
  String addHostDupExact(String name);

  /// No description provided for @addHostDupOpenExisting.
  ///
  /// In ru, this message translates to:
  /// **'Открыть его'**
  String get addHostDupOpenExisting;

  /// No description provided for @addHostDupSameAddress.
  ///
  /// In ru, this message translates to:
  /// **'На этом сервере уже есть пользователь {user}. Добавить ещё одного?'**
  String addHostDupSameAddress(String user);

  /// No description provided for @windowBtnMinimize.
  ///
  /// In ru, this message translates to:
  /// **'Свернуть'**
  String get windowBtnMinimize;

  /// No description provided for @windowBtnMaximize.
  ///
  /// In ru, this message translates to:
  /// **'Развернуть'**
  String get windowBtnMaximize;

  /// No description provided for @windowBtnRestore.
  ///
  /// In ru, this message translates to:
  /// **'Восстановить'**
  String get windowBtnRestore;

  /// No description provided for @windowBtnClose.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть'**
  String get windowBtnClose;

  /// No description provided for @lockPromptNoPasswordTitle.
  ///
  /// In ru, this message translates to:
  /// **'Мастер-пароль не установлен'**
  String get lockPromptNoPasswordTitle;

  /// No description provided for @lockPromptNoPasswordMsg.
  ///
  /// In ru, this message translates to:
  /// **'Вы используете режим без пароля. Чтобы заблокировать приложение и защитить данные серверов от посторонних, сначала установите мастер-пароль.'**
  String get lockPromptNoPasswordMsg;

  /// No description provided for @lockPromptSetPasswordBtn.
  ///
  /// In ru, this message translates to:
  /// **'Установить пароль'**
  String get lockPromptSetPasswordBtn;

  /// No description provided for @lockTooltipWithPassword.
  ///
  /// In ru, this message translates to:
  /// **'Заблокировать (Ctrl+L)'**
  String get lockTooltipWithPassword;

  /// No description provided for @lockTooltipNoPassword.
  ///
  /// In ru, this message translates to:
  /// **'Установить пароль и заблокировать (Ctrl+L)'**
  String get lockTooltipNoPassword;

  /// No description provided for @panelConfiguredTitle.
  ///
  /// In ru, this message translates to:
  /// **'aaPanel настроена'**
  String get panelConfiguredTitle;

  /// No description provided for @panelRemoteAddress.
  ///
  /// In ru, this message translates to:
  /// **'Удалённый адрес'**
  String get panelRemoteAddress;

  /// No description provided for @panelLogin.
  ///
  /// In ru, this message translates to:
  /// **'Логин'**
  String get panelLogin;

  /// No description provided for @panelPasswordLabel.
  ///
  /// In ru, this message translates to:
  /// **'Пароль'**
  String get panelPasswordLabel;

  /// No description provided for @panelBtnEdit.
  ///
  /// In ru, this message translates to:
  /// **'Изменить'**
  String get panelBtnEdit;

  /// No description provided for @panelLoginCopied.
  ///
  /// In ru, this message translates to:
  /// **'Логин скопирован'**
  String get panelLoginCopied;

  /// No description provided for @panelPasswordCopied.
  ///
  /// In ru, this message translates to:
  /// **'Пароль скопирован (очистится через 30 сек)'**
  String get panelPasswordCopied;

  /// No description provided for @panelSelectHost.
  ///
  /// In ru, this message translates to:
  /// **'Выберите сервер'**
  String get panelSelectHost;

  /// No description provided for @panelActiveWithPort.
  ///
  /// In ru, this message translates to:
  /// **'активен :{port}'**
  String panelActiveWithPort(int port);

  /// No description provided for @panelErrorResetHint.
  ///
  /// In ru, this message translates to:
  /// **'Соединение с портом {port} на сервере отклонено или сброшено. Возможно, aaPanel настроена на другом порту или требует {scheme}.'**
  String panelErrorResetHint(int port, String scheme);

  /// No description provided for @keyModalNewTitle.
  ///
  /// In ru, this message translates to:
  /// **'Новый SSH-ключ'**
  String get keyModalNewTitle;

  /// No description provided for @keyTabGenerate.
  ///
  /// In ru, this message translates to:
  /// **'Сгенерировать'**
  String get keyTabGenerate;

  /// No description provided for @keyTabImport.
  ///
  /// In ru, this message translates to:
  /// **'Импортировать'**
  String get keyTabImport;

  /// No description provided for @keyLabelName.
  ///
  /// In ru, this message translates to:
  /// **'Имя ключа'**
  String get keyLabelName;

  /// No description provided for @keyLabelAlgorithm.
  ///
  /// In ru, this message translates to:
  /// **'Алгоритм шифрования'**
  String get keyLabelAlgorithm;

  /// No description provided for @keyAlgorithmEd25519.
  ///
  /// In ru, this message translates to:
  /// **'ED25519 (Рекомендуется, надёжный)'**
  String get keyAlgorithmEd25519;

  /// No description provided for @keyAlgorithmRsa.
  ///
  /// In ru, this message translates to:
  /// **'RSA 4096 (Совместимость)'**
  String get keyAlgorithmRsa;

  /// No description provided for @keyLabelPassphrase.
  ///
  /// In ru, this message translates to:
  /// **'Парольная фраза (необязательно)'**
  String get keyLabelPassphrase;

  /// No description provided for @keyHintPassphrase.
  ///
  /// In ru, this message translates to:
  /// **'Оставьте пустым для входа без пароля'**
  String get keyHintPassphrase;

  /// No description provided for @keyBtnGenerating.
  ///
  /// In ru, this message translates to:
  /// **'Создание...'**
  String get keyBtnGenerating;

  /// No description provided for @keyBtnSave.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить'**
  String get keyBtnSave;

  /// No description provided for @keyBtnGenerate.
  ///
  /// In ru, this message translates to:
  /// **'Сгенерировать'**
  String get keyBtnGenerate;

  /// No description provided for @keyErrorNameRequired.
  ///
  /// In ru, this message translates to:
  /// **'Укажите имя ключа'**
  String get keyErrorNameRequired;

  /// No description provided for @keyErrorPasteRequired.
  ///
  /// In ru, this message translates to:
  /// **'Вставьте закрытый ключ или выберите файл'**
  String get keyErrorPasteRequired;

  /// No description provided for @keyBtnCopyPublic.
  ///
  /// In ru, this message translates to:
  /// **'Копировать открытый ключ'**
  String get keyBtnCopyPublic;

  /// No description provided for @keyPublicCopied.
  ///
  /// In ru, this message translates to:
  /// **'Открытый ключ скопирован'**
  String get keyPublicCopied;

  /// No description provided for @keySearchPlaceholder.
  ///
  /// In ru, this message translates to:
  /// **'Поиск ключей...'**
  String get keySearchPlaceholder;

  /// No description provided for @keyImportFromFile.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать файл ключа...'**
  String get keyImportFromFile;

  /// No description provided for @keyPrivatePasteLabel.
  ///
  /// In ru, this message translates to:
  /// **'Приватный ключ (OpenSSH / PEM)'**
  String get keyPrivatePasteLabel;

  /// No description provided for @tunnelModalNewTitle.
  ///
  /// In ru, this message translates to:
  /// **'Новый SSH-туннель'**
  String get tunnelModalNewTitle;

  /// No description provided for @tunnelLabelName.
  ///
  /// In ru, this message translates to:
  /// **'Название туннеля'**
  String get tunnelLabelName;

  /// No description provided for @tunnelLabelTargetServer.
  ///
  /// In ru, this message translates to:
  /// **'Целевой сервер'**
  String get tunnelLabelTargetServer;

  /// No description provided for @tunnelLabelLocalPort.
  ///
  /// In ru, this message translates to:
  /// **'Локальный порт'**
  String get tunnelLabelLocalPort;

  /// No description provided for @tunnelLabelRemotePort.
  ///
  /// In ru, this message translates to:
  /// **'Порт на сервере'**
  String get tunnelLabelRemotePort;

  /// No description provided for @tunnelLabelRemoteHost.
  ///
  /// In ru, this message translates to:
  /// **'Удалённый адрес назначения'**
  String get tunnelLabelRemoteHost;

  /// No description provided for @tunnelHintRemoteHost.
  ///
  /// In ru, this message translates to:
  /// **'127.0.0.1 (локальный сервис)'**
  String get tunnelHintRemoteHost;

  /// No description provided for @tunnelBtnCreate.
  ///
  /// In ru, this message translates to:
  /// **'Создать туннель'**
  String get tunnelBtnCreate;

  /// No description provided for @tunnelErrorNoServer.
  ///
  /// In ru, this message translates to:
  /// **'Сначала добавьте хотя бы один сервер в Clavis'**
  String get tunnelErrorNoServer;

  /// No description provided for @tunnelErrorName.
  ///
  /// In ru, this message translates to:
  /// **'Укажите название туннеля'**
  String get tunnelErrorName;

  /// No description provided for @tunnelErrorLocalPort.
  ///
  /// In ru, this message translates to:
  /// **'Локальный порт должен быть от 1 до 65535'**
  String get tunnelErrorLocalPort;

  /// No description provided for @tunnelErrorRemotePort.
  ///
  /// In ru, this message translates to:
  /// **'Удалённый порт должен быть от 1 до 65535'**
  String get tunnelErrorRemotePort;

  /// No description provided for @tunnelErrorLocalPortInUse.
  ///
  /// In ru, this message translates to:
  /// **'Локальный порт {port} уже используется другим туннелем'**
  String tunnelErrorLocalPortInUse(int port);

  /// No description provided for @tunnelCopied.
  ///
  /// In ru, this message translates to:
  /// **'Скопировано'**
  String get tunnelCopied;

  /// No description provided for @tunnelServerDeleted.
  ///
  /// In ru, this message translates to:
  /// **'Сервер удалён'**
  String get tunnelServerDeleted;

  /// No description provided for @tunnelServerUnavailable.
  ///
  /// In ru, this message translates to:
  /// **'недоступен'**
  String get tunnelServerUnavailable;

  /// No description provided for @storageBusy.
  ///
  /// In ru, this message translates to:
  /// **'Дождитесь завершения передачи файлов'**
  String get storageBusy;

  /// No description provided for @storageUp.
  ///
  /// In ru, this message translates to:
  /// **'На уровень выше'**
  String get storageUp;

  /// No description provided for @storageUploadFiles.
  ///
  /// In ru, this message translates to:
  /// **'Загрузить файлы'**
  String get storageUploadFiles;

  /// No description provided for @storageUploadFolder.
  ///
  /// In ru, this message translates to:
  /// **'Загрузить папку'**
  String get storageUploadFolder;

  /// No description provided for @storageBtnUpload.
  ///
  /// In ru, this message translates to:
  /// **'Загрузить'**
  String get storageBtnUpload;

  /// No description provided for @storageBtnNewFolder.
  ///
  /// In ru, this message translates to:
  /// **'Папка'**
  String get storageBtnNewFolder;

  /// No description provided for @storageBtnSelect.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать'**
  String get storageBtnSelect;

  /// No description provided for @storageBtnCancelSelect.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get storageBtnCancelSelect;

  /// No description provided for @storageSelectedCount.
  ///
  /// In ru, this message translates to:
  /// **'Выбрано: {count}'**
  String storageSelectedCount(int count);

  /// No description provided for @storageBtnDownloadSelected.
  ///
  /// In ru, this message translates to:
  /// **'Скачать ({count})'**
  String storageBtnDownloadSelected(int count);

  /// No description provided for @storageBtnDeleteSelected.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get storageBtnDeleteSelected;

  /// No description provided for @storageBtnSelectAll.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать все ({count})'**
  String storageBtnSelectAll(int count);

  /// No description provided for @storageBtnDeselectAll.
  ///
  /// In ru, this message translates to:
  /// **'Снять выбор'**
  String get storageBtnDeselectAll;

  /// No description provided for @storagePathPlaceholder.
  ///
  /// In ru, this message translates to:
  /// **'Введите путь (Enter)...'**
  String get storagePathPlaceholder;

  /// No description provided for @storageNoHostsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Нет подключённых хостов'**
  String get storageNoHostsTitle;

  /// No description provided for @storageNoHostsSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Добавьте сервер, чтобы работать с файлами по SFTP.'**
  String get storageNoHostsSubtitle;

  /// No description provided for @storageContextDownload.
  ///
  /// In ru, this message translates to:
  /// **'Скачать на компьютер'**
  String get storageContextDownload;

  /// No description provided for @storageContextEdit.
  ///
  /// In ru, this message translates to:
  /// **'Просмотр / Редактировать'**
  String get storageContextEdit;

  /// No description provided for @storageContextCopyPath.
  ///
  /// In ru, this message translates to:
  /// **'Копировать путь'**
  String get storageContextCopyPath;

  /// No description provided for @storageContextRename.
  ///
  /// In ru, this message translates to:
  /// **'Переименовать'**
  String get storageContextRename;

  /// No description provided for @storageContextMove.
  ///
  /// In ru, this message translates to:
  /// **'Переместить'**
  String get storageContextMove;

  /// No description provided for @storageContextProperties.
  ///
  /// In ru, this message translates to:
  /// **'Свойства'**
  String get storageContextProperties;

  /// No description provided for @storageContextDelete.
  ///
  /// In ru, this message translates to:
  /// **'Удалить'**
  String get storageContextDelete;

  /// No description provided for @storagePathCopied.
  ///
  /// In ru, this message translates to:
  /// **'Путь скопирован: {path}'**
  String storagePathCopied(String path);

  /// No description provided for @storageModalNewFolderTitle.
  ///
  /// In ru, this message translates to:
  /// **'Новая папка'**
  String get storageModalNewFolderTitle;

  /// No description provided for @storageModalNewFolderHint.
  ///
  /// In ru, this message translates to:
  /// **'Имя папки'**
  String get storageModalNewFolderHint;

  /// No description provided for @storageModalPropertiesTitle.
  ///
  /// In ru, this message translates to:
  /// **'Свойства: {name}'**
  String storageModalPropertiesTitle(String name);

  /// No description provided for @storagePropName.
  ///
  /// In ru, this message translates to:
  /// **'Имя:'**
  String get storagePropName;

  /// No description provided for @storagePropType.
  ///
  /// In ru, this message translates to:
  /// **'Тип:'**
  String get storagePropType;

  /// No description provided for @storagePropFolder.
  ///
  /// In ru, this message translates to:
  /// **'Каталог (Папка)'**
  String get storagePropFolder;

  /// No description provided for @storagePropFile.
  ///
  /// In ru, this message translates to:
  /// **'Файл'**
  String get storagePropFile;

  /// No description provided for @storagePropSize.
  ///
  /// In ru, this message translates to:
  /// **'Размер:'**
  String get storagePropSize;

  /// No description provided for @storagePropFullPath.
  ///
  /// In ru, this message translates to:
  /// **'Полный путь:'**
  String get storagePropFullPath;

  /// No description provided for @storagePropModified.
  ///
  /// In ru, this message translates to:
  /// **'Изменён:'**
  String get storagePropModified;

  /// No description provided for @storageBtnClose.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть'**
  String get storageBtnClose;

  /// No description provided for @storageByteUnitB.
  ///
  /// In ru, this message translates to:
  /// **'Б'**
  String get storageByteUnitB;

  /// No description provided for @storageByteUnitKB.
  ///
  /// In ru, this message translates to:
  /// **'КБ'**
  String get storageByteUnitKB;

  /// No description provided for @storageByteUnitMB.
  ///
  /// In ru, this message translates to:
  /// **'МБ'**
  String get storageByteUnitMB;

  /// No description provided for @storageByteUnitGB.
  ///
  /// In ru, this message translates to:
  /// **'ГБ'**
  String get storageByteUnitGB;

  /// No description provided for @storageFileSaved.
  ///
  /// In ru, this message translates to:
  /// **'Файл успешно сохранён: {path}'**
  String storageFileSaved(String path);

  /// No description provided for @storageUploadStatus.
  ///
  /// In ru, this message translates to:
  /// **'Загрузка «{name}» на сервер...'**
  String storageUploadStatus(String name);

  /// No description provided for @storageDownloadStatus.
  ///
  /// In ru, this message translates to:
  /// **'Скачивание «{name}»...'**
  String storageDownloadStatus(String name);

  /// No description provided for @terminalSniffUpdateTitle.
  ///
  /// In ru, this message translates to:
  /// **'Обновить данные панели?'**
  String get terminalSniffUpdateTitle;

  /// No description provided for @terminalSniffUpdateMsg.
  ///
  /// In ru, this message translates to:
  /// **'Для сервера «{name}» уже настроена aaPanel ({scheme}://:{port}). Обновить параметры на найденные?'**
  String terminalSniffUpdateMsg(String name, String scheme, int port);

  /// No description provided for @terminalSniffFoundTitle.
  ///
  /// In ru, this message translates to:
  /// **'Найдена aaPanel. Добавить во вкладку Панель?'**
  String get terminalSniffFoundTitle;

  /// No description provided for @terminalSniffSavedTitle.
  ///
  /// In ru, this message translates to:
  /// **'Готово. Данные aaPanel сохранены.'**
  String get terminalSniffSavedTitle;

  /// No description provided for @terminalSniffBtnOpenPanel.
  ///
  /// In ru, this message translates to:
  /// **'Открыть панель'**
  String get terminalSniffBtnOpenPanel;

  /// No description provided for @terminalSniffBtnAdd.
  ///
  /// In ru, this message translates to:
  /// **'Добавить'**
  String get terminalSniffBtnAdd;

  /// No description provided for @terminalSniffBtnNo.
  ///
  /// In ru, this message translates to:
  /// **'Нет'**
  String get terminalSniffBtnNo;

  /// No description provided for @panelNoHosts.
  ///
  /// In ru, this message translates to:
  /// **'Нет подключённых серверов'**
  String get panelNoHosts;

  /// No description provided for @panelNoHostsSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Добавьте SSH-сервер, чтобы открыть его панель управления.'**
  String get panelNoHostsSubtitle;

  /// No description provided for @panelSearching.
  ///
  /// In ru, this message translates to:
  /// **'Поиск параметров aaPanel...'**
  String get panelSearching;

  /// No description provided for @panelSearchingDetail.
  ///
  /// In ru, this message translates to:
  /// **'Выполняем команду bt default через отдельный SSH-канал…'**
  String get panelSearchingDetail;

  /// No description provided for @panelNotFound.
  ///
  /// In ru, this message translates to:
  /// **'aaPanel не найдена на этом сервере'**
  String get panelNotFound;

  /// No description provided for @panelNotFoundHint.
  ///
  /// In ru, this message translates to:
  /// **'Убедитесь, что aaPanel установлена на сервере, или задайте порт и путь вручную.'**
  String get panelNotFoundHint;

  /// No description provided for @panelBack.
  ///
  /// In ru, this message translates to:
  /// **'Назад'**
  String get panelBack;

  /// No description provided for @panelTunnelRunning.
  ///
  /// In ru, this message translates to:
  /// **'Туннель запущен'**
  String get panelTunnelRunning;

  /// No description provided for @panelTunnelRunningDesc.
  ///
  /// In ru, this message translates to:
  /// **'Панель доступна по адресу 127.0.0.1:{port}. Встроенный просмотрщик WebView2 недоступен. Откройте панель в системном браузере.'**
  String panelTunnelRunningDesc(int port);

  /// No description provided for @keyLabelPublicKey.
  ///
  /// In ru, this message translates to:
  /// **'Публичный ключ (.pub)'**
  String get keyLabelPublicKey;

  /// No description provided for @keyLabelPassphrasePrompt.
  ///
  /// In ru, this message translates to:
  /// **'Парольная фраза ключа (если он зашифрован)'**
  String get keyLabelPassphrasePrompt;

  /// No description provided for @keyHintPassphraseOptional.
  ///
  /// In ru, this message translates to:
  /// **'Оставьте пустым, если ключ без пароля'**
  String get keyHintPassphraseOptional;

  /// No description provided for @keyPrivateSaved.
  ///
  /// In ru, this message translates to:
  /// **'Приватный ключ сохранён'**
  String get keyPrivateSaved;

  /// No description provided for @storageModalDeleteItemsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удалить {count} элементов?'**
  String storageModalDeleteItemsTitle(int count);

  /// No description provided for @storageModalDeleteItemsMsg.
  ///
  /// In ru, this message translates to:
  /// **'Вы уверены, что хотите безвозвратно удалить выбранные элементы ({count} шт.) с сервера? Это действие нельзя отменить.'**
  String storageModalDeleteItemsMsg(int count);

  /// No description provided for @storageModalDeleteItemTitle.
  ///
  /// In ru, this message translates to:
  /// **'Удалить {type}?'**
  String storageModalDeleteItemTitle(String type);

  /// No description provided for @storageModalDeleteItemMsg.
  ///
  /// In ru, this message translates to:
  /// **'Вы уверены, что хотите удалить «{name}» с сервера? Это действие нельзя отменить.'**
  String storageModalDeleteItemMsg(String name);

  /// No description provided for @storageDeleteFolder.
  ///
  /// In ru, this message translates to:
  /// **'папку'**
  String get storageDeleteFolder;

  /// No description provided for @storageDeleteFile.
  ///
  /// In ru, this message translates to:
  /// **'файл'**
  String get storageDeleteFile;

  /// No description provided for @storageConfirmPrompt.
  ///
  /// In ru, this message translates to:
  /// **'Для подтверждения введите слово «{word}»:'**
  String storageConfirmPrompt(String word);

  /// No description provided for @storageBtnDeleteCount.
  ///
  /// In ru, this message translates to:
  /// **'Удалить ({count})'**
  String storageBtnDeleteCount(int count);

  /// No description provided for @storageModalRenameTitle.
  ///
  /// In ru, this message translates to:
  /// **'Переименовать'**
  String get storageModalRenameTitle;

  /// No description provided for @storageModalMoveTitle.
  ///
  /// In ru, this message translates to:
  /// **'Переместить «{name}»'**
  String storageModalMoveTitle(String name);

  /// No description provided for @storageModalMoveHint.
  ///
  /// In ru, this message translates to:
  /// **'Укажите целевую папку на сервере:'**
  String get storageModalMoveHint;

  /// No description provided for @storageBtnMove.
  ///
  /// In ru, this message translates to:
  /// **'Переместить'**
  String get storageBtnMove;

  /// No description provided for @storageRenameNoSlashes.
  ///
  /// In ru, this message translates to:
  /// **'Имя не должно содержать слэшей и относительных путей.'**
  String get storageRenameNoSlashes;

  /// No description provided for @storageRenameAlreadyExists.
  ///
  /// In ru, this message translates to:
  /// **'Элемент «{name}» уже существует на сервере в этой папке.'**
  String storageRenameAlreadyExists(String name);

  /// No description provided for @storageModalBinaryTitle.
  ///
  /// In ru, this message translates to:
  /// **'Бинарный файл'**
  String get storageModalBinaryTitle;

  /// No description provided for @storageModalBinaryMsg1.
  ///
  /// In ru, this message translates to:
  /// **'Файл «{name}» ({size}) является сжатым бинарным файлом или системным образом (не текстовый документ).'**
  String storageModalBinaryMsg1(String name, String size);

  /// No description provided for @storageModalBinaryMsg2.
  ///
  /// In ru, this message translates to:
  /// **'Попытка открыть его во встроенном редакторе вызовет ошибку декодирования. Рекомендуется скачать файл на компьютер.'**
  String get storageModalBinaryMsg2;

  /// No description provided for @storageBtnDownloadToPc.
  ///
  /// In ru, this message translates to:
  /// **'Скачать на компьютер'**
  String get storageBtnDownloadToPc;

  /// No description provided for @storageBtnSaveToServer.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить на сервер'**
  String get storageBtnSaveToServer;

  /// No description provided for @storageBtnSaving.
  ///
  /// In ru, this message translates to:
  /// **'Сохранение...'**
  String get storageBtnSaving;

  /// No description provided for @storageEditorSaved.
  ///
  /// In ru, this message translates to:
  /// **'Файл сохранён на сервере'**
  String get storageEditorSaved;

  /// No description provided for @storageEditorError.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка сохранения: {error}'**
  String storageEditorError(String error);

  /// No description provided for @storageErrNoServers.
  ///
  /// In ru, this message translates to:
  /// **'Нет доступных серверов'**
  String get storageErrNoServers;

  /// No description provided for @storageErrDirsNotSupported.
  ///
  /// In ru, this message translates to:
  /// **'Выбраны только папки. Скачивание каталогов целиком не поддерживается.'**
  String get storageErrDirsNotSupported;

  /// No description provided for @storageBatchPreparing.
  ///
  /// In ru, this message translates to:
  /// **'Подготовка к скачиванию {count} файлов...'**
  String storageBatchPreparing(int count);

  /// No description provided for @storageBatchDownloading.
  ///
  /// In ru, this message translates to:
  /// **'Скачивание [{current}/{total}]: «{name}»'**
  String storageBatchDownloading(int current, int total, String name);

  /// No description provided for @storageBatchDone.
  ///
  /// In ru, this message translates to:
  /// **'Скачивание завершено: сохранено {saved}, с ошибкой: {failed}'**
  String storageBatchDone(int saved, int failed);

  /// No description provided for @storageBatchSuccess.
  ///
  /// In ru, this message translates to:
  /// **'Успешно скачано файлов: {count} в {folder}'**
  String storageBatchSuccess(int count, String folder);

  /// No description provided for @panelFoundTitle.
  ///
  /// In ru, this message translates to:
  /// **'Найдена aaPanel'**
  String get panelFoundTitle;

  /// No description provided for @panelFoundSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Найдены параметры подключения к панели на сервере:'**
  String get panelFoundSubtitle;

  /// No description provided for @panelTunnelBroken.
  ///
  /// In ru, this message translates to:
  /// **'Соединение с туннелем разорвано'**
  String get panelTunnelBroken;

  /// No description provided for @panelWebviewUnavailableDesc.
  ///
  /// In ru, this message translates to:
  /// **'Панель доступна по адресу 127.0.0.1:{port}. Встроенный просмотрщик WebView2 недоступен. Откройте панель в системном браузере.'**
  String panelWebviewUnavailableDesc(int port);

  /// No description provided for @panelErrorForward.
  ///
  /// In ru, this message translates to:
  /// **'Соединение с портом {port} на сервере отклонено или сброшено. Возможно, aaPanel настроена на другом порту или требует {scheme}.'**
  String panelErrorForward(int port, String scheme);

  /// No description provided for @panelErrorLoad.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось открыть страницу aaPanel ({error}). Возможно, сервер работает через {scheme} или указан неверный порт ({port}).'**
  String panelErrorLoad(String error, String scheme, int port);

  /// No description provided for @panelErrorStart.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка запуска туннеля aaPanel: {error}'**
  String panelErrorStart(String error);

  /// No description provided for @panelErrorSearch.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось подключиться к серверу для поиска aaPanel'**
  String get panelErrorSearch;

  /// No description provided for @hostKeyNewDesc.
  ///
  /// In ru, this message translates to:
  /// **'Вы подключаетесь к этому серверу впервые. Проверьте отпечаток ключа перед продолжением:'**
  String get hostKeyNewDesc;

  /// No description provided for @hostKeyMismatchDesc.
  ///
  /// In ru, this message translates to:
  /// **'Возможна подмена сервера (Man-in-the-Middle атака). Если вы не переустанавливали сервер и не меняли ключи сами, не продолжайте.'**
  String get hostKeyMismatchDesc;

  /// No description provided for @vaultCorruptedTitle.
  ///
  /// In ru, this message translates to:
  /// **'Данные повреждены'**
  String get vaultCorruptedTitle;

  /// No description provided for @vaultCorruptedDesc.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось проверить подлинность зашифрованных данных (ошибка MAC). Данные могли быть повреждены или изменены посторонней программой.'**
  String get vaultCorruptedDesc;

  /// No description provided for @vaultCorruptedPrompt.
  ///
  /// In ru, this message translates to:
  /// **'Чтобы продолжить работу, необходимо сбросить хранилище. Для подтверждения сброса введите слово «{word}»:'**
  String vaultCorruptedPrompt(String word);

  /// No description provided for @vaultCorruptedBtn.
  ///
  /// In ru, this message translates to:
  /// **'Сбросить хранилище'**
  String get vaultCorruptedBtn;

  /// No description provided for @wordReset.
  ///
  /// In ru, this message translates to:
  /// **'СБРОСИТЬ'**
  String get wordReset;

  /// No description provided for @migrationTitle.
  ///
  /// In ru, this message translates to:
  /// **'Нужно задать мастер-пароль заново'**
  String get migrationTitle;

  /// No description provided for @migrationDesc.
  ///
  /// In ru, this message translates to:
  /// **'В новой версии CLAVIS реализовано настоящее сквозное шифрование хранилища (Argon2id + AES-256-GCM). Ваши серверы, ключи и история сохранены, но мастер-пароль необходимо установить заново.'**
  String get migrationDesc;

  /// No description provided for @migrationNewPasswordHint.
  ///
  /// In ru, this message translates to:
  /// **'Новый мастер-пароль (от 8 символов)'**
  String get migrationNewPasswordHint;

  /// No description provided for @migrationConfirmPasswordHint.
  ///
  /// In ru, this message translates to:
  /// **'Повторите мастер-пароль'**
  String get migrationConfirmPasswordHint;

  /// No description provided for @migrationBtnNoPassword.
  ///
  /// In ru, this message translates to:
  /// **'Использовать без пароля'**
  String get migrationBtnNoPassword;

  /// No description provided for @migrationBtnSave.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить и войти'**
  String get migrationBtnSave;

  /// No description provided for @migrationErrLength.
  ///
  /// In ru, this message translates to:
  /// **'Пароль должен содержать не менее 8 символов'**
  String get migrationErrLength;

  /// No description provided for @migrationErrMismatch.
  ///
  /// In ru, this message translates to:
  /// **'Пароли не совпадают'**
  String get migrationErrMismatch;

  /// No description provided for @migrationErrUpdate.
  ///
  /// In ru, this message translates to:
  /// **'Ошибка обновления профиля'**
  String get migrationErrUpdate;

  /// No description provided for @keyErrorPastePrivate.
  ///
  /// In ru, this message translates to:
  /// **'Вставьте приватный ключ'**
  String get keyErrorPastePrivate;

  /// No description provided for @keyPublicNotSpecified.
  ///
  /// In ru, this message translates to:
  /// **'Открытая часть не указана'**
  String get keyPublicNotSpecified;

  /// No description provided for @tunnelErrorStart.
  ///
  /// In ru, this message translates to:
  /// **'▲ Ошибка запуска туннеля: {error}'**
  String tunnelErrorStart(String error);

  /// No description provided for @tooltipCollapseSidebar.
  ///
  /// In ru, this message translates to:
  /// **'Скрыть панель (Ctrl+B)'**
  String get tooltipCollapseSidebar;

  /// No description provided for @tooltipExpandSidebar.
  ///
  /// In ru, this message translates to:
  /// **'Показать панель (Ctrl+B)'**
  String get tooltipExpandSidebar;

  /// No description provided for @settingSshConfigIntegrationTitle.
  ///
  /// In ru, this message translates to:
  /// **'Интеграция с OpenSSH config'**
  String get settingSshConfigIntegrationTitle;

  /// No description provided for @settingSshConfigIntegrationSubtitle.
  ///
  /// In ru, this message translates to:
  /// **'Подсказывать серверы из системного файла ~/.ssh/config в окне быстрого подключения'**
  String get settingSshConfigIntegrationSubtitle;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
