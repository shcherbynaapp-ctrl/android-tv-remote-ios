# Universal TV Remote: Smart — пульт для любых Android TV / Google TV (iPhone)

Приложение-пульт для телевизоров и приставок на Android TV / Google TV: Sony, TCL, Philips, Hisense, Xiaomi, Chromecast with Google TV, Nvidia Shield и др.
Не работает с Samsung (Tizen), LG (webOS), Hisense VIDAA, Philips Saphi/Titan OS, Roku, Fire TV.
Фиолетово-оранжевая палитра, анимации в стиле iOS. Название на экране iPhone: **UniRemote TV**.

**Что умеет:** автопоиск ТВ в Wi-Fi, сопряжение по коду с экрана, D-pad и OK, назад / домой / меню,
питание, громкость (удержание = быстро), без звука, каналы, тачпад со свайпами и ползунком чувствительности,
медиа-кнопки, клавиатура для поиска на ТВ, запуск YouTube / Netflix / Кинопоиска и др., цифры,
вибро-отклик, несколько телевизоров, обучение при первом запуске.

## Как установить на iPhone (пошагово)

Нужно: Mac с Xcode, iPhone, кабель (или iPhone в той же Wi-Fi сети), Apple ID.

1. **Скачайте проект.** На странице репозитория нажмите зелёную кнопку **Code → Download ZIP**
   и распакуйте архив (двойной клик).
2. **Откройте проект.** В распакованной папке дважды кликните файл **`TVRemote.xcodeproj`**. Откроется Xcode.
3. **Войдите в Apple ID в Xcode** (один раз): меню **Xcode → Settings… → Accounts → «+» → Apple ID**.
4. **Выберите команду (Team).** Слева кликните синюю иконку **TVRemote** → в центре выберите цель
   **TVRemote** → вкладка **Signing & Capabilities** → в поле **Team** выберите своё имя.
   - Если аккаунт разработчика ещё на проверке, выберите вариант **«(Personal Team)»** — это бесплатно и работает.
5. **Bundle Identifier.** Там же стоит `com.atv.universalremote`. Если Xcode пишет, что идентификатор занят,
   допишите в конец что угодно, например `com.atv.universalremote2`.
6. **Подключите iPhone** кабелем, разблокируйте его и нажмите «Доверять этому компьютеру».
7. **Включите режим разработчика на iPhone** (один раз): **Настройки → Конфиденциальность и безопасность →
   Режим разработчика → Вкл**, телефон перезагрузится.
8. **Выберите iPhone** вверху окна Xcode (рядом с названием TVRemote) и нажмите **▶︎ (Run)**.
9. Если iPhone пишет «Недоверенный разработчик»: **Настройки → Основные → VPN и управление устройством →
   ваш Apple ID → Доверять**. Затем снова нажмите ▶︎.

> С бесплатной Personal Team приложение работает 7 дней, потом просто нажмите ▶︎ в Xcode ещё раз.
> С платным аккаунтом разработчика — год.

## Установка без Xcode (через TestFlight)

Приложение собирается в облаке GitHub и приходит на iPhone через приложение TestFlight.

1. **Bundle ID** `com.atv.universalremote` уже зарегистрирован, Team ID `K2D223J9QH` уже вписан в проект.
2. **Приложение в App Store Connect:** [appstoreconnect.apple.com](https://appstoreconnect.apple.com/apps) → «+» → New App →
   iOS, любое уникальное имя, язык русский, Bundle ID `com.atv.universalremote`, SKU `atvremote001` → Create.
3. **API-ключ:** App Store Connect → Users and Access → Integrations → App Store Connect API → Team Keys → «+»,
   доступ **Admin** → скачайте файл `.p8` (скачать можно только один раз), запишите **Key ID** и **Issuer ID**.
5. **Секреты в GitHub:** репозиторий → Settings → Secrets and variables → Actions → New repository secret:
   - `ASC_KEY_ID` — Key ID
   - `ASC_ISSUER_ID` — Issuer ID
   - `ASC_KEY_P8` — весь текст файла `.p8` (откройте его в TextEdit и скопируйте целиком)
6. **Запуск:** вкладка **Actions** → **TestFlight** → **Run workflow**. Сборка идёт 10–20 минут.
7. **Установка:** через 10–30 минут после сборки: App Store Connect → ваше приложение → TestFlight →
   Internal Testing → «+» группа → добавьте себя. На iPhone установите **TestFlight** из App Store и нажмите «Установить».

Для новой версии просто снова нажмите **Run workflow**.

## Тексты App Store на всех языках одной кнопкой

Все тексты для страницы в App Store лежат в `appstore/locales.json` (50 языков; проверка лимитов: `python3 .github/scripts/check_texts.py`). Actions → **App Store texts** → **Run workflow**: для каждого языка заполнятся Promotional Text, Description, Keywords, Support URL, Marketing URL, а в App Information — Name, Subtitle и Privacy Policy URL. Уже существующие языки обновляются, ничего не удаляется. Нужны те же секреты, что для TestFlight. Скриншоты не трогаются: где своих нет, App Store показывает скриншоты основного языка.

## Firebase без ручных шагов

1. В [Google Cloud Console → Service accounts](https://console.cloud.google.com/iam-admin/serviceaccounts) выберите проект Firebase, создайте сервисный аккаунт с ролью **Firebase Admin** и скачайте ключ JSON (Keys → Add key → JSON).
2. Вставьте весь текст JSON в секрет `FIREBASE_SERVICE_ACCOUNT` (Settings → Secrets and variables → Actions).
3. Запустите Actions → **Firebase app** с нужным Bundle ID: приложение зарегистрируется в общем Firebase-проекте, а в логе будет видно, сколько приложений из 30 уже занято. Workflow **TestFlight** сам скачивает `GoogleService-Info.plist` при сборке, в репозиторий ничего не попадает.

## Первый запуск

1. Пролистайте обучение.
2. Разрешите доступ к **локальной сети** (iPhone спросит). Без этого телевизор не найдётся.
3. Выберите телевизор из списка (или введите его IP: на ТВ **Настройки → Сеть и Интернет**).
4. На экране телевизора появится код из 6 символов — введите его. Готово, больше код не понадобится.

## Если что-то не работает

- **Телевизор не находится:** iPhone и ТВ должны быть в одной Wi-Fi сети. Проверьте
  **Настройки iPhone → Конфиденциальность → Локальная сеть → UniRemote TV = вкл.** Или введите IP вручную.
- **Код не появляется на ТВ:** на телевизоре должны быть приложение/сервис «Android TV Remote Service»
  (на большинстве Android TV / Google TV есть по умолчанию). Перезагрузите ТВ.
- **Клавиатура:** сначала откройте поле поиска на телевизоре, потом печатайте в приложении.
- **«Сопрячь заново»** есть на экране ошибки подключения.

## Как это устроено (для разработчиков)

- `TVRemote/Protocol` — протокол Android TV Remote v2: TLS с клиентским сертификатом, protobuf-сообщения,
  сопряжение на порту 6467, управление на 6466, поиск через Bonjour `_androidtvremote2._tcp`.
- Клиентский сертификат создаётся на каждом iPhone при первом запуске и хранится в Keychain;
  телевизор запоминает его при сопряжении. Секретов в репозитории нет.
- `TVRemote/Views` — интерфейс на SwiftUI, палитра в `Views/Theme.swift`.
- `.github/scripts/brand_assets.py` рисует иконку и шаблоны скриншотов.
- Требуется iOS 17+, Xcode 16+.
