# Подпись, нотаризация, песочница и упаковка приложений

Руководство описывает подготовку macOS-приложений и установщиков к распространению: `codesign`, hardened runtime, entitlements, App Sandbox, `notarytool`, `stapler`, `spctl`, универсальные бинарники и упаковку `.app`, `.dmg`, `.pkg`.

## Шаг 1. Проверь сертификаты и инструменты

```sh
security find-identity -v -p codesigning
codesign --version 2>/dev/null || true
xcrun notarytool --version
spctl --status
sw_vers
```

- Для распространения вне Mac App Store нужны сертификаты **Developer ID Application** (подпись приложения) и **Developer ID Installer** (подпись `.pkg`).
- Для Mac App Store используются **Apple Distribution** / **Mac Installer Distribution** и песочница.
- Список идентификаторов в связке ключей: `security find-identity -v -p codesigning`. Если сертификат не виден, проверь связку ключей и срок действия, а не подписывай ad-hoc.
- Не подписывай ad-hoc (`codesign --sign -`) релиз: такая подпись не проходит Gatekeeper и нотаризацию. Ad-hoc допустим только для локальной сборки и тестов.
- Актуальные требования к подписи и нотаризации сверяй с [Apple Developer Documentation: Notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) и [Hardened Runtime](https://developer.apple.com/documentation/security/hardened-runtime).

## Шаг 2. Подпиши код правильно

Порядок подписи — изнутри наружу: сначала вложенные фреймворки, динамические библиотеки, helper-приложения, XPC-службы и плагины, затем основной `.app`.

```sh
# Пример подписи вложенного фреймворка
codesign --force --sign "Developer ID Application: Example Corp (TEAMID)" \
    --options runtime --timestamp \
    App.app/Contents/Frameworks/Lib.framework

# Подпись основного приложения с entitlements
codesign --force --sign "Developer ID Application: Example Corp (TEAMID)" \
    --options runtime --timestamp \
    --entitlements App.entitlements \
    App.app
```

Правила:

- `--options runtime` включает hardened runtime — обязательное условие нотаризации.
- `--timestamp` добавляет защищённую метку времени; без неё нотаризация не пройдёт.
- `--entitlements <файл>` встраивает entitlements. Минимизируй набор исключений: каждое исключение ослабляет защиту.
- **Не используй `--deep` при подписи.** В `man codesign` он помечен как устаревший для подписи начиная с macOS 13: он применяет одни и те же опции ко всем вложенным объектам, что почти никогда не нужно. Подписывай вложенный код явно.
- Для проверки `--deep` использовать можно: `codesign --verify --deep --strict --verbose=2 App.app` рекурсивно проверяет вложенный код.
- `--force` заменяет существующую подпись. Не применяй его к системным приложениям и чужим бандлам.
- Если сертификат лежит в отдельной связке ключей, укажи `--keychain <путь>`.

Проверка подписи:

```sh
codesign --verify --deep --strict --verbose=2 App.app
codesign -dv --verbose=4 App.app
codesign -d --entitlements - App.app
```

- `codesign -dv --verbose=4` показывает `Identifier`, `Format`, `Authority`, `TeamIdentifier`, `Timestamp`, `Runtime Version`, `Sealed Resources` и другие поля. Убедись, что `Authority` — ожидаемый сертификат, `Timestamp` присутствует, а `flags` содержат `runtime`.
- `codesign -d --entitlements -` выводит entitlements в стандартный вывод; устаревшая форма `:-` ещё работает, но выдаёт предупреждение.
- `codesign --verify --deep --strict` проверяет целостность ресурсов и вложенного кода. Ошибка `code object is not signed at all` означает неподписанный вложенный объект.

## Шаг 3. Hardened runtime и entitlements

Hardened runtime ограничивает загрузку библиотек, исполнение изменяемой памяти, отладку и подмену окружения. Исключения задаются в entitlements и должны быть обоснованы.

| Ключ | Когда нужен | Риск |
|---|---|---|
| `com.apple.security.cs.allow-jit` | JIT-компиляция (JavaScript-движки, .NET, Java) | Разрешает исполняемую память через `MAP_JIT` |
| `com.apple.security.cs.allow-unsigned-executable-memory` | Старые движки без `MAP_JIT` | Ослабляет защиту памяти |
| `com.apple.security.cs.allow-dyld-environment-variables` | Подмена `DYLD_*` (редко нужно в релизе) | Позволяет инъекцию библиотек |
| `com.apple.security.cs.disable-library-validation` | Загрузка плагинов, подписанных другим Team ID | Отключает проверку подписи библиотек |
| `com.apple.security.cs.debugger` | Отладчик, которому нужно прикрепляться к процессам | Расширяет права отладки |
| `com.apple.security.get-task-allow` | Только debug-сборки | В релизе запрещает нотаризацию и открывает отладку |
| `com.apple.security.automation.apple-events` | Отправка AppleEvents другим приложениям | Требует разрешения «Автоматизация» |

- Не добавляй исключения «на всякий случай»: сначала выясни, какую именно проверку runtime нарушает приложение, и исправь причину.
- `com.apple.security.get-task-allow` должен быть `false` или отсутствовать в релизной подписи.
- Шаблон исключений: [hardened-runtime.entitlements](../assets/hardened-runtime.entitlements).

## Шаг 4. App Sandbox

App Sandbox ограничивает доступ приложения к файлам, сети и устройствам. Она обязательна для Mac App Store и может использоваться в приложениях Developer ID.

```xml
<key>com.apple.security.app-sandbox</key>
<true/>
<key>com.apple.security.files.user-selected.read-write</key>
<true/>
<key>com.apple.security.network.client</key>
<true/>
```

Основные ключи песочницы:

- `com.apple.security.app-sandbox` — включает песочницу;
- `com.apple.security.files.user-selected.read-write` — доступ к файлам, выбранным пользователем через `NSOpenPanel`/`NSSavePanel`;
- `com.apple.security.files.downloads.read-write` — доступ к каталогу загрузок;
- `com.apple.security.network.client` и `com.apple.security.network.server` — исходящие и входящие сетевые соединения;
- `com.apple.security.device.camera` и `com.apple.security.device.audio-input` — камера и микрофон;
- `com.apple.security.automation.apple-events` — управление другими приложениями через AppleEvents.

Правила:

- Данные песочницы хранятся в `~/Library/Containers/<bundle-id>`; не пытайся писать в произвольные пути вне контейнера — используй пользовательский выбор файла, закладки безопасности (security-scoped bookmarks) или группы приложений.
- Не отключай песочницу в сборке для Mac App Store и не добавляй временные исключения (`com.apple.security.temporary-exception.*`) без необходимости.
- Шаблон: [app-sandbox.entitlements](../assets/app-sandbox.entitlements).

## Шаг 5. Нотаризация

Нотаризация — автоматическая проверка Apple. Требования: Developer ID Application, hardened runtime, `--timestamp`, корректная подпись всего вложенного кода и отсутствие запрещённых entitlements.

### Сохрани учётные данные в Keychain

```sh
xcrun notarytool store-credentials "AC_PASSWORD" \
    --apple-id "developer@example.com" \
    --team-id "TEAMID"
```

- Пароль приложения (app-specific password) введи в интерактивном запросе; не передавай его в командной строке и не храни в сценариях.
- Вместо Apple ID можно использовать ключ App Store Connect API: `--key <путь> --key-id <id> --issuer <issuer>` (issuer не нужен для Individual API Key).
- Профиль хранится в Keychain; в CI используй отдельную связку ключей и не выводи её содержимое в журналы.

### Подготовь архив и отправь

```sh
# Архив приложения для нотаризации
ditto -c -k --sequesterRsrc --keepParent App.app App.zip

# Отправка и ожидание результата
xcrun notarytool submit App.zip --keychain-profile "AC_PASSWORD" --wait

# Просмотр журнала отклонённой отправки
xcrun notarytool log <submission-id> --keychain-profile "AC_PASSWORD"
```

- Для `.dmg` и `.pkg` можно отправлять их напрямую: `xcrun notarytool submit App.dmg --keychain-profile ... --wait`.
- `--wait` ждёт завершения обработки; без него команда возвращает идентификатор отправки, и статус нужно проверять через `xcrun notarytool info <submission-id>` или `xcrun notarytool wait`.
- Для машинного разбора добавь `--output-format json`. Не считай успехом код возврата без проверки статуса `Accepted`.
- При отказе смотри `xcrun notarytool log`: там указаны конкретные проблемы подписи, entitlements или вложенных бинарников.

### Прикрепи билет (staple)

```sh
xcrun stapler staple App.app
xcrun stapler staple App.dmg
xcrun stapler staple App.pkg
xcrun stapler validate App.app
```

- `stapler` поддерживает UDIF-образы `.dmg`, подписанные бандлы приложений и подписанные плоские `.pkg`. К `.zip` билет не прикрепляется: прикрепи его к `.app` или `.dmg` до упаковки.
- После `staple` проверь `spctl --assess --type execute --verbose=4 App.app` и `spctl --assess --type install --verbose=4 App.pkg`. Оценка должна пройти без обращения к сети.
- `stapler validate` проверяет наличие и корректность прикреплённого билета.

## Шаг 6. Универсальные бинарники и структура `.app`

```sh
lipo -archs App.app/Contents/MacOS/App
lipo -create -output App-universal arm64/App x86_64/App
file App.app/Contents/MacOS/App
```

- Универсальный (fat) бинарник содержит `arm64` и `x86_64`. Проверяй архитектуры через `lipo -archs` и `file`.
- Для сборки под обе архитектуры используй `lipo -create` или соответствующие настройки Xcode; не склеивай бинарники разных версий кода.
- Типичная структура `.app`:

```
App.app/
├── Contents/
│   ├── Info.plist
│   ├── MacOS/
│   │   └── App
│   ├── Resources/
│   ├── Frameworks/
│   ├── Helpers/
│   └── _CodeSignature/
```

- `Info.plist` содержит `CFBundleIdentifier`, `CFBundleExecutable`, `CFBundleVersion`, `CFBundleShortVersionString`, `LSMinimumSystemVersion`. Проверяй `plutil -lint App.app/Contents/Info.plist`.
- Не редактируй `_CodeSignature` и `CodeResources` вручную: они пересоздаются при подписи.
- После изменения `Info.plist`, ресурсов или вложенных файлов подпись становится недействительной — переподпиши приложение.

## Шаг 7. Упакуй `.dmg` и `.pkg`

### Образ диска `.dmg`

```sh
hdiutil create -volname "App" -srcfolder App.app -ov -format UDZO App.dmg
hdiutil attach App.dmg -nobrowse
hdiutil detach /Volumes/App
```

- `-format UDZO` — сжатый образ только для чтения; `-ov` перезаписывает существующий файл.
- Часто рядом с `.app` кладут символическую ссылку на `/Applications`, чтобы пользователь мог перетащить приложение.
- Подпиши `.dmg` сертификатом Developer ID Application (`codesign --sign ... --timestamp App.dmg`) и нотаризуй его, затем прикрепи билет через `stapler`.
- Не включай в образ посторонние файлы и не отключай карантин у пользователя.

### Установщик `.pkg`

```sh
pkgbuild --component App.app \
    --install-location /Applications \
    --identifier com.example.app \
    --version 1.0.0 \
    App-component.pkg

productbuild --component App.app /Applications \
    --sign "Developer ID Installer: Example Corp (TEAMID)" \
    --timestamp \
    App.pkg

productsign --sign "Developer ID Installer: Example Corp (TEAMID)" \
    in.pkg out.pkg
```

- `pkgbuild --component` создаёт пакет из готового бандла; `--install-location /Applications` задаёт каталог установки. Для сложной раскладки используй `--root` и `--scripts`.
- `productbuild` собирает продукт из компонентов и подписывает его сертификатом **Developer ID Installer**. Для сложного интерфейса установки подготовь `distribution.xml`: `productbuild --synthesize --package App-component.pkg distribution.xml`, затем `productbuild --distribution distribution.xml --package-path . App.pkg`.
- `productsign` переподписывает уже собранный `.pkg`; полезно, если пакет тестировали без подписи.
- Не подписывай `.pkg` сертификатом Developer ID Application — нужен именно Developer ID Installer.

## Шаг 8. Установка и обновление

```sh
sudo installer -pkg App.pkg -target /
installer -verboseR -pkg App.pkg -target /
pkgutil --pkgs
pkgutil --pkg-info com.example.app
```

- `installer` устанавливает `.pkg`; `-target /` указывает системный том. Для установки без прав администратора используй `-target CurrentUserHomeDirectory`, если пакет это поддерживает.
- `pkgutil --pkg-info` показывает версию и путь установленного пакета; по этим данным проверяй обновления.
- Приложение из `.dmg` обычно копируют в `/Applications` через Finder; после копирования подпись сохраняется.
- Снятие карантина (`xattr -dr com.apple.quarantine /Applications/App.app`) не заменяет подпись и нотаризацию и допустимо только для проверенного файла (см. [основы macOS](system-basics.md)).

## Проверка результата

- [ ] `codesign --verify --deep --strict --verbose=2` проходит для `.app` и вложенных объектов.
- [ ] `codesign -dv --verbose=4` показывает Developer ID, timestamp и флаг runtime; `get-task-allow` отсутствует.
- [ ] `xcrun notarytool submit` вернул `Accepted`, билет прикреплён через `stapler`, `stapler validate` проходит.
- [ ] `spctl --assess --type execute` и `spctl --assess --type install` проходят без предупреждений.
- [ ] `.pkg` подписан сертификатом Developer ID Installer, `.dmg` нотаризован и содержит только нужные файлы.
