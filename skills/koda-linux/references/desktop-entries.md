# Desktop-файлы Linux

Руководство по составлению, установке и проверке файлов `.desktop` по спецификации freedesktop.org. Desktop-файл — это не сценарий, а описание приложения или ссылки для меню, файлового менеджера и автозапуска. Смежные материалы: [systemd](systemd.md), [безопасность](security.md), [диагностика](diagnostics.md).

Спецификация и справочники: [Desktop Entry Specification](https://specifications.freedesktop.org/desktop-entry-spec/latest/), [Desktop Menu Specification](https://specifications.freedesktop.org/menu-spec/latest/), [XDG Base Directory Specification](https://specifications.freedesktop.org/basedir-spec/latest/). Сверяй поля с версией спецификации, которую поддерживает окружение.

## Шаг 1. Где лежат desktop-файлы

| Область | Каталог | Когда использовать |
|---|---|---|
| Пакет | `/usr/share/applications/` | файлы из пакетов дистрибутива; не правь вручную |
| Локально для всех | `/usr/local/share/applications/` | приложение, установленное администратором вручную |
| Пользователь | `~/.local/share/applications/` или `$XDG_DATA_HOME/applications/` | личные приложения и переопределения |
| Автозапуск пользователя | `~/.config/autostart/` или `$XDG_CONFIG_HOME/autostart/` | запуск GUI-приложения при входе в сессию |
| Автозапуск для всех | `/etc/xdg/autostart/` | системный автозапуск для всех пользователей |
| Меню и ярлыки | `~/.local/share/applications/` | ярлыки в меню и на рабочем столе |

- Поиск идёт по `$XDG_DATA_DIRS` (обычно `/usr/local/share:/usr/share`) и `$XDG_DATA_HOME`; пользовательский файл с тем же именем перекрывает системный.
- Имя файла — `<app>.desktop`, например `example-editor.desktop`. Для Flatpak и Wayland-приложений используй идентификатор приложения, например `org.example.Editor.desktop`: по нему оконный менеджер сопоставляет окно с ярлыком.
- Не редактируй файлы в `/usr/share/applications/`: их перезапишет обновление пакета. Для изменения сделай копию в `~/.local/share/applications/` или используй drop-in-механизм дистрибутива, если он есть.
- Каталог приложений и меню обновляет `update-desktop-database`; после установки или удаления файла запусти его для нужного каталога.

## Шаг 2. Минимальный файл

```ini
[Desktop Entry]
Type=Application
Name=Example Editor
Name[ru]=Пример редактора
Comment=Редактирование текстовых файлов
Exec=/usr/local/bin/example-editor %F
Icon=example-editor
Terminal=false
Categories=Utility;TextEditor;
```

Обязательные и часто используемые поля:

| Поле | Назначение |
|---|---|
| `Type` | `Application`, `Link` или `Directory`; для приложений — `Application` |
| `Name` | Отображаемое имя; можно задать переводы `Name[ru]`, `Name[de]` |
| `GenericName` | Общее название категории, например «Текстовый редактор» |
| `Comment` | Краткое описание для подсказки |
| `Exec` | Команда запуска; обязательна для `Application`, если не включён `DBusActivatable` |
| `TryExec` | Проверка наличия исполняемого файла; если его нет, ярлык считается недоступным |
| `Icon` | Имя иконки из темы или абсолютный путь к файлу |
| `Terminal` | `true`, если приложение должно запускаться в терминале |
| `Path` | Рабочий каталог процесса |
| `Categories` | Категории меню через `;`, например `Utility;TextEditor;` |
| `MimeType` | Типы файлов через `;`, например `text/plain;text/markdown;` |
| `Keywords` | Ключевые слова для поиска в меню через `;` |
| `StartupNotify` | `true`, если приложение поддерживает уведомление о запуске |
| `StartupWMClass` | Класс окна для сопоставления с ярлыком (X11 и некоторые Wayland-окружения) |
| `NoDisplay` | `true` — скрыть из меню, но файл остаётся доступным для запуска по MIME-типу |
| `Hidden` | `true` — скрыть или перекрыть файл с тем же именем из другого каталога |
| `OnlyShowIn`, `NotShowIn` | Показывать только в перечисленных окружениях или скрыть в них, например `GNOME;KDE;` |
| `Actions` | Список дополнительных действий через `;` |
| `Version` | Версия спецификации desktop-файла, обычно `1.0`, а не версия приложения |

- `Version` в desktop-файле — версия спецификации Desktop Entry, а не версия программы. Версию программы в меню обычно не указывают.
- `Categories` должна заканчиваться `;`. Используй зарегистрированные категории, например `AudioVideo;Audio;`, `Development;IDE;`, `Graphics;`, `Network;WebBrowser;`, `Office;`, `System;Monitor;`, `Utility;TextEditor;`.
- `MimeType` и `Keywords` также разделяются `;`, и список должен заканчиваться `;`.
- Кодировка файла — UTF-8 без BOM, переводы строк — LF. Строки с `#` в начале считаются комментариями.
- В строковых значениях экранируй `\`, переводы строк и табуляцию (`\\`, `\n`, `\t`); не используй сырые переводы строк внутри значения.

## Шаг 3. Команда `Exec` и подстановки

```ini
Exec=/usr/local/bin/example-editor --new-window %F
```

| Код | Что подставляет окружение |
|---|---|
| `%f` | Один локальный файл |
| `%F` | Список локальных файлов |
| `%u` | Один URL |
| `%U` | Список URL |
| `%i` | Иконка приложения (два аргумента: `--icon` и значение) |
| `%c` | Переведённое имя приложения |
| `%k` | Путь к самому desktop-файлу |
| `%%` | Литеральный символ `%` |

Правила:

- Не используй `%f`/`%F` для приложения, которое не принимает файлы, и `%u`/`%U` для приложения, которое не умеет разбирать URL. Лишний код приведёт к передаче непонятных аргументов.
- Коды подстановки не должны находиться внутри кавычек: `Exec="/opt/My App/run.sh" %F`, а не `Exec="/opt/My App/run.sh %F"`.
- Если путь или аргумент содержит пробелы и специальные символы, заключи его в двойные кавычки и экранируй `"`, `` ` ``, `$` и `\` обратным слешем. Одинарные кавычки в desktop-файле не являются кавычками оболочки.
- Указывай абсолютный путь к исполняемому файлу, если он известен. Если указано только имя, окружение ищет его в `PATH`, и результат зависит от сессии.
- Не подставляй пользовательский ввод в `Exec` через `sh -c`: desktop-файл не должен выполнять произвольную оболочку. Если нужен сценарий-обёртка, установи его с правами `755`, проверь содержимое и передавай аргументы как отдельные `"$@"`.
- Не передавай пароли, токены и ключи в аргументах `Exec`: они видны в списке процессов, журналах и настройках. Используй переменные окружения, файл с правами `0600` или хранилище секретов.
- Для приложений Flatpak используй `Exec=flatpak run org.example.Editor %F`, а не путь внутри песочницы.

Примеры:

```ini
# Приложение с пробелом в пути и файлами
Exec="/opt/Example Editor/bin/editor" --open %F

# Браузер для ссылок
Exec=/usr/bin/firefox %U

# Терминальная утилита
Exec=/usr/bin/htop
Terminal=true
```

## Шаг 4. Дополнительные действия

```ini
Actions=NewWindow;Preferences;

[Desktop Action NewWindow]
Name=Новое окно
Name[en]=New Window
Exec=/usr/local/bin/example-editor --new-window

[Desktop Action Preferences]
Name=Настройки
Exec=/usr/local/bin/example-editor --preferences
```

- Список `Actions` содержит имена действий через `;`; для каждого действия нужна группа `[Desktop Action <имя>]`.
- В группе действия обязательны `Name` и `Exec`; `Icon` необязателен. Поля `Type`, `Categories` и `Terminal` в группе действия не используются.
- Имена действий в `Actions` и заголовках групп должны совпадать, включая регистр.
- Действия появляются в контекстном меню ярлыка; не дублируй ими основную команду без причины.

## Шаг 5. Иконка

- `Icon` может быть именем иконки из темы (`example-editor`) или абсолютным путём (`/usr/local/share/icons/example-editor.png`).
- Для системной установки клади иконку в тему `hicolor`: `/usr/share/icons/hicolor/scalable/apps/example-editor.svg` или `/usr/local/share/icons/...`; для пользователя — в `~/.local/share/icons/hicolor/...`.
- После добавления иконки обнови кэш темы: `gtk-update-icon-cache ~/.local/share/icons/hicolor` или системный каталог. Не все окружения требуют этого, но без кэша иконка может не найтись.
- Не используй в `Icon` путь к файлу, который может исчезнуть или находится в домашнем каталоге другого пользователя. Для пакетов и системных установок предпочтительно имя из темы.

## Шаг 6. Установка

### Пользовательская установка

```sh
mkdir -p ~/.local/share/applications
install -m 644 example-editor.desktop ~/.local/share/applications/example-editor.desktop
update-desktop-database ~/.local/share/applications
desktop-file-validate ~/.local/share/applications/example-editor.desktop
```

- Права файла — `644`: desktop-файл читается, но не исполняется. Не ставь `755` и не делай его сценарием.
- Не используй `sudo` для установки в домашний каталог пользователя: файл получит владельца root, и окружение пользователя может его не увидеть.
- `update-desktop-database` обновляет кэш MIME-связей; для проверки ярлыка можно запустить `gtk-launch example-editor` или `gio launch ~/.local/share/applications/example-editor.desktop`.

### Системная установка

```sh
sudo install -m 644 example-editor.desktop /usr/local/share/applications/example-editor.desktop
sudo update-desktop-database /usr/local/share/applications
desktop-file-validate /usr/local/share/applications/example-editor.desktop
```

- Системные файлы ставь в `/usr/local/share/applications/` или включай в пакет для `/usr/share/applications/`.
- Для пакетов используй `desktop-file-install --dir=/usr/share/applications --vendor=<vendor> file.desktop`, если инструмент доступен; он проверяет файл и выставляет правильные права.
- Не запускай GUI-приложение от root. Если приложению нужны привилегии, используй `pkexec` или отдельную службу, а не `sudo` в `Exec`.

## Шаг 7. Автозапуск

```ini
# ~/.config/autostart/example-agent.desktop
[Desktop Entry]
Type=Application
Name=Example Agent
Exec=/usr/local/bin/example-agent --background
Icon=example-agent
Terminal=false
X-GNOME-Autostart-enabled=true
```

- Автозапуск срабатывает при входе в графическую сессию; для фоновых служб и задач без GUI предпочитай пользовательский юнит systemd (`systemctl --user`) или системную службу.
- Файл в `~/.config/autostart/` с тем же именем перекрывает `/etc/xdg/autostart/`.
- `Hidden=true` в пользовательском файле отключает автозапуск системного файла с тем же именем; `X-GNOME-Autostart-enabled=false` действует не во всех окружениях.
- Не запускай в автозапуске интерактивные программы и терминалы; не храни секреты в `Exec`.
- Проверь запуск вручную той же командой, что в `Exec`, и посмотри журнал сессии, если ярлык не срабатывает.

## Шаг 8. Проверка и отладка

```sh
desktop-file-validate example-editor.desktop
desktop-file-validate ~/.local/share/applications/example-editor.desktop
update-desktop-database ~/.local/share/applications
gtk-launch example-editor
gio launch ~/.local/share/applications/example-editor.desktop
```

- `desktop-file-validate` проверяет синтаксис, обязательные поля и типичные ошибки. Пакет обычно называется `desktop-file-utils`.
- `gtk-launch` ищет файл по имени без `.desktop` в каталогах приложений; `gio launch` запускает конкретный файл.
- Если ярлык не появился в меню, проверь каталог, права, `NoDisplay`/`Hidden`, `OnlyShowIn`/`NotShowIn` и обнови кэш.
- Если окно не сопоставляется с ярлыком, проверь `StartupWMClass`: на X11 его можно узнать через `xprop WM_CLASS` или `wmctrl -lx`, на Wayland — через свойства окна или документацию окружения.
- Если приложение не запускается, выполни команду из `Exec` вручную с теми же аргументами; проверь `TryExec`, путь, права и переменные окружения сессии.
- Для проверки MIME-связей используй `gio mime text/plain` и `xdg-mime query default text/plain`; не назначай приложение по умолчанию без согласия пользователя.

## Шаг 9. Безопасность

- Desktop-файл выполняется с правами пользователя, который запускает приложение. Не давай ему `setuid`, не запускай от root и не помещай в `Exec` команды, меняющие систему без подтверждения.
- Не используй `sh -c` и подстановку путей из имени файла или URL в `Exec`. Если нужна обёртка, проверяй аргументы и экранируй их внутри сценария.
- Не указывай в `Exec` и `Path` каталоги, доступные для записи другим пользователям: подменённый бинарник или сценарий получит права владельца ярлыка.
- Не полагайся на `NoDisplay` или `Hidden` как на защиту: это только отображение в меню, а не контроль доступа.
- Не открывай чужие desktop-файлы без просмотра: `Exec` может содержать любую команду. Перед установкой проверь `desktop-file-validate` и содержимое файла.
- Не храни секреты в desktop-файле и не передавай их аргументами; для учетных данных используй переменные окружения, `secret-tool` или файл с правами `0600`.
- Для приложений с `MimeType` проверяй, что обработчик валидирует входные файлы и URL; назначение приложения обработчиком по умолчанию меняет поведение всей сессии.
- В многопользовательской системе файлы в `/usr/local/share/applications/` и `/etc/xdg/autostart/` должны быть доступны только для чтения и принадлежать root.

## Шаг 10. Частые ошибки

| Ошибка | Что проверить |
|---|---|
| Ярлык не появляется в меню | Каталог, права `644`, `Hidden`, `NoDisplay`, `OnlyShowIn`, кэш `update-desktop-database` |
| Приложение не запускается | Команда из `Exec` вручную, абсолютный путь, `TryExec`, права, переменные окружения |
| Не передаются файлы | Коды `%f`/`%F`/`%u`/`%U`, кавычки, `MimeType` |
| Окно не связано с ярлыком | `StartupWMClass`, идентификатор приложения, Wayland/X11 |
| Иконка не отображается | Имя в теме, путь, `gtk-update-icon-cache`, размер и формат |
| Ошибка `desktop-file-validate` | Обязательные поля, `;` в концах списков, синтаксис `Exec`, переводы строк |
| Автозапуск не срабатывает | Каталог `~/.config/autostart/`, `Hidden`, права, запуск вручную, журнал сессии |
| Приложение запускается от root | Убери `sudo` из `Exec` и проверь владельца файла |

## Чек-лист

- [ ] Файл лежит в правильном каталоге, права `644`, владелец — пользователь или root для системной установки.
- [ ] Заданы `Type=Application`, `Name`, `Exec`, `Icon`, `Categories`; списки заканчиваются `;`.
- [ ] `Exec` использует абсолютный путь или проверенный `PATH`, корректные коды подстановки и кавычки.
- [ ] Нет секретов в `Exec`, нет `sh -c` с пользовательским вводом и запуска от root.
- [ ] `desktop-file-validate` проходит, `update-desktop-database` выполнен.
- [ ] Ярлык запускается через `gtk-launch` или `gio launch`, окно сопоставляется с `StartupWMClass`.
- [ ] Для автозапуска выбран правильный механизм: desktop-файл для GUI или systemd-юнит для фона.
