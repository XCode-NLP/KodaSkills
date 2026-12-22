# Хранение данных в iOS-приложении

Выбор хранилища зависит от типа данных, требований к приватности, объёму, синхронизации и доступу из расширений. Не используй одно хранилище для всего: настройки, секреты, файлы, структурированные данные и кэш имеют разные требования.

## Шаг 1. Выбери подходящее хранилище

| Данные                                         | Хранилище                          | Ограничения                                                                |
|------------------------------------------------|------------------------------------|----------------------------------------------------------------------------|
| Небольшие настройки, флаги, выбранные значения | `UserDefaults`, `@AppStorage`      | Не для секретов, больших объёмов и критичных бизнес-данных.                |
| Пароли, токены, ключи                          | Keychain                           | Нужен контроль класса доступности и доступа из расширений.                 |
| Документы пользователя                         | Файлы в `Documents`                | Попадают в резервную копию iCloud по умолчанию.                            |
| Кэш, изображения, временные файлы              | `Caches`, `tmp`                    | Система может очистить; исключай из резервной копии.                       |
| Структурированные данные                       | Core Data, SwiftData, SQLite/GRDB  | Нужны модель, миграции и контроль конкурентности.                          |
| Общие данные приложения и расширения           | App Group container                | Ограниченный общий контейнер; не храни в нём секреты без Keychain Sharing. |
| Синхронизация между устройствами               | iCloud, CloudKit, iCloud Documents | Требует аккаунта, обработки конфликтов и проверки квот.                    |

## Шаг 2. `UserDefaults` и `@AppStorage`

```swift
enum SettingsKey {
    static let selectedTheme = "selectedTheme"
}

UserDefaults.standard.set("dark", forKey: SettingsKey.selectedTheme)
let theme = UserDefaults.standard.string(forKey: SettingsKey.selectedTheme)
```

Правила:

- Храни только небольшие значения, которые не являются секретами.
- Не используй `UserDefaults` для критичных данных: запись не гарантирует немедленную синхронизацию с диском.
- Для тестов создавай экземпляр с отдельным `suiteName` и очищай его между тестами.
- Не включай `UserDefaults` в Privacy Manifest без причины: если используешь API, объяви `NSPrivacyAccessedAPICategoryUserDefaults` и обоснование.

## Шаг 3. Keychain для секретов

Для токенов, паролей и ключей используй `Security` API или проверенную обёртку:

```swift
let baseQuery: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "com.example.app.auth",
    kSecAttrAccount as String: "accessToken",
]

SecItemDelete(baseQuery as CFDictionary)

var addQuery = baseQuery
addQuery[kSecValueData as String] = Data(token.utf8)
addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

let status = SecItemAdd(addQuery as CFDictionary, nil)
guard status == errSecSuccess else {
    throw KeychainError.unexpectedStatus(status)
}
```

Правила:

- Выбирай класс доступности осознанно: `AfterFirstUnlockThisDeviceOnly` не синхронизирует секрет через iCloud и не требует разблокировки при каждом обращении; для максимальной защиты используй `WhenUnlockedThisDeviceOnly`.
- Не используй `kSecAttrAccessibleAlways` и не храни секреты в `UserDefaults`, `Info.plist`, `@AppStorage`, исходниках и логах.
- Для биометрии используй `SecAccessControl` с `userPresence`; не подменяй проверку биометрии локальной логикой.
- Для доступа из расширений задай Keychain Sharing entitlement и `kSecAttrAccessGroup`.
- Обрабатывай `errSecDuplicateItem`, `errSecItemNotFound` и ошибки блокировки устройства.

## Шаг 4. Файлы и защита данных

Используй каталоги приложения через `FileManager`:

```swift
let documents = try FileManager.default.url(
    for: .documentDirectory,
    in: .userDomainMask,
    appropriateFor: nil,
    create: true,
)
let fileURL = documents.appendingPathComponent("profile.json")
```

Правила:

- Для документов пользователя используй `Documents`; для кэша — `Caches`; для временных файлов — `tmp`.
- Задавай класс защиты файлов: `FileProtectionType.complete` или `completeUnlessOpen`, если данные должны быть недоступны при заблокированном устройстве.
- Исключай кэш и восстановимые файлы из резервной копии через `isExcludedFromBackup`.
- Не храни загруженные пользователем файлы в корне бандла и не исполняй их как код.
- Проверяй доступное место и обрабатывай ошибки записи; не пиши большие файлы на главном потоке.
- Для изображений и больших бинарных данных используй `Data(contentsOf:options: .mappedIfSafe)` или потоковое чтение, а не загрузку целиком без необходимости.

## Шаг 5. Core Data и SwiftData

### Core Data

- Модель храни в `*.xcdatamodeld`; версионируй модель и используй lightweight migration, если изменения совместимы.
- Для фоновых операций используй `newBackgroundContext()` и `perform`/`performAndWait`; не передавай `NSManagedObject` между контекстами и потоками.
- Включай `NSPersistentContainer` с явным описанием store; проверяй ошибки загрузки и миграции.
- Не храни в базе пароли и токены; для них используй Keychain.
- Настраивай `NSPersistentStoreDescription` для защиты файлов и исключения кэша из резервной копии, если это необходимо.

### SwiftData

- `@Model` и `ModelContainer` доступны начиная с iOS 17; проверяй доступность через `@available` или повышай deployment target осознанно.
- Создавай контейнер в точке входа и передавай `ModelContext` через окружение; не создавай отдельный контейнер на каждый экран.
- Для фоновых операций используй `ModelActor` и отдельный контекст; не обращайся к модели из другого актора без изоляции.
- Планируй миграции заранее: `VersionedSchema` и `SchemaMigrationPlan` помогают управлять изменениями.

## Шаг 6. App Groups и общий контейнер

Если приложение и расширение обмениваются данными:

```swift
let container = FileManager.default.containerURL(
    forSecurityApplicationGroupIdentifier: "group.com.example.app"
)
let defaults = UserDefaults(suiteName: "group.com.example.app")
```

Правила:

- Добавь App Group в entitlements приложения и расширения; без этого контейнер недоступен.
- Для секретов используй Keychain Sharing, а не общий `UserDefaults`.
- Проверяй, что расширение не читает данные, которые ему не нужны; минимизируй общий контейнер.
- Не храни в App Group единственную копию критичных данных без резервной копии и миграции.

## Шаг 7. iCloud и синхронизация

- Включай CloudKit или iCloud Documents только при явной потребности; проверь entitlements и контейнеры.
- Обрабатывай отсутствие iCloud-аккаунта, отключённый iCloud Drive, нехватку места и конфликты версий.
- Не синхронизируй секреты через iCloud без шифрования и явного согласия пользователя.
- Для синхронизации больших файлов используй `NSMetadataQuery` или `FileManager` API с прогрессом и отменой.
- Тестируй сценарии: первое устройство, второе устройство, офлайн-изменения, конфликт и удаление.

## Шаг 8. Кэш и очистка

- Ограничивай размер кэша (например, `NSCache` или собственный лимит) и очищай его при нехватке памяти.
- Не храни в кэше персональные данные дольше необходимого; при выходе из аккаунта очищай кэш и Keychain.
- При удалении аккаунта удаляй локальные данные, если это требует политика конфиденциальности.
- Проверяй, что очистка кэша не удаляет пользовательские документы и незавершённые операции.

## Чек-лист перед сдачей

- [ ] Для каждого типа данных выбрано подходящее хранилище; секреты находятся только в Keychain.
- [ ] Файлы имеют нужный класс защиты и корректно исключены или включены в резервную копию.
- [ ] Модели Core Data/SwiftData версионированы, миграции проверены, конкурентность соблюдена.
- [ ] App Group и Keychain Sharing настроены только для необходимых целей.
- [ ] Обработаны отсутствие iCloud, нехватка места, ошибки записи и конфликты синхронизации.
- [ ] Кэш ограничен, очищается при выходе из аккаунта и не содержит лишних персональных данных.
