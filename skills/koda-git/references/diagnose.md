# Диагностика состояния репозитория

## Быстрый осмотр

```bash
git status --short --branch
git log --oneline --decorate -5
git reflog --date=relative -10
git stash list
git branch -vv
```

`git status` в начале показывает текущую операцию: `You are currently rebasing`, `You have unmerged paths`, `You are in 'detached HEAD' state` и подобные.
Если вывод неполный, проверь служебные файлы в каталоге Git:

```bash
GIT_DIR=$(git rev-parse --absolute-git-dir)
ls "$GIT_DIR"
```

| Файл или каталог | Что означает |
|------------------|--------------|
| `MERGE_HEAD` | идёт слияние |
| `rebase-merge/`, `rebase-apply/` | идёт перебазирование или `git am` |
| `CHERRY_PICK_HEAD` | идёт `cherry-pick` |
| `REVERT_HEAD` | идёт `revert` |
| `BISECT_LOG` | идёт `bisect` |
| `index.lock` | процесс Git не завершился или работает прямо сейчас |

## Отделённый HEAD

Отделённый (`detached`) HEAD означает, что рабочая копия стоит на коммите, а не на ветке.
Любые новые коммиты в таком состоянии не привязаны к ветке и могут потеряться при переключении.

```bash
git status
git log --oneline -3
git branch --contains HEAD
```

- Если коммиты уже сделаны и нужны — создай ветку: `git switch -c fix/detached-work`.
- Если коммиты не нужны — вернись на ветку: `git switch main`.
- Перед переключением сохрани правки или посмотри, к какой ветке относится текущий коммит.

## Расхождение с сервером

```bash
git fetch --prune
git status --short --branch
git log --oneline --left-right --graph HEAD...@{upstream}
```

В строке статуса `[ahead N, behind M]` означает локальные и удалённые коммиты, которых нет у другой стороны.
Если ветки разошлись, не делай `pull --rebase` вслепую: сначала выясни, что за удалённые коммиты (чужая работа или переписанная история).

## Конфликты

```bash
git diff --name-only --diff-filter=U
git ls-files -u
git show :1:src/menu.py
git show :2:src/menu.py
git show :3:src/menu.py
```

- стадия `:1:` — общий предок;
- стадия `:2:` — текущая сторона (`ours`);
- стадия `:3:` — входящая сторона (`theirs`).

При перебазировании стороны меняются местами: «текущая» сторона — уже перенесённые коммиты.

## Таблица «симптом → причина → раздел»

| Симптом | Вероятная причина | Куда смотреть |
|---------|-------------------|---------------|
| `You have unmerged paths` | конфликт слияния | [восстановление](recovery.md), раздел «Незавершённые операции» |
| `You are in 'detached HEAD' state` | переключение на коммит или тег | [восстановление](recovery.md) |
| `Updates were rejected because the remote contains work` | удалённая ветка ушла вперёд | [коммит и публикация](commit-and-push.md) |
| `Updates were rejected because the tip ... is behind` | локальная история переписана | [коммит и публикация](commit-and-push.md) |
| `fatal: index.lock: File exists` | зависший процесс или сбой | [аварийные ситуации](emergency.md) |
| `fatal: refusing to merge unrelated histories` | два независимых корня истории | [аварийные ситуации](emergency.md) |
| `detected dubious ownership` | владелец каталога не совпадает с пользователем | [аварийные ситуации](emergency.md) |
| исчезли коммиты после `reset --hard` | сброс ветки | [восстановление](recovery.md) |
| в истории оказался пароль или ключ | секрет закоммичен | [переписывание истории](history-rewrite.md) |
| `error: object file ... is empty` или `git fsck` ругается | повреждение объектов | [аварийные ситуации](emergency.md) |

## Что зафиксировать перед исправлением

Сохрани вывод диагностики в заметку или сообщение пользователю:

- ветку и коммит (`git rev-parse HEAD`);
- текущую операцию, если она идёт;
- список изменённых и неотслеживаемых файлов;
- наличие отложенных изменений;
- связь с удалённой веткой.

Эти сведения понадобятся, чтобы проверить результат и при необходимости вернуться назад.
