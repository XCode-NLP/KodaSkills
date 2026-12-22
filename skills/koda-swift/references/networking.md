# Работа с сетью: URLSession

Руководство описывает построение HTTP-клиента на `URLSession`: запросы, разбор ответов, конфигурацию, повторы, фоновые загрузки и тестирование. Асинхронные методы `URLSession` доступны с iOS 15 и macOS 12.

Документация: [URLSession](https://developer.apple.com/documentation/foundation/urlsession), [URLSessionConfiguration](https://developer.apple.com/documentation/foundation/urlsessionconfiguration), [Preventing insecure network connections](https://developer.apple.com/documentation/security/preventing-insecure-network-connections).

## Шаг 1. Спроектируй клиент

- Не вызывай `URLSession.shared` из моделей и представлений напрямую: оберни сеть в клиент, который принимает `URLSession` и базовый URL.
- Типизируй ошибки (`APIError`), отделяя транспортные сбои (`URLError`), HTTP-статусы и ошибки декодирования.
- Декодер и энкодер настраивай один раз и переиспользуй; не создавай `JSONDecoder` на каждый запрос.
- Токены бери из Keychain (см. [безопасность](security.md)); обновление токена делай в одном месте и защищай от гонок актором.
- Не логируй заголовки с авторизацией и тела запросов с персональными данными.

```swift
import Foundation

enum APIError: Error {
    case invalidResponse
    case httpStatus(Int, body: Data)
    case decoding(Error)
}

struct HTTPClient {
    private let session: URLSession
    private let baseURL: URL
    private let decoder: JSONDecoder

    init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    func get<T: Decodable>(_ path: String, as type: T.Type) async throws -> T {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return try await send(request, as: type)
    }

    func post<Body: Encodable, T: Decodable>(_ path: String, body: Body, as type: T.Type) async throws -> T {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return try await send(request, as: type)
    }

    private func send<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.httpStatus(http.statusCode, body: data)
        }
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decoding(error)
        }
    }
}
```

- `URL.appending(path:)` доступен с iOS 16 и macOS 13; на более старых версиях используй `appendingPathComponent(_:)`.
- Проверяй статус до декодирования и не считай любой ответ с телом успешным.
- Для `204 No Content` и пустых ответов делай отдельный путь без декодирования.

## Шаг 2. Настрой `URLSessionConfiguration`

```swift
let configuration = URLSessionConfiguration.ephemeral
configuration.timeoutIntervalForRequest = 15
configuration.timeoutIntervalForResource = 60
configuration.waitsForConnectivity = true
configuration.httpAdditionalHeaders = ["Accept-Language": "ru"]
configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
configuration.httpMaximumConnectionsPerHost = 4
configuration.tlsMinimumSupportedProtocolVersion = .TLSv12

let session = URLSession(configuration: configuration)
```

- `.default` — обычная сессия с кэшем и cookies на диске; `.ephemeral` — без дискового кэша и cookies (для чувствительных запросов); `.background(withIdentifier:)` — фоновые передачи.
- `waitsForConnectivity = true` заставляет задачу ждать сеть вместо мгновенной ошибки; сочетание с `timeoutIntervalForResource` задаёт общий предел ожидания.
- `requestCachePolicy = .reloadIgnoringLocalCacheData` полезен для данных, которые должны быть свежими; для статики оставь кэш включённым.
- `allowsExpensiveNetworkAccess` и `allowsConstrainedNetworkAccess` позволяют уважать экономию трафика; `isDiscretionary` уместен для фоновых задач.
- ATS включена для всех сессий; минимальную версию TLS можно поднять через `tlsMinimumSupportedProtocolVersion`, а исключения задаются только в `Info.plist` (см. [безопасность](security.md)).

## Шаг 3. Повторы и отмена

- Повторяй только идемпотентные запросы и только при временных сбоях (`URLError.timedOut`, `.networkConnectionLost`, `.notConnectedToInternet`, `.cannotConnectToHost`) или кодах 429 и 5xx.
- Используй экспоненциальную задержку с ограничением числа попыток и уважай заголовок `Retry-After`.
- Не проглатывай `CancellationError`: при отмене задачи `URLSession` отменяет и сетевой запрос.
- Для `POST` с побочными эффектами предусмотри ключ идемпотентности, а не слепой повтор.

```swift
func getWithRetry<T: Decodable>(
    _ path: String,
    as type: T.Type,
    client: HTTPClient,
    attempts: Int = 3
) async throws -> T {
    var lastError: Error?
    for attempt in 0..<attempts {
        do {
            return try await client.get(path, as: type)
        } catch let error as URLError
            where [.timedOut, .networkConnectionLost, .notConnectedToInternet].contains(error.code) {
            lastError = error
            let delay = Duration.seconds(pow(2, Double(attempt)))
            try await Task.sleep(for: delay)
        }
    }
    throw lastError ?? URLError(.unknown)
}
```

## Шаг 4. Загрузка и выгрузка

- `session.upload(for:from:)` отправляет данные из памяти, `session.download(for:)` сохраняет ответ в файл и возвращает временный URL — перенеси файл до возврата из области видимости.
- `session.bytes(for:)` даёт потоковый ответ и `AsyncBytes.lines` для построчного чтения (например, SSE).
- Для больших файлов используй `downloadTask` с прогрессом через `URLSessionDownloadDelegate` и возобновляемую загрузку.
- Фоновые передачи требуют `URLSessionConfiguration.background(withIdentifier:)`, `sessionSendsLaunchEvents = true`, делегата и обработки `handleEventsForBackgroundURLSession` в делегате приложения: в `urlSessionDidFinishEvents(forBackgroundURLSession:)` вызывай сохранённый completion handler.

```swift
final class DownloadManager: NSObject, URLSessionDownloadDelegate {
    private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.background(withIdentifier: "ru.example.shop.downloads")
        configuration.sessionSendsLaunchEvents = true
        configuration.isDiscretionary = false
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }()

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // Перенести location в постоянное хранилище до выхода из метода
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        // Вызвать сохранённый completion handler из handleEventsForBackgroundURLSession
    }
}
```

## Шаг 5. Аутентификация и cookies

- Передавай токен в заголовке `Authorization: Bearer <токен>`; не клади его в query-параметр, чтобы он не попал в логи и историю.
- При 401 обновляй токен один раз и повторяй исходный запрос; параллельные запросы должны ждать одно обновление (актор или общая задача).
- Храни токены в Keychain и очищай при выходе из аккаунта.
- Не отключай проверку сертификата и не ослабляй ATS ради отладки в релизной сборке; для тестовых стендов используй отдельную конфигурацию.
- Cookies для веб-контента держи в `WKWebsiteDataStore.nonPersistent()` или очищай после выхода.

```swift
actor TokenProvider {
    private var token: String?
    private var refreshTask: Task<String, Error>?

    init(token: String?) {
        self.token = token
    }

    func validToken(refresh: @Sendable () async throws -> String) async throws -> String {
        if let token { return token }
        if let refreshTask { return try await refreshTask.value }
        let task = Task { try await refresh() }
        refreshTask = task
        defer { refreshTask = nil }
        let newToken = try await task.value
        token = newToken
        return newToken
    }
}
```

## Шаг 6. Ошибки и наблюдаемость

- Различай `URLError.cancelled` (отмена задачи), `.notConnectedToInternet`, `.timedOut`, `.cannotFindHost`, `.secureConnectionFailed` — для каждого свой текст и поведение.
- `DecodingError` разбирай с `codingPath`, чтобы видеть, какое поле не совпало с моделью.
- Логируй метод, путь и статус без токенов и тел запросов; для отладки сетевых ошибок используй `os.Logger` с приватными интерполяциями.
- В тестах и на стендах подменяй транспорт, а не реальный сервер.

## Шаг 7. Тестирование сети

```swift
final class StubURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

func makeStubSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [StubURLProtocol.self]
    return URLSession(configuration: configuration)
}
```

- `protocolClasses` подменяет транспорт для любой сессии; в `handler` возвращай `HTTPURLResponse(url:statusCode:httpVersion:headerFields:)` и тело.
- Дополнительно опиши протокол `HTTPClientProtocol` и подставляй фейк в модульных тестах — это проще и быстрее, чем поднимать `URLProtocol`.
- Проверяй и успешные ответы, и ошибки: 401, 404, 500, таймаут, некорректный JSON.

## Чек-лист перед сдачей

- [ ] Сеть изолирована в клиенте, ошибки типизированы, статус проверяется до декодирования.
- [ ] Токены берутся из Keychain, не попадают в query и логи; обновление токена защищено от гонок.
- [ ] Таймауты, `waitsForConnectivity` и политика кэша заданы осознанно.
- [ ] Повторы применяются только к идемпотентным запросам и не проглатывают отмену.
- [ ] Фоновые передачи обрабатывают завершение событий и переносят файлы из временного каталога.
- [ ] Тесты покрывают успешные ответы и типовые ошибки через `URLProtocol` или фейк.
