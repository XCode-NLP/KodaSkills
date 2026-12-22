# Идиомы современного Swift

Руководство задаёт практические правила написания и рефакторинга кода на Swift. Примеры относятся к современному Swift; перед применением сверь режим языка и минимальную версию платформы проекта.

Документация: [The Swift Programming Language](https://docs.swift.org/swift-book/), [Swift API](https://developer.apple.com/documentation/swift), [Swift Evolution](https://github.com/swiftlang/swift-evolution/tree/main/proposals).

## Шаг 1. Определи режим языка и платформу

```sh
swift --version
xcodebuild -version
```

Проверь также:
- `Package.swift` → `// swift-tools-version:`, `platforms:`, `swiftLanguageModes`, `swiftSettings`;
- `*.xcodeproj/project.pbxproj` → `SWIFT_VERSION`, `IPHONEOS_DEPLOYMENT_TARGET`, `MACOSX_DEPLOYMENT_TARGET`;
- `*.xcconfig` и схемы сборки, где эти параметры могут переопределяться.

**Жёсткое правило:** не используй синтаксис новее режима языка и API новее минимальной версии платформы. Если пример ниже требует более нового API, оберни вызов в `if #available(...)` или выбери совместимый вариант.

## Типы: value и reference

- По умолчанию выбирай `struct` и `enum`: они копируются, потокобезопасны при `Sendable`-полях и предсказуемы в SwiftUI.
- `class` нужен для идентичности объекта, наследования, общего изменяемого состояния, владения ресурсами и `@Observable`-моделей.
- Классы без наследования помечай `final`; методы, меняющие состояние структуры, — `mutating`.
- Для собственных коллекций с тяжёлыми элементами используй copy-on-write через `isKnownUniquelyReferenced(_:)`, а не копирование каждый раз.

```swift
struct Money: Equatable, Hashable, Sendable {
    var amount: Decimal
    var currency: String
}

final class SessionStore {
    private(set) var token: String?

    func update(token: String?) {
        self.token = token
    }
}
```

## Optionals и обработка ошибок

- Разворачивай optional через `guard let` (ранний выход) или `if let`; сокращённая форма `guard let value else` доступна с Swift 5.7.
- Не применяй `!` и `try!` в продуктовом коде. `fatalError` допустим только для заведомо невозможных состояний инварианта.
- `try?` превращает ошибку в `nil` — используй только там, где ошибка действительно не важна; иначе пробрасывай её или обрабатывай в `catch`.
- Возвращай ошибку как значение через `Result`, если это часть контракта функции; для обычных сбоев предпочитай `throws`.
- С Swift 6.0 доступны типизированные ошибки `throws(SomeError)`: компилятор знает тип ошибки и проверяет `catch` на полноту.

```swift
func normalizedEmail(_ raw: String?) -> String? {
    guard let raw else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    return trimmed.isEmpty ? nil : trimmed
}

enum ParseError: Error, Equatable {
    case notANumber(String)
}

func parseCount(_ raw: String) throws(ParseError) -> Int {
    guard let value = Int(raw) else { throw .notANumber(raw) }
    return value
}

enum ApiError: Error, Equatable {
    case invalidURL
    case badStatus(Int)
    case decoding(String)
}

func decodeUser(_ data: Data) -> Result<User, ApiError> {
    do {
        return .success(try JSONDecoder().decode(User.self, from: data))
    } catch {
        return .failure(.decoding(error.localizedDescription))
    }
}
```

Для ошибок, показываемых пользователю, реализуй `LocalizedError` (`errorDescription`, `recoverySuggestion`) вместо вывода `localizedDescription` от произвольной ошибки.

## Протоколы, расширения и обобщения

- Описывай возможности протоколами и давай реализации по умолчанию в `extension`; это упрощает подмену в тестах.
- `some P` (непрозрачный тип) — конкретный тип известен компилятору, избегает боксинга; `any P` (экзистенциал) — нужен, когда тип выбирается во время выполнения или хранится в коллекции. Не скрывай `any` без причины и включай `ExistentialAny`, если проект готов к этому.
- Для протоколов с основным associated type используй первичные associated types (`Sequence<Element>`, `Collection<Element>`) и синтаксис `some Collection<Int>`.
- Условные соответствия (`extension Array: Cacheable where Element: Cacheable`) добавляй только к своим протоколам; соответствие чужого типа чужому протоколу в Swift 6 требует `@retroactive`.

```swift
protocol PriceFormattable {
    func formattedPrice(_ amount: Decimal, currency: String) -> String
}

extension PriceFormattable {
    func formattedPrice(_ amount: Decimal) -> String {
        formattedPrice(amount, currency: "RUB")
    }
}

struct DefaultPriceFormatter: PriceFormattable {
    func formattedPrice(_ amount: Decimal, currency: String) -> String {
        amount.formatted(.currency(code: currency))
    }
}

func makeFormatter() -> some PriceFormattable {
    DefaultPriceFormatter()
}

protocol Cacheable {
    var cacheKey: String { get }
}

extension Array: Cacheable where Element: Cacheable {
    var cacheKey: String { map(\.cacheKey).joined(separator: ",") }
}

func totalCount<S: Sequence<Int>>(_ values: S) -> Int {
    values.reduce(0, +)
}
```

## Перечисления и сопоставление с образцом

- Моделируй состояния через `enum` с associated values вместо набора boolean-флагов.
- `switch` по enum должен быть исчерпывающим: не добавляй `default`, чтобы компилятор находил места при добавлении случая.
- С Swift 5.9 `if` и `switch` можно использовать как выражения.
- `RawRepresentable` и `CaseIterable` подключай, когда нужны строковые ключи или перебор; для сериализуемых значений предпочитай `Codable`.

```swift
enum SyncState: Equatable, Sendable {
    case idle
    case syncing(progress: Double)
    case failed(message: String)

    var isSyncing: Bool {
        switch self {
        case .syncing: true
        case .idle, .failed: false
        }
    }
}
```

## Codable

- Описывай `CodingKeys` явно, если имена полей API отличаются от свойств; не смешивай `CodingKeys` с `keyDecodingStrategy = .convertFromSnakeCase` в одном типе.
- Для необязательных полей используй `decodeIfPresent`; не заменяй отсутствующее значение выдуманным `""` или `0`.
- Настраивай стратегии дат (`dateDecodingStrategy = .iso8601`) и ключей осознанно и одинаково при кодировании и декодировании.
- Обрабатывай `DecodingError` с путём к полю (`codingPath`), чтобы отчёт об ошибке был полезным.
- Типы, которые пересекают границы изоляции, помечай `Sendable`.

```swift
struct User: Codable, Sendable, Equatable {
    let id: Int
    let name: String
    let avatarURL: URL?

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case avatarURL = "avatar_url"
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        avatarURL = try container.decodeIfPresent(URL.self, forKey: .avatarURL)
    }
}

let decoder = JSONDecoder()
decoder.dateDecodingStrategy = .iso8601
```

Не разбирай недоверенный JSON без ограничений по размеру и глубине; требования безопасности см. в [аудите безопасности](security.md).

## Property wrappers

- `wrappedValue` хранит значение, `projectedValue` (доступ через `$`) отдаёт дополнительный контекст.
- Инициализатор с `init(wrappedValue:)` позволяет задавать начальное значение в объявлении свойства.
- Обёртка, меняющая `wrappedValue`, не может быть `struct` с неизменяемым хранилищем; используй изменяемое хранилище и `get`/`set`.
- Не помечай обёртки `@MainActor` без необходимости: в Swift 6 изоляция обёртки распространяется на использующий её тип (см. `DisableOutwardActorInference` в [руководстве по конкурентности](concurrency.md)).

```swift
@propertyWrapper
struct Clamped<Value: Comparable> {
    private let range: ClosedRange<Value>
    private var storage: Value

    init(wrappedValue: Value, _ range: ClosedRange<Value>) {
        self.range = range
        self.storage = min(max(wrappedValue, range.lowerBound), range.upperBound)
    }

    var wrappedValue: Value {
        get { storage }
        set { storage = min(max(newValue, range.lowerBound), range.upperBound) }
    }

    var projectedValue: ClosedRange<Value> { range }
}

struct Settings {
    @Clamped(0...100) var volume = 50
}
```

## Макросы

- Макрос объявляется в библиотечном таргете, а реализуется в отдельном `.macro`-таргете пакета. Для объявления `.macro` в `Package.swift` нужен `import CompilerPluginSupport`.
- Роли: `@freestanding(expression)`, `@freestanding(declaration)`, `@attached(peer)`, `@attached(accessor)`, `@attached(memberAttribute)`, `@attached(member, names:)`, `@attached(extension, conformances:)`.
- Реализация указывается через `#externalMacro(module:type:)`; точка входа — тип с `@main`, реализующий `CompilerPlugin`.
- Версия `swift-syntax` привязана к мажорной версии Swift (600 — Swift 6.0, 604 — Swift 6.4); сверяй актуальные теги в [репозитории swift-syntax](https://github.com/swiftlang/swift-syntax).
- Макросы и плагины выполняют код при сборке. В Xcode их запуск требует доверия; флаги `-skipMacroValidation` и `-skipPackagePluginValidation` допустимы только в доверенной CI (см. [безопасность](security.md)).
- Разворачивание макроса проверяй юнит-тестами через `assertMacroExpansion` из `SwiftSyntaxMacrosTestSupport`.

```swift
// Объявление в библиотечном таргете
@freestanding(expression)
public macro stringify<T>(_ value: T) -> (T, String) =
    #externalMacro(module: "AppMacros", type: "StringifyMacro")

// Реализация в таргете .macro
import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxMacros

@main
struct AppMacroPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [StringifyMacro.self]
}

struct StringifyMacro: ExpressionMacro {
    static func expansion(
        of node: some FreestandingMacroExpansionSyntax,
        in context: some MacroExpansionContext
    ) -> ExprSyntax {
        guard let argument = node.arguments.first?.expression else {
            return "()"
        }
        return "(\(argument), \(literal: argument.description))"
    }
}
```

## Наблюдение за состоянием

- `@Observable` из модуля `Observation` (iOS 17, macOS 14, tvOS 17, watchOS 10 и новее) заменяет `ObservableObject` и `@Published`: SwiftUI подписывается только на прочитанные в `body` свойства.
- Скрывай служебные поля через `@ObservationIgnored`; вне SwiftUI изменения отслеживаются через `withObservationTracking(_:onChange:)` (срабатывает один раз).
- Подробности использования в интерфейсе см. в [руководстве по SwiftUI](swiftui.md).

```swift
import Observation

@Observable
final class ProfileModel {
    var name = ""
    @ObservationIgnored private var cache: [String: String] = [:]
}
```

## Практики на каждый день

- Логируй через `os.Logger` с указанием приватности интерполяций, а не через `print` (см. [безопасность](security.md)).
- Помечай устаревшие API через `@available(*, deprecated, message:)`, а не комментариями.
- Для публичных API библиотек думай о `@inlinable`, `@frozen` и стабильности ABI (см. [Swift Package Manager](spm.md)).
- Изоляцию и `Sendable` разбирай в [руководстве по конкурентности](concurrency.md), а работу с сетью — в [руководстве по URLSession](networking.md).

## Чек-лист перед сдачей

- [ ] Режим языка и минимальная версия платформы проверены; использованный синтаксис и API доступны в них.
- [ ] Нет принудительных развёртываний `!` и `try!` в продуктовом коде; ошибки обрабатываются явно.
- [ ] Публичные типы и протоколы имеют явные контракты; `some` и `any` применены осознанно.
- [ ] `Codable`-типы не смешивают `CodingKeys` со стратегией преобразования ключей, даты настроены явно.
- [ ] Свойства состояния не дублируют вычисляемые значения, а `@Observable`-модели помечены `final` и `@ObservationIgnored` там, где нужно.
- [ ] Макросы и обёртки покрыты тестами; сборка в Xcode и в CI не требует отключения проверки доверия.
