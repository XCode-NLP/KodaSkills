# Тестирование на Swift

Руководство охватывает Swift Testing, XCTest, UI-тесты, снапшоты и покрытие кода. Оба фреймворка сосуществуют в одном проекте: XCTest нужен для UI- и тестов производительности, Swift Testing предпочтителен для нового кода модульных тестов.

Документация: [Swift Testing](https://developer.apple.com/documentation/testing), [Swift Testing на swift.org](https://github.com/swiftlang/swift-testing), [XCTest](https://developer.apple.com/documentation/xctest), [Запуск тестов в Xcode](https://developer.apple.com/documentation/xcode/running-tests-and-interpreting-results).

## Шаг 1. Определи стек тестирования проекта

- `Package.swift` → `.testTarget(...)`, зависимости `Testing` (входит в инструментарий, не пакет) или `swift-testing` (для старых инструментов), `SnapshotTesting`.
- `*.xcodeproj` → тестовые таргеты `*Tests`, `*UITests`, план тестирования `*.xctestplan`.
- CI → команды `swift test` или `xcodebuild test`, флаги `-enableCodeCoverage`, `-testPlan`, `-only-testing`.
- Если проект уже использует XCTest, не переписывай существующие тесты ради смены фреймворка: добавляй новые на Swift Testing.

## Шаг 2. Swift Testing

- Подключение: `import Testing`; тест объявляется атрибутом `@Test`, группа — `@Suite`.
- Проверки: `#expect(...)` для утверждений, `try #require(...)` для развёртывания optional (при `nil` тест падает), `#expect(throws:)` для ожидаемых ошибок, `Issue.record("...")` для явной фиксации провала.
- Тесты выполняются параллельно по умолчанию; общий изменяемый ресурс требует `.serialized` или изоляции через `@Suite`.
- Параметризация: `@Test(arguments:)` запускает тест для каждого аргумента; для нескольких коллекций используйте `zip`.
- Черты (traits): `.disabled("причина")`, `.enabled(if:)`, `.serialized`, `.timeLimit(.minutes(1))`, `.bug("ссылка")`, `.tags(...)`.
- Теги объявляются через `extension Tag { @Tag static var имя: Self }` и позволяют запускать подмножество тестов по категории.
- Асинхронные события проверяются `confirmation(_:body:)`; известные проблемы — `withKnownIssue`.
- С Swift 6.2 и Xcode 26 доступны exit-тесты `#expect(processExitsWith:)` для проверки кода, завершающего процесс.

```swift
import Testing

struct PriceCalculator {
    enum Failure: Error, Equatable {
        case negativePrice
    }

    func applyDiscount(price: Int, percent: Int) throws(Failure) -> Int {
        guard price >= 0 else { throw .negativePrice }
        return price * (100 - percent) / 100
    }
}

extension Tag {
    @Tag static var pricing: Self
}

@Suite("Калькулятор скидок", .tags(.pricing))
struct PriceCalculatorTests {
    @Test("Скидка 15% уменьшает цену")
    func appliesDiscount() throws {
        let result = try PriceCalculator().applyDiscount(price: 1000, percent: 15)
        #expect(result == 850)
    }

    @Test("Отрицательная цена отклоняется", arguments: [-1, -100])
    func rejectsNegativePrice(price: Int) {
        #expect(throws: PriceCalculator.Failure.negativePrice) {
            try PriceCalculator().applyDiscount(price: price, percent: 10)
        }
    }

    @Test("Профиль декодируется из фикстуры")
    func decodesProfile() throws {
        let data = try #require(loadFixture("profile.json"))
        let profile = try JSONDecoder().decode(Profile.self, from: data)
        #expect(profile.id == 42)
    }

    @Test("Сервис отправляет событие")
    func tracksEvent() async {
        await confirmation("Событие отправлено") { confirm in
            let analytics = AnalyticsService { _ in confirm() }
            await analytics.track(.opened)
        }
    }
}
```

Запуск и фильтрация:

```sh
swift test --filter PriceCalculatorTests
swift test --skip IntegrationTests
swift test --enable-swift-testing --disable-xctest
swift test --parallel
```

- По умолчанию `swift test` запускает оба фреймворка; флаги `--enable-swift-testing`, `--disable-xctest` и парные к ним позволяют разделить прогон.
- В Xcode тесты фильтруются по схемам, тегам и именам; для CI используйте `-only-testing` с идентификатором `TestTarget[/TestClass[/TestMethod]]`.

## Шаг 3. XCTest

- Наследуйся от `XCTestCase`, асинхронные тесты помечай `async throws`.
- Ожидания: `expectation(description:)` + `wait(for:timeout:)` или `await fulfillment(of:timeout:)`; избегай `sleep`.
- `XCTUnwrap` разворачивает optional с понятной ошибкой теста.
- Производительность измеряется через `measure(metrics:block:)` с метриками `XCTClockMetric`, `XCTCPUMetric`, `XCTMemoryMetric`, `XCTStorageMetric`, `XCTOSSignpostMetric`, `XCTHitchMetric`, `XCTApplicationLaunchMetric`.
- В `setUp`/`tearDown` освобождай ресурсы; не полагайся на порядок выполнения тестов.

```swift
import XCTest
@testable import PaymentsKit

final class ProfileServiceTests: XCTestCase {
    func testLoadsProfile() async throws {
        let service = ProfileService(client: StubHTTPClient())
        let profile = try await service.profile()
        XCTAssertEqual(profile.id, 42)
    }

    func testCallsCompletion() {
        let expectation = expectation(description: "Колбэк вызван")
        LegacyLoader().load { _ in expectation.fulfill() }
        wait(for: [expectation], timeout: 2)
    }

    func testDecodingPerformance() {
        let data = Fixtures.profilesData
        measure(metrics: [XCTClockMetric(), XCTMemoryMetric()]) {
            _ = try? JSONDecoder().decode([Profile].self, from: data)
        }
    }
}
```

## Шаг 4. UI-тесты

- UI-тесты живут в отдельном таргете `*UITests` и запускаются через `XCUIApplication`.
- Передавай тестовый режим через `launchArguments` или `launchEnvironment`, а не проверяй реальный продакшен-бэкенд.
- Ищи элементы по `accessibilityIdentifier`, который задан во view (см. [SwiftUI](swiftui.md)); для ожидания используй `waitForExistence(timeout:)`.
- Держи UI-тесты короткими и стабильными: один сценарий на тест, без зависимости от сети и системных диалогов.
- Запуск: `xcodebuild test -scheme App -only-testing:AppUITests -destination '...'` (см. [Xcode и сборка](xcode-build.md)).

```swift
import XCTest

final class CheckoutUITests: XCTestCase {
    func testAddToCart() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()

        app.buttons["product-row-42"].tap()
        app.buttons["add-to-cart"].tap()
        XCTAssertTrue(app.staticTexts["cart-total"].waitForExistence(timeout: 5))
    }
}
```

## Шаг 5. Снапшоты

- Для визуальных и структурных снапшотов используй пакет [swift-snapshot-testing](https://github.com/pointfreeco/swift-snapshot-testing): `assertSnapshot(of:as:record:)`.
- Стратегии: `.image(layout: .sizeThatFits)` для SwiftUI-представлений, `.image(layout: .fixed(size:))` для фиксированного кадра, `.json`, `.plist`, `.raw` для данных.
- Эталонные файлы хранятся в репозитории рядом с тестами; при осознанном изменении интерфейса перезаписывай их через `record: .all` или `withSnapshotTesting(record: .all)` и обязательно проверяй дифф.
- В Swift Testing снапшоты включаются чертой `@Suite(.snapshots(record: .failed))`.
- Снапшоты чувствительны к версии ОС, шрифтам и локали: фиксируй рантайм симулятора в CI, задавай `locale` и `timeZone` явно.

```swift
import SnapshotTesting
import SwiftUI
import XCTest
@testable import PaymentsKit

final class ReceiptViewTests: XCTestCase {
    func testReceiptLayout() {
        let view = ReceiptView(receipt: .sample)
            .environment(\.locale, Locale(identifier: "ru_RU"))
        assertSnapshot(of: view, as: .image(layout: .sizeThatFits))
    }
}
```

## Шаг 6. Покрытие и отчёты

```sh
# Пакет
swift test --enable-code-coverage
swift test --show-codecov-path

# Xcode-проект
xcodebuild test -scheme App -destination 'platform=iOS Simulator,name=iPhone 17' \
  -enableCodeCoverage YES -resultBundlePath .build/Test.xcresult
xcrun xccov view --report .build/Test.xcresult
```

- Порог покрытия задавай по критическим модулям, а не по всему проекту; 100% покрытия не является целью.
- Покрытие не заменяет проверку поведения: тесты без утверждений и тесты, повторяющие реализацию, не дают пользы.
- Для повторяемых прогонов используй план тестирования `*.xctestplan` (`-testPlan <имя>`): в нём задаются окружение, язык и набор тестов.

## Тестируемость и тестовые двойники

- Зависимости внедряй через протоколы или замыкания; не обращайся к синглтонам и `URLSession.shared` напрямую.
- Сеть подменяй через `URLProtocol` или абстрактный HTTP-клиент (см. [сеть](networking.md)).
- Время и случайность внедряй через `Clock` и генератор случайных чисел; не проверяй реальное время в тестах.
- Хранилище подменяй in-memory реализацией; Keychain и файловую систему тестируй в изолированных временных путях.
- Не используй `sleep` для синхронизации: используй ожидания, `confirmation` или детерминированные заглушки.

## Чек-лист перед сдачей

- [ ] Новые модульные тесты написаны на Swift Testing (или в стиле проекта), существующие не переписаны без причины.
- [ ] Тесты детерминированы: без `sleep`, реальной сети и зависимости от порядка выполнения.
- [ ] Асинхронные сценарии проверены через `confirmation`, ожидания или внедрённые часы.
- [ ] UI-тесты опираются на `accessibilityIdentifier` и тестовый режим запуска.
- [ ] Снапшоты стабильны, эталоны закоммичены, изменения интерфейса осознанно перезаписаны.
- [ ] Покрытие собрано и разобрано, пороги заданы по критическим модулям.
