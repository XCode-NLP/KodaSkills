# SwiftUI: состояние, навигация и производительность

Руководство задаёт правила декларативного состояния, жизненного цикла, навигации, списков, доступности и превью. API SwiftUI сильно зависит от версии платформы — проверяй минимальную версию в `platforms` или `IPHONEOS_DEPLOYMENT_TARGET`.

Документация: [SwiftUI](https://developer.apple.com/documentation/swiftui), [Управление данными модели](https://developer.apple.com/documentation/swiftui/model-data), [Навигация](https://developer.apple.com/documentation/swiftui/navigation), [Observation](https://developer.apple.com/documentation/observation).

## Шаг 1. Определи минимальную платформу

| Возможность                                                         | Минимальная версия                                                     |
|---------------------------------------------------------------------|------------------------------------------------------------------------|
| `NavigationStack`, `NavigationSplitView`                            | iOS 16, macOS 13                                                       |
| `@Observable`, `.onChange(of:)` с двумя параметрами, `#Preview`     | iOS 17, macOS 14, Xcode 15                                             |
| `@Entry`, `@Previewable`, `onGeometryChange(for:of:action:)`, `Tab` | iOS 18, macOS 15, Xcode 16                                             |
| `@Observable` недоступен                                            | `ObservableObject`, `@Published`, `@StateObject`, `@EnvironmentObject` |

Если проект поддерживает старые версии, не используй новые API без `if #available(...)` или держи две реализации.

## Шаг 2. Источник истины и обёртки состояния

| Обёртка                                                 | Когда применять                                                                   |
|---------------------------------------------------------|-----------------------------------------------------------------------------------|
| `@State`                                                | значение или `@Observable`-модель, которой владеет представление                  |
| `@Binding`                                              | ссылка на состояние родителя, переданная вниз                                     |
| `@Bindable`                                             | двусторонние привязки к `@Observable`-объекту, полученному извне                  |
| `@Environment(Model.self)`                              | `@Observable`-модель, положенная в окружение через `.environment(model)`          |
| `@Environment(\.key)`                                   | системные значения окружения (`dismiss`, `colorScheme`, `dynamicTypeSize` и т.д.) |
| `@AppStorage`, `@SceneStorage`                          | небольшие несекретные настройки и состояние сцены                                 |
| `@FocusState`                                           | управление фокусом ввода                                                          |
| `@StateObject`, `@ObservedObject`, `@EnvironmentObject` | устаревшие аналоги для `ObservableObject`                                         |

Правила:
- Один владелец состояния: модель создаёт тот, кто ей владеет, через `@State` (или `@StateObject` для `ObservableObject`).
- Производные значения вычисляй в свойстве или методе, а не храни в отдельном `@State`.
- Не клади в `@State` данные, которые можно получить из модели; не создавай `@Observable`-объект внутри `body`.
- В `@AppStorage` и `UserDefaults` не храни токены, пароли и персональные данные (см. [безопасность](security.md)).

```swift
import Observation
import SwiftUI

@Observable
final class CartModel {
    var items: [CartItem] = []
    @ObservationIgnored private var priceCache: [Int: Decimal] = [:]

    var total: Decimal {
        items.reduce(0) { $0 + $1.price * Decimal($1.quantity) }
    }

    func add(_ item: CartItem) {
        items.append(item)
    }
}

struct CartView: View {
    @State private var model = CartModel()

    var body: some View {
        CartList(model: model)
            .environment(model)
    }
}

struct CartList: View {
    @Bindable var model: CartModel

    var body: some View {
        List($model.items) { $item in
            CartRow(item: $item)
        }
    }
}

struct CartRow: View {
    @Binding var item: CartItem

    var body: some View {
        Stepper(value: $item.quantity, in: 1...99) {
            Text(item.title)
        }
    }
}

struct CheckoutButton: View {
    @Environment(CartModel.self) private var cart

    var body: some View {
        Button("Оплатить") { /* ... */ }
            .disabled(cart.items.isEmpty)
    }
}
```

### Переход со старого `ObservableObject`

- `ObservableObject` + `@Published` заменяются на `@Observable` без `@Published`.
- `@StateObject` → `@State`, `@ObservedObject` → `@Bindable` или обычное свойство, `@EnvironmentObject` → `@Environment(Model.self)`.
- Вне SwiftUI изменения `@Observable` отслеживаются через `withObservationTracking(_:onChange:)`; обработчик вызывается один раз, поэтому подписку переустанавливают вручную.

## Жизненный цикл

- Точка входа — `@main struct App: App` со сценами `WindowGroup`, `Window`, `DocumentGroup`.
- Фазы сцены доступны через `@Environment(\.scenePhase)`; не запускай тяжёлую работу в `onAppear` — используй `.task`.
- `.task { }` запускает асинхронную работу при появлении представления и отменяет её при исчезновении; `.task(id: value)` перезапускает при изменении значения.
- `.onAppear` и `.onDisappear` не гарантируют парность вызовов; не держи в них долгоживущие задачи и подписки без отмены.
- `.refreshable { }` добавляет обновление по жесту к спискам и прокручиваемым областям.
- Для делегатов UIKit/AppKit используй `UIApplicationDelegateAdaptor` или `NSApplicationDelegateAdaptor`.

```swift
@main
struct ShopApp: App {
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                // Сохранить черновик заказа
            }
        }
    }
}

struct ProductListView: View {
    let service: ProductService
    @State private var products: [Product] = []
    @State private var loadError: String?

    var body: some View {
        List(products) { product in
            Text(product.title)
        }
        .overlay {
            if let loadError {
                ContentUnavailableView("Не удалось загрузить", systemImage: "exclamationmark.triangle",
                                       description: Text(loadError))
            }
        }
        .task {
            await load()
        }
        .refreshable {
            await load()
        }
    }

    private func load() async {
        do {
            products = try await service.products()
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }
}
```

## Навигация

- `NavigationStack` с типизированным путём (`@State private var path: [Route]`) — основной способ навигации; значения пути должны быть `Hashable`.
- Переходы описываются `.navigationDestination(for: Route.self)`; не смешивай его с устаревшим `NavigationLink(isActive:)`.
- `NavigationPath` нужен, когда маршруты разных типов.
- `NavigationSplitView` — для двух- и трёхколоночного интерфейса на iPad и macOS.
- Модальные представления: `.sheet(item:)` для редактирования выбранного объекта, `.sheet(isPresented:)`, `.fullScreenCover`, `.alert`, `.confirmationDialog`.
- Ссылки извне (`.onOpenURL`) разбирай в строгое перечисление маршрутов и проверяй параметры; неизвестные адреса игнорируй.

```swift
enum Route: Hashable {
    case product(id: Int)
    case settings
}

struct RootView: View {
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            ProductListView(service: .live)
                .navigationTitle("Каталог")
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .product(let id):
                        ProductDetailView(id: id)
                    case .settings:
                        SettingsView()
                    }
                }
        }
        .onOpenURL { url in
            guard let route = Route(deepLink: url) else { return }
            path = [route]
        }
    }
}

struct RootTabs: View {
    var body: some View {
        TabView {
            Tab("Каталог", systemImage: "square.grid.2x2") {
                CatalogView()
            }
            Tab("Корзина", systemImage: "cart") {
                CartView()
            }
        }
    }
}
```

- `Tab(_:systemImage:content:)` доступен с iOS 18 и macOS 15; для более старых версий используй `TabView` с `.tabItem`.
- Закрытие модального представления — `@Environment(\.dismiss)`.

## Представления и композиция

- Разбивай `body` на небольшие структуры-представления: это ускоряет перерисовку и упрощает превью.
- `body` помечен `@MainActor`; не выполняй в нём сетевые вызовы, сортировку больших массивов, создание `DateFormatter` и `NumberFormatter`.
- Форматирование делай через `FormatStyle` (`amount.formatted(.currency(code: "RUB"))`) и кэшируй тяжёлые форматтеры в модели.
- Для сравнения представлений по значению реализуй `Equatable` и применяй `.equatable()`; не делай `Equatable` поверх замыканий-колбэков.
- `.animation(_:value:)` привязывай к конкретному значению, а не ко всему представлению; для переходов используй `@Namespace` и `matchedGeometryEffect`, для сложных анимаций — `PhaseAnimator` и `KeyframeAnimator` (iOS 17+).

## Списки и производительность

- Используй `List` или `ScrollView` с `LazyVStack` и `LazyHStack`; обычный `VStack` в `ScrollView` создаёт все строки сразу.
- Идентификаторы должны быть стабильными: `Identifiable` по `id` модели. Не используй `id: \.self` для изменяемых или повторяющихся значений и не бери `offset` из `enumerated()` — это ломает переиспользование и анимации.
- Не создавай тяжёлые объекты в `body` строки: `AsyncImage` не кэширует изображения, для списков загружай уменьшенные копии через собственный кэш (см. [производительность](performance.md)).
- Не оборачивай каждую строку в `GeometryReader`: для реакции на размер используй `onGeometryChange(for:of:action:)` (iOS 18+) или передавай размеры сверху.
- Для сложной векторной графики используй `Canvas`, а `drawingGroup()` применяй осознанно: он растрирует слой и ухудшает текст и интерактивность.
- Для отладки лишних обновлений добавляй в `body` строку `let _ = Self._printChanges()` и убирай её перед коммитом.
- Проверяй списки инструментами SwiftUI и Hangs в Instruments (см. [производительность](performance.md)).

```swift
struct ProductRow: View, Equatable {
    let product: Product

    var body: some View {
        HStack(spacing: 12) {
            ProductThumbnail(url: product.thumbnailURL)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading) {
                Text(product.title)
                Text(product.price, format: .currency(code: "RUB"))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct ProductList: View {
    let products: [Product]

    var body: some View {
        List {
            ForEach(products) { product in
                ProductRow(product: product)
                    .equatable()
            }
        }
    }
}
```

## Доступность и локализация

- Задавай `accessibilityLabel`, `accessibilityHint` и `accessibilityValue` для элементов без текста и для составных строк; объединяй элементы через `.accessibilityElement(children: .combine)`.
- `accessibilityIdentifier` нужен для UI-тестов и не заменяет пользовательский заголовок.
- Поддерживай Dynamic Type: не фиксируй размеры шрифтов, используй текстовые стили и `@ScaledMetric` для иконок и отступов; проверяй интерфейс на максимальных размерах.
- Учитывай `@Environment(\.accessibilityReduceMotion)`, `\.colorScheme`, `\.dynamicTypeSize`; не передавай смысл только цветом.
- Делай цели нажатия не меньше 44×44 пунктов; скрывай декоративные изображения через `.accessibilityHidden(true)`.
- Строки интерфейса — через `LocalizedStringKey` или `String(localized:)`; не склеивай переведённые фрагменты вручную, используй интерполяцию.

```swift
struct PriceBadge: View {
    let price: Decimal

    @ScaledMetric(relativeTo: .caption) private var iconSize = 16

    var body: some View {
        Label {
            Text(price, format: .currency(code: "RUB"))
        } icon: {
            Image(systemName: "tag")
                .frame(width: iconSize, height: iconSize)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Цена: \(price.formatted(.currency(code: "RUB")))"))
        .accessibilityIdentifier("price-badge")
    }
}
```

## Превью

- `#Preview { ... }` работает в Xcode 15 и новее и не собирается на не-Apple платформах; превью в пакете требуют открытия пакета в Xcode.
- Давай превью осмысленные имена: `#Preview("Пустая корзина") { ... }`; проверяй светлую и тёмную тему, длинные строки и крупный шрифт.
- `#Preview(traits: .sizeThatFitsLayout)` подгоняет размер под содержимое — удобно для ячеек и бейджей.
- `@Previewable` (Xcode 16+) позволяет объявить `@State` прямо внутри `#Preview`:

```swift
extension CartModel {
    static var preview: CartModel {
        let model = CartModel()
        model.add(.sample)
        return model
    }
}

#Preview("С наполненной корзиной") {
    @Previewable @State var model = CartModel.preview
    CartList(model: model)
}

#Preview("Бейдж цены", traits: .sizeThatFitsLayout) {
    PriceBadge(price: 1299)
        .padding()
}
```

## Чек-лист перед сдачей

- [ ] Минимальная версия платформы проверена; новые API закрыты проверкой доступности.
- [ ] У каждого состояния один владелец; производные значения не хранятся в `@State`.
- [ ] `@Observable`-модели помечены `final`, служебные поля — `@ObservationIgnored`; вне SwiftUI используется `withObservationTracking`.
- [ ] Асинхронная работа привязана к `.task`, отмена и ошибки обработаны.
- [ ] Навигация типизирована, внешние ссылки валидируются.
- [ ] Списки ленивые, с идентификаторами по модели; в `body` нет тяжёлых вычислений и форматтеров.
- [ ] Доступность, Dynamic Type и локализация проверены; превью покрывают ключевые состояния.
