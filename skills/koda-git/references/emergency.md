# Аварийные ситуации

## `index.lock` уже существует

```text
fatal: Unable to create '.../.git/index.lock': File exists.
```

Сначала проверь, не работает ли Git прямо сейчас:

```bash
ps aux | grep '[g]it'
```

Если процесс действительно идёт, дождись его завершения.
Если процесс завис или завершился аварийно, удали блокировку только с согласия пользователя:

```bash
rm -f "$(git rev-parse --absolute-git-dir)/index.lock"
```

После этого проверь `git status` и `git fsck --full`.

## Повреждение репозитория

```bash
git fsck --full
git fsck --lost-found
```

- Ошибки в объектах (`error: object file ... is empty`, `missing blob`) означают повреждение `.git/objects`.
- Если репозиторий связан с сервером, самый надёжный путь — клонировать его заново и перенести незакоммиченные правки.
- Недостижимые объекты из `lost-found` можно восстановить веткой или через `git show`.
- Не запускай `git gc --prune=now` до завершения восстановления.

## Не хватает места на диске

```bash
du -sh .git
git count-objects -vH
git gc
git lfs prune
```

Большие объекты в истории ищи так:

```bash
git rev-list --objects --all |
  git cat-file --batch-check='%(objecttype) %(objectname) %(objectsize) %(rest)' |
  awk '$1 == "blob" && $3 > 5000000 { print $3, $4 }' |
  sort -rn | head
```

Для удаления больших файлов из истории используй `git filter-repo` (см. [переписывание истории](history-rewrite.md)).
Локальные кэши Git LFS чистятся через `git lfs prune`, а глобальный кэш — командой `git lfs prune --verify-remote` с осторожностью.

## `refusing to merge unrelated histories`

Так бывает при слиянии двух независимых репозиториев. Убедись, что это действительно нужно, и только тогда:

```bash
git merge --allow-unrelated-histories other/main
```

После слияния проверь историю и удали лишние корни, если они не нужны.

## `detected dubious ownership`

Git отказывается работать с каталогом, владелец которого не совпадает с текущим пользователем.
Не отключай защиту глобально. Проверь владельца (`ls -ld <каталог>`) и либо исправь права, либо добавь конкретный путь в доверенные:

```bash
git config --global --add safe.directory /path/to/repo
```

## Ошибки доступа

- `Permission denied (publickey)` — проверь `ssh -T git@github.com` или `ssh -T git@gitlab.com`, ключ в агенте (`ssh-add -l`) и настройки `~/.ssh/config`.
- `Authentication failed` по HTTPS — проверь менеджер учётных данных и срок действия токена.
- `403` или `404` при доступе — проверь права на репозиторий и правильность владельца в URL.
- Никогда не записывай токен в URL репозитория и не выводи его в логи.

## Массовые изменения из-за окончаний строк

Если каждый файл выглядит изменённым после смены настройки `core.autocrlf` или `.gitattributes`:

```bash
git add --renormalize .
git diff --staged --stat
```

Проверь, что изменения действительно только в окончаниях строк, и зафиксируй правила в `.gitattributes`.
Не коммить массовую нормализацию вместе с функциональными правками.

## Переименование только по регистру

На регистронезависимых файловых системах (macOS, Windows) переименование `File.ts` → `file.ts` может не отобразиться:

```bash
git mv File.ts temp.ts
git mv temp.ts file.ts
git status
```

## Подмодули в неисправном состоянии

```bash
git submodule status
git submodule sync --recursive
git submodule update --init --recursive
```

Если подмодуль не нужен, его удаляют из `.gitmodules` и индекса через `git submodule deinit` и `git rm`.
Не удаляй каталог подмодуля вручную, пока не убедишься, что там нет незакоммиченных изменений.

## Git LFS

```bash
git lfs status
git lfs ls-files
git lfs pull
```

Если файлы LFS выглядят как указатели, проверь установку `git lfs install` и доступность сервера LFS.
После переписывания истории с LFS выполни `git lfs migrate` или `git filter-repo` с поддержкой LFS и проверь результат.
