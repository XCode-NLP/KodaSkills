# Основы Git

## Первый запуск и настройка

Проверь версию и выясни, где лежат настройки:

```bash
git --version
git config --list --show-origin
```

Уровни настроек: `--system` (вся машина), `--global` (пользователь), `--local` (текущий репозиторий).
Для личных данных используй `--global`, для проектных — `--local`.

```bash
git config --global user.name "Имя Фамилия"
git config --global user.email "user@example.com"
git config --global init.defaultBranch main
git config --global core.editor "code --wait"
git config --global pull.ff only
git config --global fetch.prune true
git config --global rebase.autoStash true
```

Полезные параметры:

- `core.autocrlf` — в Windows `input` для единых окончаний строк, в Linux и macOS обычно не задают;
- `commit.gpgsign` и `user.signingkey` — подпись коммитов;
- `credential.helper` — хранение учётных данных; не записывай пароли и токены в URL репозитория;
- `merge.conflictStyle zdiff3` — более наглядные маркеры конфликтов;
- `diff.colorMoved` — подсветка перемещённых строк.

## Создание и клонирование

```bash
git init
git clone https://example.com/owner/repo.git
git clone --depth 1 https://example.com/owner/repo.git
```

`--depth 1` создаёт неполную историю: она подходит для сборки, но не для `bisect`, `blame` и релизов.
Не клонируй репозиторий в уже существующий каталог с файлами без явного согласия.

## `.gitignore`

Правила действуют для каталога с файлом и его подкаталогов.
Порядок важен: более поздние правила перекрывают ранние, отрицание задаётся `!`.

```gitignore
# Зависимости и сборка
node_modules/
dist/
build/
vendor/

# Локальное окружение
.env
.env.*
!.env.example

# Артефакты и логи
*.log
coverage/
.DS_Store
```

Особенности:

- шаблон без `/` в начале действует на любом уровне вложенности;
- шаблон с `/` в конце игнорирует только каталоги;
- `**/tmp/` — любой уровень вложенности;
- `!.env.example` вернёт исключение из игнора.

Уже отслеживаемый файл правила игнора не затрагивают:

```bash
git rm --cached .env
git rm -r --cached node_modules
```

Личные исключения, не попадающие в репозиторий, храни в `.git/info/exclude` или в глобальном файле `core.excludesFile`.
Перед первым пушем проверь, что в индекс не попали секреты:

```bash
git ls-files | grep -Ei '(^|/)(\.env|id_rsa|.*\.pem|.*\.key)$'
```

## `.gitattributes`

Файл фиксирует поведение Git для типов файлов:

```gitattributes
* text=auto eol=lf
*.bat text eol=crlf
*.sh text eol=lf
*.png binary
*.pdf binary
docs/** linguist-documentation
dist/** linguist-generated=true
```

- `text=auto` нормализует окончания строк по индексу;
- `binary` отключает слияние и дифф для файлов;
- `linguist-generated` исключает сгенерированный код из статистики на GitHub;
- `export-ignore` исключает файл из архива `git archive`.

## Состояние, различия и история

```bash
git status --short --branch
git diff
git diff --staged
git diff --stat
git diff --check
```

В коротком статусе первый столбец — индекс, второй — рабочая копия.
`??` означает неотслеживаемый файл, `UU` — неразрешённый конфликт.
`git diff --check` показывает пробельные ошибки и конфликтные маркеры.

```bash
git log --oneline --graph --decorate -20
git log --stat -5
git log -S 'oldName' --oneline
git log -G 'menu.*open' --oneline
git log --follow -- src/menu.py
git show <sha>
git blame -w -L 50,70 -- src/menu.py
```

`-S` ищет изменение числа вхождений строки, `-G` — подходящие строки в диффе.
`--follow` отслеживает переименования файла.

## Подготовка и создание коммита

```bash
git add src/menu.py tests/test_menu.py
git add -p src/menu.py
git add -N new-file.txt
git commit -m "feat(menu): добавить фильтр по категории"
```

- `git add -p` позволяет разбить правки на части и не тащить лишнее в коммит;
- `git add -N` регистрирует намерение добавить файл, чтобы он попал в `git diff`;
- не используй `git add -A` или `git add .` вслепую в грязной рабочей копии;
- несколько абзацев сообщения задаются повторным `-m`.

`git commit --amend` меняет последний коммит и допустим только для ещё не опубликованных изменений.
После `--amend` отправка требует `--force-with-lease`.

## Полезные команды

```bash
git switch -c feature/menu-filter
git switch -
git branch -vv
git restore src/menu.py
git restore --staged src/menu.py
git stash push -m "Правки меню" -- src/menu.py
git stash list
git stash show -p 'stash@{0}'
git stash apply 'stash@{0}'
```

Подробности об отмене и сохранении правок — в [безопасной отмене](safety.md), о ветках и публикации — в [ветках и удалённом репозитории](branching.md).
