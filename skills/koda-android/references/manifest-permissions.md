# Манифест, разрешения и изменения поведения

Манифест — публичный контракт приложения: он объявляет компоненты, разрешения, точки входа и свойства, которые проверяет система и Google Play. Руководство описывает разметку манифеста, запрос runtime-разрешений и подготовку к изменениям поведения при обновлении `targetSdk`.

## Инвентаризация манифеста

- Найди все манифесты: `app/src/main/AndroidManifest.xml`, переопределения в `src/<flavor>/`, `src/<buildType>/`, а также манифесты библиотек, которые сливаются при сборке.
- Смотри объединённый манифест после сборки: `app/build/intermediates/merged_manifests/<variant>/AndroidManifest.xml` (точный путь зависит от версии AGP).
- Проверь, что библиотеки не приносят лишние разрешения и компоненты; лишние убирай через `tools:node="remove"`, а не правкой чужого кода.
- Атрибуты `tools:` работают только в исходном манифесте: `tools:node="replace"`, `tools:remove`, `tools:selector`.

## Базовые элементы

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools">

    <uses-permission android:name="android.permission.INTERNET" />

    <application
        android:name=".App"
        android:allowBackup="false"
        android:dataExtractionRules="@xml/data_extraction_rules"
        android:fullBackupContent="@xml/backup_rules"
        android:icon="@mipmap/ic_launcher"
        android:label="@string/app_name"
        android:networkSecurityConfig="@xml/network_security_config"
        android:supportsRtl="true"
        android:theme="@style/Theme.App"
        android:usesCleartextTraffic="false">
        <activity
            android:name=".MainActivity"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
```

- `android:name` приложения указывает на класс инициализации (DI, логирование, WorkManager); не делай в `Application.onCreate` тяжёлой работы.
- `android:allowBackup="false"` и правила резервного копирования обсуждай с [безопасностью](security.md#шаг-7-резервное-копирование).
- `android:supportsRtl="true"` включай сразу, если поддерживаются языки с письмом справа налево.
- `android:usesCleartextTraffic="false"` и `networkSecurityConfig` закрывают открытый HTTP; подробности — в [безопасности сети](security.md#шаг-3-сеть-и-tls).
- `android:enableOnBackInvokedCallback` управляет предиктивной навигацией «назад»: на Android 16 для `targetSdk 36` она включена по умолчанию.
- Атрибуты `android:theme`, `android:icon`, `android:label` держи в ресурсах, а не в литералах.

## Компоненты и `exported`

- `android:exported` обязателен для каждого компонента с `intent-filter` начиная с Android 12; задавай его явно всегда, даже без фильтра.
- `exported="true"` ставь только для внешних точек входа: launcher-activity, activity для глубоких ссылок, приёмников системных событий, ContentProvider для других приложений.
- Для экспортируемых компонентов ограничивай доступ через `android:permission` или проверку вызывающей стороны.
- `android:launchMode`, `android:taskAffinity`, `android:excludeFromRecents` и `android:process` меняй осознанно: они влияют на стек задач и восстановление состояния.
- `<service>` с foreground-режимом объявляй с `android:foregroundServiceType` и соответствующим разрешением `FOREGROUND_SERVICE_*`; проверь ограничения версии Android.
- `<provider>` для обмена файлами — `FileProvider` с `android:grantUriPermissions="true"` и узким `file_paths.xml`; `exported="false"`.
- `<receiver>` для системных событий (`BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`) объявляй явно и проверяй действие; для внутренних приёмников используй `RECEIVER_NOT_EXPORTED`.

## Intent-filter и глубокие ссылки

```xml
<activity android:name=".DeepLinkActivity" android:exported="true">
    <intent-filter android:autoVerify="true">
        <action android:name="android.intent.action.VIEW" />
        <category android:name="android.intent.category.DEFAULT" />
        <category android:name="android.intent.category.BROWSABLE" />
        <data android:scheme="https" android:host="example.com" android:pathPrefix="/item" />
    </intent-filter>
</activity>
```

- Для App Links указывай `https`, `autoVerify="true"` и публикуй `assetlinks.json` на домене; проверяй привязку через `adb shell pm get-app-links <package>`.
- Пользовательские схемы (`myapp://`) удобны для внутренних сценариев, но их может перехватить другое приложение: не передавай через них чувствительные данные без проверки.
- В коде проверяй `intent.data` (схему, хост, путь, параметры) и не доверяй `intent.extras`; подробнее — в [безопасности](security.md#шаг-5-глубокие-ссылки-и-intent).
- Внутри приложения используй явные Intent (`setComponent` или `setPackage`), а не неявные.
- `PendingIntent` создавай с `FLAG_IMMUTABLE`, если мутабельность не требуется; мутабельный `PendingIntent` — только с проверкой содержимого.

## Видимость пакетов и `<queries>`

- Начиная с Android 11 приложение видит только ограниченный набор пакетов. Чтобы найти обработчик Intent или проверить наличие приложения, объяви `<queries>`:

```xml
<queries>
    <intent>
        <action android:name="android.intent.action.VIEW" />
        <data android:scheme="https" />
    </intent>
    <package android:name="ru.example.partner" />
</queries>
```

- Не запрашивай `QUERY_ALL_PACKAGES`: это чувствительное разрешение с ограничениями Google Play.
- Если `resolveActivity` возвращает `null`, проверь, объявлен ли нужный Intent в `<queries>`, а не оборачивай вызов в `try/catch`.
- Для проверки доступности браузера или почтового клиента достаточно узкого `<intent>` с нужной схемой.

## Разрешения: объявление

- Объявляй только те разрешения, без которых функция не работает; каждое разрешение проверяй на политику Google Play и минимальную версию API.
- Обычные разрешения (`INTERNET`, `ACCESS_NETWORK_STATE`, `VIBRATE`) выдаются при установке; опасные (`CAMERA`, `RECORD_AUDIO`, `ACCESS_FINE_LOCATION`, `POST_NOTIFICATIONS`, `READ_MEDIA_*`, `BLUETOOTH_*`) требуют runtime-запроса.
- Указывай `android:maxSdkVersion` для разрешений, нужных только старым версиям (например, `READ_EXTERNAL_STORAGE`), чтобы не запрашивать их на новых.
- `<uses-feature android:name="..." android:required="false" />` для необязательного оборудования (камера, NFC, GPS), иначе приложение отфильтруется в Play для устройств без него.
- Предпочитай системные средства выбора файлов и медиа: Photo Picker, `ACTION_OPEN_DOCUMENT`, `ACTION_CREATE_DOCUMENT` не требуют разрешений на хранилище.
- Для фоновой работы используй WorkManager и специализированные API вместо запроса `ACCESS_BACKGROUND_LOCATION` или исключений из оптимизации батареи.
- Не запрашивай `MANAGE_EXTERNAL_STORAGE`, `SYSTEM_ALERT_WINDOW`, `REQUEST_INSTALL_PACKAGES`, `SCHEDULE_EXACT_ALARM` без прямой необходимости: Play проверяет обоснование.

## Runtime-разрешения

Порядок работы:

1. Проверь, выдано ли разрешение: `ContextCompat.checkSelfPermission(context, permission) == PackageManager.PERMISSION_GRANTED`.
2. Если нет — проверь `ActivityCompat.shouldShowRequestPermissionRationale(activity, permission)`. `true` означает, что пользователь уже отказывал и стоит объяснить пользу до повторного запроса.
3. Запроси разрешение через контракт `ActivityResultContracts.RequestPermission` или `RequestMultiplePermissions`; зарегистрируй launcher до перехода в состояние `STARTED`.
4. Обработай отказ: отключи только зависящую функцию, не блокируй остальное приложение.
5. Учитывай, что `shouldShowRequestPermissionRationale` возвращает `false` и при первом запросе, и после окончательного отказа («не спрашивать снова»). Чтобы отличить эти случаи, сохраняй факт запроса в `rememberSaveable` или `DataStore`.

Пример для Compose:

```kotlin
@Composable
fun CameraButton(onGranted: () -> Unit) {
    val context = LocalContext.current
    var asked by rememberSaveable { mutableStateOf(false) }
    val launcher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { granted ->
        if (granted) onGranted()
    }

    Button(
        onClick = {
            when {
                ContextCompat.checkSelfPermission(
                    context,
                    Manifest.permission.CAMERA,
                ) == PackageManager.PERMISSION_GRANTED -> onGranted()
                asked && ActivityCompat.shouldShowRequestPermissionRationale(
                    context as Activity,
                    Manifest.permission.CAMERA,
                ) -> showRationaleDialog {
                    asked = true
                    launcher.launch(Manifest.permission.CAMERA)
                }
                else -> {
                    asked = true
                    launcher.launch(Manifest.permission.CAMERA)
                }
            }
        },
    ) {
        Text("Открыть камеру")
    }
}
```

- Запрашивай разрешение в момент действия пользователя, а не при запуске приложения.
- Не показывай собственный диалог поверх системного и не объясняй отказ в цикле; после окончательного отказа предложи открыть настройки через `Settings.ACTION_APPLICATION_DETAILS_SETTINGS` только по явному действию пользователя.
- Для специальных разрешений используй их собственные экраны настроек: `Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION`, `Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM`, `Settings.ACTION_MANAGE_OVERLAY_PERMISSION`.
- Уведомления: `POST_NOTIFICATIONS` запрашивай на Android 13+ в контексте включения уведомлений; канал создавай заранее.
- Разрешения могут быть отозваны в настройках или автоматически сброшены для неиспользуемых приложений — проверяй их перед каждым использованием, а не один раз при старте.
- Для нескольких разрешений используй `RequestMultiplePermissions` и проверяй каждое по отдельности; не полагайся на группировку разрешений.

## `targetSdk` и изменения поведения

- `targetSdk` включает изменения поведения платформы; повышай его вместе с проверкой раздела `behavior-changes-<версия>` на developer.android.com.
- Google Play требует поддерживать актуальный `targetSdk` для новых приложений и обновлений: сроки и уровни API смотри в [Meet Google Play's target API level requirement](https://developer.android.com/google/play/requirements/target-sdk).
- Просматривай и `behavior-changes-all` — изменения, которые действуют на всех устройствах новой версии независимо от `targetSdk`.

Частые изменения, которые нужно учитывать:

- Android 12 (API 31): обязательный `android:exported`, изменяемость `PendingIntent`, ограничения запуска foreground-сервисов из фона.
- Android 13 (API 33): `POST_NOTIFICATIONS`, гранулярные разрешения на медиа, Photo Picker.
- Android 14 (API 34): обязательные типы foreground-сервисов, ограничения неявных Intent и фоновых запусков.
- Android 15 (API 35): принудительный edge-to-edge, лимит 6 часов в сутки для `dataSync`-сервисов, запрет TLS 1.0 и 1.1, ужесточение формата строк.
- Android 16 (API 36): нельзя отказаться от edge-to-edge, предиктивная навигация «назад» по умолчанию, ограничения ориентации и изменения размера игнорируются на экранах от `sw600dp`, строгая проверка Intent через `intentMatchingFlags` (по желанию).
- Поддержка 16 КБ страниц памяти для нативных библиотек: проверяй требования Play и собирай `.so` с нужным выравниванием.

Проверяй поведение на эмуляторе с нужным API через флаги совместимости:

```bash
adb shell am compat enable <FLAG> <package>
adb shell am compat reset <FLAG> <package>
adb shell am compat reset-all <package>
```

Точные имена флагов и изменения бери из страницы `behavior-changes` нужной версии Android.

## Контрольный список

- [ ] Объединённый манифест просмотрен; лишние разрешения и компоненты из библиотек убраны.
- [ ] `android:exported` задан явно у всех компонентов, экспортируемые компоненты защищены.
- [ ] App Links привязаны к домену, параметры глубоких ссылок проверяются в коде.
- [ ] Нужные `<queries>` объявлены, `QUERY_ALL_PACKAGES` не используется.
- [ ] Разрешения запрашиваются в контексте действия, обработан отказ и окончательный отказ.
- [ ] `targetSdk` соответствует требованиям Play, изменения поведения проверены по документации и флагам совместимости.
