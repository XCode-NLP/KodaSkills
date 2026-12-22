# Восстановление работы в Git

## Незавершённые операции

Определи операцию через `git status` и продолжи или отмени её:

| Операция | Продолжить | Отменить |
|----------|------------|----------|
| слияние | `git merge --continue` | `git merge --abort` |
| перебазирование | `git rebase --continue` | `git rebase --abort` |
| `cherry-pick` | `git cherry-pick --continue` | `git cherry-pick --abort` |
| `revert` | `git revert --continue` | `git revert --abort` |
| `am` | `git am --continue` | `git am --abort` |
| `bisect` | `git bisect good` / `bad` | `git bisect reset` |

Перед продолжением разреши конфликты, подготовь файлы через `git add` и проверь `git diff --cached`.
Не используй `--skip` только потому, что возник конфликт.

## Отдельный коммит в отделённом HEAD

Если в состоянии `detached HEAD` сделаны нужные коммиты:

```bash
git log --oneline -3
git switch -c fix/detached-work
git switch main
```

Новая ветка сохранит коммиты. Если коммиты уже потеряны, найди их через `reflog`.

## Потерянные коммиты и ветки

Журнал ссылок хранит перемещения `HEAD` и веток:

```bash
git reflog --date=relative
git reflog show feature/menu
git show --stat <sha>
git branch recovered-menu <sha>
git log -1 recovered-menu
```

1. Найди подходящую запись в `reflog` (например, `HEAD@{3}` или коммит перед `reset`).
2. Проверь его через `git show --stat <sha>`.
3. Создай ветку на этом коммите, а не сбрасывай текущую.
4. Сравни результат с ожидаемым и запусти тесты.

Если записи в `reflog` нет, поищи недостижимые объекты:

```bash
git fsck --unreachable --no-reflogs
git fsck --lost-found
```

Найденные коммиты проверяй через `git show <sha>` и восстанавливай веткой.
`reflog` локален и со временем очищается (`gc.reflogExpire`), поэтому восстанавливай как можно раньше.

## Потерянные отложенные изменения

```bash
git fsck --unreachable --no-reflogs | grep commit
git stash list
git show <sha>
```

Если снимок `stash` был удалён, но его коммит ещё не собран сборщиком мусора, его можно восстановить через `git stash apply <sha>` или создать ветку.
Не запускай `git gc --prune=now` до завершения восстановления: это удалит недостижимые объекты.

## Отмена последнего коммита

```bash
git reset --soft HEAD~1
```

Коммит исчезает, изменения остаются в индексе. Если коммит уже был отправлен, используй `git revert <sha>` — он безопасен для общей истории.
После `reset` или `amend` опубликованный коммит восстанавливается через `reflog`, а отправка — через `git push --force-with-lease`.

## Восстановление файла

```bash
git restore --source=HEAD~1 -- src/menu.py
git show <sha>:src/menu.py > /tmp/menu.py
git log --follow -- src/menu.py
```

Если файл переименован или удалён, `git log --follow` и `git log --diff-filter=D -- src/menu.py` помогут найти последнюю версию.

## Отмена слияния или перебазирования

- До завершения операции — `--abort` соответствующей команды.
- После слияния в общей ветке — `git revert -m 1 <sha-merge-commit>`.
- После перебазирования личной ветки — вернуться на исходный коммит через `git reset --hard <sha>` из `reflog` (только с резервной веткой и согласием).

## Удалённая ветка

Если ветка удалена локально или на сервере, но коммит известен:

```bash
git branch restored-branch <sha>
git push -u origin restored-branch
```

Для удалённой ветки на сервере коммит можно найти в `git reflog show origin/<ветка>` локально или через интерфейс платформы (журнал событий, закрытые запросы на слияние).

## Проверка восстановления

После любых действий сверь:

```bash
git status --short --branch
git log --oneline --graph --decorate -10
git diff --stat backup/before-fix HEAD
```

Убедись, что восстановленные данные совпадают с ожидаемыми, а лишние ссылки и резервные ветки не мешают работе.
