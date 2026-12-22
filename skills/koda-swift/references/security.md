# Аудит безопасности Swift и SwiftUI-проектов

Руководство задаёт воспроизводимый процесс аудита: от инвентаризации версий и зависимостей до проверки Keychain, сетевых настроек, десериализации и конфигураций платформы.

Конкретные уязвимости и минимальные безопасные версии меняются постоянно, поэтому здесь нет их фиксированного перечня. Сверяй актуальные данные по официальным источникам из шага 2.

**Режим работы по умолчанию — только чтение и отчёт.** Не меняй код, `Info.plist`, entitlements, зависимости и настройки подписи без явного запроса «исправь», «обнови» или «примени митигацию».

## Шаг 1. Инвентаризация окружения и проекта

Собери фактические версии и конфигурацию:

```sh
xcodebuild -version
swift --version
xcodebuild -showsdks
xcodebuild -showBuildSettings -scheme App 2>/dev/null | grep -E 'PRODUCT_BUNDLE_IDENTIFIER|DEPLOYMENT_TARGET|SWIFT_VERSION|CODE_SIGN|ENABLE_USER_SCRIPT_SANDBOXING'
plutil -p Info.plist | grep -A30 -E 'NSAppTransportSecurity|CFBundleURLTypes'
plutil -p App.entitlements 2>/dev/null || true
codesign -d --entitlements :- MyApp.app 2>/dev/null || true
find . -name 'PrivacyInfo.xcprivacy' -not -path './.build/*'
```

Проверь:
- `Package.resolved` и зависимости Xcode-проекта, включая бинарные таргеты, плагины и макросы;
- entitlements, `Info.plist`, privacy manifest `PrivacyInfo.xcprivacy`, ключи URL-схем `CFBundleURLTypes`;
- версии используемых SDK (Firebase, аналитика, реклама, платежи) и их privacy manifest;
- настройки подписи и профилей, а также способ передачи секретов в CI;
- сетевые домены, к которым обращается приложение.

## Шаг 2. Сверка версий и уязвимостей с официальными источниками

Не опирайся на память и на списки из навыка. Для каждого компонента определи актуальную минимальную безопасную версию по первоисточнику.

| Компонент           | Где проверять                                                                                                                                                       |
|---------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Swift и инструменты | [swift.org](https://www.swift.org/), [безопасность Swift](https://www.swift.org/support/security.html), [релизы Swift](https://github.com/swiftlang/swift/releases) |
| Xcode и SDK         | [Xcode release notes](https://developer.apple.com/documentation/xcode-release-notes), [релизы Apple по безопасности](https://support.apple.com/en-us/100100)        |
| Зависимости SwiftPM | [GitHub Advisories](https://github.com/advisories) и Dependabot alerts (поддерживают `Package.resolved`), [OSV.dev](https://osv.dev/), [NVD](https://nvd.nist.gov/) |
| Сторонние SDK       | бюллетени поставщика, релизы и advisories на GitHub, [NVD](https://nvd.nist.gov/)                                                                                   |
| Общие базы          | [CVE.org](https://www.cve.org/), [CISA KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog)                                                           |

Правила сверки:
- у SwiftPM нет встроенной команды аудита: сопоставляй зафиксированные в `Package.resolved` версии и ревизии с GitHub Advisory Database, OSV и NVD; на GitHub включи Dependabot alerts для репозитория;
- для каждой находки фиксируй идентификатор (GHSA или CVE), затронутые диапазоны версий, условия эксплуатации и версию с исправлением;
- если данные источников расходятся, приоритет отдавай бюллетеню поставщика и отмечай это в отчёте;
- не утверждай, что уязвимость подтверждена, пока не сопоставил её с фактической версией из `Package.resolved`.

## Шаг 3. Секреты и Keychain

- Секреты (токены, пароли, ключи API) храни только в Keychain. Запрещено: исходный код, `Info.plist`, `UserDefaults` и `@AppStorage`, `*.xcconfig` в репозитории, логи, `print`, аналитика и крашлитические отчёты.
- Используй `kSecClassGenericPassword` с уникальной парой `kSecAttrService` и `kSecAttrAccount`, а класс защиты — `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` (или `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, если нужен доступ в фоне). Классы без `ThisDeviceOnly` попадают в резервные копии и на другое устройство.
- Для биометрии создавай элемент с `SecAccessControlCreateWithFlags(..., .userPresence, ...)`; одного результата `LAContext.evaluatePolicy` недостаточно как проверки авторизации.
- `SecItemAdd` блокирует поток: вызывай его из фоновой задачи, а не с главного актора.
- Обрабатывай коды `errSecItemNotFound`, `errSecDuplicateItem`, `errSecInteractionNotAllowed` (устройство заблокировано) явно.
- На macOS для доступа к общему Keychain указывай `kSecUseDataProtectionKeychain`; общий доступ между приложениями настраивай через `kSecAttrAccessGroup` и минимальный Keychain Sharing entitlement.
- В CI секреты передавай через защищённые переменные окружения и временные файлы вне рабочей копии; не выводи их в лог командой `set -x`.

```swift
import Security

struct KeychainStore {
    let service: String

    func save(_ data: Data, account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]

        let status = SecItemCopyMatching(query as CFDictionary, nil)
        switch status {
        case errSecSuccess:
            let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
            guard updateStatus == errSecSuccess else { throw KeychainError(status: updateStatus) }
        case errSecItemNotFound:
            var addQuery = query
            addQuery.merge(attributes) { _, new in new }
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw KeychainError(status: addStatus) }
        default:
            throw KeychainError(status: status)
        }
    }

    func read(account: String) throws -> Data {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            throw KeychainError(status: status)
        }
        return data
    }
}
```

- Обфускация и шифрование строк в бинарнике не защищают секрет: строки извлекаются из приложения. Секрет, который не должен быть доступен клиенту, не должен попадать в приложение.
- Для пользовательских данных вне Keychain используй защиту файлов (`Data.WritingOptions.completeFileProtection` или `FileProtectionType.complete`) и исключай чувствительные файлы из резервных копий через `isExcludedFromBackup`.
- Чувствительные экраны закрывай оверлеем при уходе в фон (`scenePhase`), чтобы содержимое не попало в снимок переключателя приложений.
- Логи пиши через `os.Logger` с явной приватностью: интерполяции по умолчанию приватные, но не помечай `.public` значения с персональными данными и токенами.

```swift
import os

private let logger = Logger(subsystem: "ru.example.shop", category: "auth")

func logRefresh(userID: String) {
    logger.info("Токен обновлён для пользователя \(userID, privacy: .private)")
}
```

## Шаг 4. Сеть: ATS и TLS

- App Transport Security включена по умолчанию и требует HTTPS с современным TLS. Не добавляй `NSAllowsArbitraryLoads` — это отключает защиту для всего приложения и требует обоснования при проверке App Store.
- Для отдельных доменов используй узкие исключения `NSExceptionDomains` с `NSExceptionMinimumTLSVersion` и `NSIncludesSubdomains` только там, где без этого нельзя; фиксируй причину и срок устранения.
- `NSAllowsLocalNetworking` допустим для отладки на локальных адресах, но не должен попадать в релизную сборку без необходимости.
- `NSAllowsArbitraryLoadsInWebContent` ослабляет защиту для `WKWebView` — проверяй такие исключения отдельно.
- Проверяй сертификат через `URLSessionTaskDelegate`: для server trust вызывается `urlSession(_:task:didReceive:completionHandler:)`, затем `SecTrustEvaluateWithError(_:_:)`; цепочку сертификатов можно получить через `SecTrustCopyCertificateChain(_:)`.
- Пиннинг (сравнение открытого ключа или сертификата) добавляет защиту от подмены центра сертификации, но усложняет ротацию: предусмотри запасной ключ и план обновления, иначе приложение перестанет подключаться.
- Для чувствительных сценариев используй отдельную конфигурацию `URLSessionConfiguration.ephemeral`, чтобы не оставлять кэш и cookies на диске.
- Cookies и кэш проверяй на предмет `secure` и области действия; для веб-контента при необходимости используй `WKWebsiteDataStore.nonPersistent()`.

```swift
import Foundation
import Security

final class ServerTrustDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust,
              SecTrustEvaluateWithError(trust, nil) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}
```

## Шаг 5. Криптография

- Используй CryptoKit (`SHA256`, `HMAC`, `AES.GCM`, `ChaChaPoly`, `Curve25519`, `P256`) и не реализуй криптографию самостоятельно.
- Ключи и векторы инициализации генерируй через `SymmetricKey(size:)`, `AES.GCM.Nonce()` или `SecRandomCopyBytes(kSecRandomDefault, count, &buffer)`; не используй `arc4random` вручную для ключей и не переиспользуй nonce.
- Сравнение подписей и кодов аутентификации выполняй только штатной проверкой (`HMAC.isValidAuthenticationCode(_:authenticating:using:)`), а не сравнением массивов вручную.
- Хэширование пароля на клиенте не заменяет медленный KDF на сервере (Argon2id, bcrypt, scrypt); клиентская проверка пароля — только UX-фильтр.
- `SHA256` и `HMAC` годятся для целостности и подписи, но не для хранения паролей.
- Не храни ключи шифрования рядом с зашифрованными данными и не выводи их в логи.

```swift
import CryptoKit

let key = SymmetricKey(size: .bits256)
let sealed = try AES.GCM.seal(plaintext, using: key)
let opened = try AES.GCM.open(sealed, using: key)

let digest = SHA256.hash(data: payload)
let tag = HMAC<SHA256>.authenticationCode(for: payload, using: key)
let isValid = HMAC<SHA256>.isValidAuthenticationCode(tag, authenticating: payload, using: key)
```

## Шаг 6. Валидация ввода и десериализация

- Внешние ссылки (`onOpenURL`, universal links, `NSUserActivity`) разбирай в строгий allowlist схем, хостов и путей; числовые параметры проверяй на диапазон, неизвестные маршруты игнорируй.
- Не передавай пользовательские URL в `openURL` и `canOpenURL` без проверки схемы; не открывай произвольные `file://` и `javascript:` адреса.
- `WKWebView`: отключай JavaScript для недоверенных страниц (`WKWebpagePreferences.allowsContentJavaScript = false`), не подставляй пользовательские данные в `evaluateJavaScript(_:)`, проверяй сообщения `WKScriptMessageHandler` и ограничивай навигацию через `WKNavigationDelegate`.
- SQL-запросы к SQLite выполняй только через `sqlite3_prepare_v2` с привязкой параметров (`sqlite3_bind_text`, `sqlite3_bind_int64`); имена таблиц и направление сортировки бери из белого списка.
- Внешние процессы на macOS запускай через `Process` с `executableURL` и массивом `arguments`; не используй `/bin/sh -c` с внешними данными.
- `NSKeyedUnarchiver`: включай `requiresSecureCoding = true` и указывай допустимые классы; избегай `NSKeyedUnarchiver.unarchiveTopLevelObjectWithData(_:)` и других небезопасных методов. Для сетевых данных предпочитай `Codable`.
- Ограничивай размер входящих данных до разбора (`Content-Length`, лимит буфера) и проверяй ошибки `DecodingError`; не доверяй полю, задающему тип объекта.
- XML разбирай с `XMLParser.shouldResolveExternalEntities = false`, чтобы исключить внешние сущности (XXE).
- Не применяй регулярные выражения с вложенными квантификаторами к длинному пользовательскому вводу (catastrophic backtracking); ограничивай длину строки.
- Файлы и пути проверяй после нормализации (`standardizedFileURL`, `resolvingSymlinksInPath()`); не допускай выхода за пределы каталога приложения.
- Не используй `NSClassFromString` и динамическое создание классов по внешним именам.

```swift
func route(from url: URL) -> Route? {
    guard url.scheme == "shop", url.host == "product" else { return nil }
    let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
    guard let rawID = components?.queryItems?.first(where: { $0.name == "id" })?.value,
          let id = Int(rawID), id > 0 else {
        return nil
    }
    return .product(id: id)
}
```

## Шаг 7. Конфигурация платформы

- Entitlements держи минимальными: не включай `get-task-allow` в релизе, не отключай песочницу на macOS и не используй `com.apple.security.cs.disable-library-validation` без крайней необходимости.
- Проверь `Info.plist`: строки описания разрешений (`NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription` и т.п.) должны объяснять цель и быть только для реально используемых API.
- Privacy manifest `PrivacyInfo.xcprivacy` должен быть в основном приложении и в используемых SDK: в нём перечисляются `NSPrivacyAccessedAPITypes` с причинами из списка Apple, `NSPrivacyTracking`, `NSPrivacyTrackingDomains`, `NSPrivacyCollectedDataTypes`. Коды причин сверяй с документацией Apple [Privacy manifest files](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files), а не копируй из примеров.
- Сторонние SDK из списка Apple с обязательными privacy manifest и подписью проверяй на актуальность версий и наличие подписи.
- На iOS проверь отсутствие лишних фоновых режимов (`UIBackgroundModes`) и разрешений на геолокацию «всегда», если они не нужны.
- Не полагайся на детект джейлбрейка как на границу безопасности: это лишь дополнительный сигнал.

Пример записи в `PrivacyInfo.xcprivacy` для `UserDefaults`:

```xml
<key>NSPrivacyAccessedAPITypes</key>
<array>
    <dict>
        <key>NSPrivacyAccessedAPIType</key>
        <string>NSPrivacyAccessedAPICategoryUserDefaults</string>
        <key>NSPrivacyAccessedAPITypeReasons</key>
        <array>
            <string>CA92.1</string>
        </array>
    </dict>
</array>
```

## Шаг 8. Аудит зависимостей и цепочки поставок

- Просмотри `Package.resolved`: ветки и `revision` вместо версий — риск неожиданных изменений; зафиксируй причину каждой такой зависимости.
- Предпочитай `exact` или узкий диапазон для критичных зависимостей; для остальных — `from:` с осознанным мажором.
- Бинарные таргеты: только HTTPS, корректный `checksum`, проверенное происхождение (репозиторий и подпись поставщика). Содержимое бинарного таргета аудиту не поддаётся — считай его доверенным кодом.
- Плагины сборки и макросы выполняют произвольный код во время сборки. Не подключай их из непроверенных источников; `-skipPackagePluginValidation` и `-skipMacroValidation` в Xcode допустимы только в контролируемой CI.
- В `Package.swift` не должно быть `.unsafeFlags` у зависимостей; флаги компилятора и линкеровщика проверяй отдельно.
- Инвентарь зависимостей для отчёта можно получить через `swift package show-dependencies --format json` и `swift package generate-sbom`.
- Проверь, что Dependabot alerts включены для репозитория и что в CI нет шага, автоматически обновляющего зависимости без ревью.

## Шаг 9. Формат итогового отчёта

Оформляй результат структурированно:

1. **Область проверки и ограничения** (что не удалось проверить: нет доступа к устройству, закрытый SDK, отсутствует `Package.resolved`).
2. **Инвентарь версий** (Xcode, Swift, SDK, минимальная версия платформы, ключевые зависимости и SDK).
3. **Таблица находок** (от `Critical` к `Low`):
   - серьёзность и GHSA/CVE, если применимо;
   - компонент и доказательство (файл, строка, вывод команды);
   - сценарий эксплуатации и условия достижимости;
   - конкретное исправление и временная митигация;
   - способ проверки после исправления.
4. **План срочных действий**: обновление уязвимых зависимостей и SDK → исправление хранения секретов и сетевых настроек → ужесточение валидации ввода и конфигурации.

## Критерий завершения

Аудит завершён, когда:
- проверены фактические версии Xcode, Swift, SDK и зависимостей по актуальным официальным источникам;
- проверены `Info.plist`, entitlements, privacy manifest и настройки ATS;
- проверены хранение секретов, логирование, сетевое взаимодействие и десериализация;
- каждая находка подтверждена файлом или командой, а непроверенные области явно перечислены.
