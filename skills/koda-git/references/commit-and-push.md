# Коммит и публикация

## Проверка перед коммитом

```bash
git status --short --branch
git diff
git diff --staged
git diff --check
```

Убедись, что:

- в индекс попали только нужные файлы;
- нет секретов, ключей, дампов и файлов окружения;
- нет отладочного вывода и временных файлов;
- проходят тесты и проверки проекта;
- сообщение соответствует правилам проекта (соглашение о коммитах из навыка `koda-git`).

Быстрый поиск секретов в подготовленных изменениях:

```bash
git diff --staged --name-only
git diff --staged | grep -Ei '(password|secret|token|api[_-]?key|private key)'
```

Если файл уже попал в коммит, см. [переписывание истории](history-rewrite.md).

## Исправление последнего коммита

```bash
git add forgotten-file.txt
git commit --amend --no-edit
git commit --amend -m "fix(api): исправить проверку токена"
```

`--amend` переписывает коммит и меняет его идентификатор. Не используй его для опубликованных коммитов без согласования.
Для нескольких правок к старым коммитам применяй `git commit --fixup=<sha>` и `git rebase -i --autosquash`.

## Пуш отклонён

### Удалённая ветка ушла вперёд

```text
! [rejected] feature/menu -> feature/menu (non-fast-forward)
```

Это значит, что на сервере есть коммиты, которых нет локально:

```bash
git fetch origin
git log --oneline --left-right --graph HEAD...origin/feature/menu
git rebase origin/feature/menu
git push
```

Если в удалённых коммитах чужая работа, перебазируй на них свою ветку. Не переписывай чужие коммиты.
При конфликте разреши его, выполни `git add` и `git rebase --continue`.

### Локальная история переписана

После `amend`, `rebase` или `reset` обычный пуш отклоняется:

```text
! [rejected] feature/menu -> feature/menu (stale info)
```

Для личной ветки допустимо:

```bash
git push --force-with-lease origin feature/menu
```

`--force-with-lease` откажет, если на сервере появились чужие изменения. Никогда не используй `--force` в общие ветки и не отключай защиту через `--no-verify`.

## Защищённые ветки

Основные ветки (`main`, `master`, `release/*`) обычно защищены от прямого пуша.
Работай через отдельную ветку и запрос на слияние; для GitHub используй `gh` или `github-cli`, для GitLab — `glab-cli` или `gitlab-cli`.
Если пуш в защищённую ветку нужен по исключению, согласуй это с владельцем репозитория.

## Хуки

Хуки проекта ставятся через `pre-commit`, `lefthook` или `husky` и обычно подключаются командой из README.
Проверь установку:

```bash
ls .git/hooks
git config --get core.hooksPath
```

Не обходи проверки через `--no-verify` без явной причины.
Если хук падает из-за окружения, исправь окружение, а не отключай проверку.

## Подпись коммитов и тегов

```bash
git config --local commit.gpgsign true
git config --local user.signingkey <ключ>
git commit -m "feat(api): подписать коммит"
git tag -s v1.2.3 -m "Выпуск 1.2.3"
```

Для SSH-подписи укажи `gpg.format ssh` и путь к ключу в `user.signingkey`.
Проверь подпись через `git log --show-signature -1` и `git tag -v v1.2.3`.

## Проверка после публикации

```bash
git status --short --branch
git log --oneline -3
git ls-remote origin refs/heads/feature/menu
```

Убедись, что локальная и удалённая ветки указывают на один коммит, а рабочая копия чистая.
