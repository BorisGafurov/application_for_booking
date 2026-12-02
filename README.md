# application_for_booking

«Кабинет Срез» — нативный кабинет мастера для iPhone на SwiftUI. Приложение использует существующий API сайта srezforma.ru и общие данные о записях.

## Первый этап

- Вход мастера по логину и паролю. Сохранённая сессия защищена Keychain и открывается средствами iPhone, включая Face ID.
- Расписание на выбранный день по времени Саратова, рабочие часы и список записей.
- Просмотр карточки визита, услуг, стоимости и скидки, оплаты, напоминаний, подтверждения клиента и заметок.

## Сборка

Минимальная версия — iOS 18.0. Проект собирается в Xcode с iOS SDK. Сторонних зависимостей нет.

Откройте `ApplicationForBooking.xcodeproj` и выберите схему `ApplicationForBooking`. Для установки на физический iPhone выберите свою команду Apple в **Signing & Capabilities**.

```sh
xcodebuild -project ApplicationForBooking.xcodeproj -scheme ApplicationForBooking \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO build
```

Сборка этой командой не подписана и служит для проверки компиляции и состава приложения. Первый этап проверен на Xcode 27.2 для iPhone и симулятора. Вход и загрузка записей проверены на тестовых ответах API. Для измерения плавности и памяти понадобится подписанная сборка на iPhone.

## Документация

- [Этапы переноса](docs/migration.md)
- [Проверка ресурсоёмкости и плавности](docs/performance.md)
- [README сайта](docs/reference/README.md) и [документация по безопасности](docs/reference/SECURITY.md) скопированы из проекта сайта. Относительные ссылки на исходники относятся к репозиторию [CRM_site_for_bots](https://github.com/BorisGafurov/CRM_site_for_bots). Локальная рабочая памятка сайта сохранена в `docs/reference/AGENTS.local.md` и исключена из Git.
