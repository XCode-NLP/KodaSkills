# Инструменты и отладка Android

Руководство собирает команды `adb`, работу с эмуляторами и AVD, `sdkmanager`, `bundletool`, инструменты Android Studio и статические проверки. Перед использованием сверь версии инструментов с проектом и [документацией Android Studio](https://developer.android.com/studio).

## ADB

```bash
adb devices -l                                  # список устройств и эмуляторов
adb -s <serial> <команда>                       # выбрать конкретное устройство
adb shell getprop ro.build.version.sdk          # версия API устройства
adb shell wm size && adb shell wm density       # размер и плотность экрана
```

### Журналы и диагностика

```bash
adb logcat -v time -s MyTag                     # фильтр по тегу
adb logcat --pid=$(adb shell pidof -s <package>) # логи конкретного процесса
adb logcat -b crash                             # буфер падений
adb bugreport bugreport.zip                     # полный отчёт для анализа ANR и состояния
```

- Фильтруй вывод по тегу, PID или приоритету (`*:E`), а не читай весь поток.
- Для поиска ANR используй `adb logcat -b events | grep am_anr`, для падений — `-b crash`.
- `adb shell dumpsys activity processes` показывает процессы и их состояние; `dumpsys activity activities` — стек задач и Activity.

### Установка и управление приложением

```bash
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb install-multiple *.apk
adb uninstall <package>
adb shell pm clear <package>                    # очистить данные приложения
adb shell pm list packages | grep <часть_имени>
adb shell pm path <package>
adb shell pm grant <package> android.permission.CAMERA
adb shell pm revoke <package> android.permission.CAMERA
```

- `pm grant` работает только для разрешений, объявленных в манифесте; для специальных разрешений используй их экраны настроек.
- `adb reverse tcp:8080 tcp:8080` пробрасывает порт с устройства на компьютер, `adb forward` — с компьютера на устройство.

### Запуск и отладка компонентов

```bash
adb shell am start -n <package>/.MainActivity
adb shell am start -a android.intent.action.VIEW -d "https://example.com/item/1"
adb shell am force-stop <package>
adb shell am kill <package>
adb shell am compat enable <FLAG> <package>
adb shell am compat reset <FLAG> <package>
```

- `am start` с `-d` и `-a` проверяет глубокие ссылки и обработку Intent.
- `am kill` имитирует смерть фонового процесса, `am force-stop` принудительно останавливает приложение.
- `am compat` включает и сбрасывает флаги изменений поведения для проверки `targetSdk`.

### Снимки экрана и ввод

```bash
adb exec-out screencap -p > screen.png
adb shell screenrecord /sdcard/demo.mp4
adb pull /sdcard/demo.mp4
adb shell input tap 500 1000
adb shell input text "hello"
```

### Состояние устройства

```bash
adb shell dumpsys package <package>             # версия, разрешения, компоненты
adb shell dumpsys meminfo <package>             # память процесса
adb shell dumpsys gfxinfo <package> framestats  # кадры и jank
adb shell dumpsys jobscheduler                  # задания WorkManager и JobScheduler
adb shell settings get global <ключ>
adb shell settings put global window_animation_scale 0
```

- Перед инструментальными тестами отключай анимации тремя настройками (`window_animation_scale`, `transition_animation_scale`, `animator_duration_scale`), а после — возвращай значения.
- `adb shell pm get-app-links <package>` проверяет привязку App Links.

## Эмулятор и AVD

```bash
emulator -list-avds
emulator -avd <имя> -no-snapshot -no-boot-anim
avdmanager list avd
avdmanager create avd -n pixel_api -k "system-images;android-<API>;google_apis;arm64-v8a" -d pixel_7
sdkmanager --list_installed
sdkmanager --licenses
sdkmanager "platform-tools" "platforms;android-<API>" "build-tools;<версия>" "system-images;android-<API>;google_apis;arm64-v8a"
```

- `ANDROID_HOME` (или `ANDROID_SDK_ROOT`) должен указывать на установленный Android SDK; в проекте путь можно задать в `local.properties` (`sdk.dir`), но этот файл не коммитится.
- Утилиты `sdkmanager` и `avdmanager` находятся в `cmdline-tools/latest/bin`; убедись, что они в `PATH`.
- Для эмулятора выбирай образ под архитектуру компьютера (`arm64-v8a` на Apple Silicon, `x86_64` на x86 с аппаратной виртуализацией).
- Создавай отдельные AVD под разные уровни API и размеры экрана; для воспроизводимых тестов используй `-no-snapshot` и чистый образ.
- Если эмулятор не запускается, проверь поддержку виртуализации (Hypervisor.Framework на macOS, KVM на Linux), свободное место и версию `emulator` в SDK.
- `sdkmanager --list_installed` показывает установленные платформы, build-tools и образы; сверяй с `compileSdk` и `targetSdk` проекта.

## bundletool

```bash
bundletool build-apks --bundle=app/build/outputs/bundle/release/app-release.aab \
  --output=app.apks \
  --ks=upload-keystore.jks --ks-key-alias=upload \
  --ks-pass=pass:<пароль> --key-pass=pass:<пароль>
bundletool build-apks --bundle=app-release.aab --output=app.apks --connected-device
bundletool get-device-spec --output=device-spec.json
bundletool build-apks --bundle=app-release.aab --output=app.apks --device-spec=device-spec.json
bundletool install-apks --apks=app.apks
bundletool validate --bundle=app-release.aab
bundletool dump manifest --bundle=app-release.aab
```

- AAB нельзя установить напрямую: для локальной проверки собери APK через `bundletool` или `./gradlew :app:assembleRelease`.
- `--connected-device` собирает APK под подключённое устройство; `--device-spec` воспроизводит набор для конкретного устройства.
- Для быстрой проверки на любом устройстве можно собрать универсальный APK: `bundletool build-apks --mode=universal --bundle=... --output=app.apks`.
- `bundletool validate` проверяет структуру AAB перед загрузкой в Play.
- `apkanalyzer` (`apkanalyzer apk summary`, `apkanalyzer manifest print`, `apkanalyzer dex packages`) и `aapt2 dump badging` помогают проверить итоговый APK: пакет, версию, разрешения, размер.

## Android Studio и профилирование

- **Layout Inspector** показывает дерево View и Compose, размеры, отступы и счётчики рекомпозиций; используй его для поиска лишних перерисовок и наложений.
- **Profiler**: CPU (трассировка методов), Memory (heap dump, утечки), Network (запросы), Energy (потребление батареи).
- **Build Analyzer** и **APK Analyzer** показывают вклад зависимостей и ресурсов в размер и время сборки.
- **Database Inspector** и **Device Explorer** позволяют смотреть базу Room и файлы приложения на устройстве.
- **Logcat** в Studio поддерживает фильтры по процессу, тегу и уровню; сохраняй полезные фильтры в конфигурации.
- **App Inspection** объединяет инспекторы базы, сети и фоновых задач; используй его для проверки WorkManager.
- **Perfetto** и системные трассировки — для глубокого анализа jank и блокировок; Macrobenchmark и Baseline Profiles — в [производительности](performance.md).

## Статические проверки

```bash
./gradlew :app:lintDebug
./gradlew :app:lintRelease
./gradlew :app:detekt
./gradlew :app:ktlintCheck
```

- Android Lint входит в AGP: проверяет API, разрешения, безопасность, производительность, доступность и локализацию. Настройки — в блоке `lint { }`, базовый набор — `lint-baseline.xml`; не отключай проверки без причины.
- `lintDebug` быстрее `lintRelease`, но перед релизом запускай `lintRelease` и просматривай отчёт `app/build/reports/lint-results-*.html`.
- detekt и ktlint настраиваются по проекту; общие рекомендации — в [навыке koda-kotlin](../../koda-kotlin/references/quality-tools.md).
- Проверяй граф зависимостей: `./gradlew :app:dependencies --configuration releaseRuntimeClasspath` и `dependencyInsight`.
- Не запускай автоисправления линтеров при проверке, если пользователь не просил менять файлы.

## Контрольный список

- [ ] `adb devices` видит нужное устройство, версия API соответствует проверяемому сценарию.
- [ ] Логи и дампы собраны точечно, без чтения всего `logcat`.
- [ ] AVD создан под нужный API и архитектуру, анимации для тестов отключены.
- [ ] AAB проверен через `bundletool validate` и установлен локально через `bundletool` или release APK.
- [ ] Layout Inspector и Profiler использованы для проверки UI и производительности.
- [ ] `lintDebug`, detekt и ktlint выполнены, отчёт lint просмотрен.
