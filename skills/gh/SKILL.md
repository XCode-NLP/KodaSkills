---
name: gh
description: "Используй для повседневных операций через gh: создание закрытого репозитория GitHub, клонирование, создание форка, задач, запросов на слияние и выпусков. Для подробной проверки кода в PR используй github-cli."
license: MIT-0
compatibility: "Нужен GitHub CLI (gh)."
metadata:
  author: trumppo
  source: https://clawhub.ai/trumppo/gh
  tags: [github, gh, cli, релизы]
---

# Управление GitHub через gh

Проверь учётную запись и владельца. Подставь нужный `OWNER/NAME` вместо примера. Если авторизации нет, попроси пользователя выполнить вход самостоятельно. Не выводи токены.

```bash
gh auth status
gh repo view OWNER/NAME --json nameWithOwner,url,defaultBranchRef
```

## Репозитории

Перед созданием убедись, что репозитория ещё нет. Не принимай ошибку доступа за отсутствие. По умолчанию выбирай закрытый доступ. Выполняй только одну подходящую команду:

```bash
gh repo create OWNER/NAME --private --description "Описание проекта"
gh repo clone OWNER/NAME
gh repo fork OWNER/NAME --clone
```

Для публикации локального проекта сначала проверь `git remote -v` и состав коммитов. Только по явному запросу на отправку кода добавь к созданию `--source . --remote origin --push`.

## Задачи и запросы на слияние

Сначала проверь, нет ли уже такой задачи или открытого запроса из той же ветки. Укажи проект явно. Числа и ветки в примерах замени фактическими.

```bash
gh issue list --repo OWNER/NAME --limit 20
gh issue create --repo OWNER/NAME --title "Заголовок" --body "Шаги воспроизведения"
gh issue comment 42 --repo OWNER/NAME --body "Исправлено в #55"
gh pr list --repo OWNER/NAME --limit 20
gh pr create --repo OWNER/NAME --base main --head feature --title "Заголовок" --body "Изменения и проверки"
gh pr view 55 --repo OWNER/NAME --json url,state,headRefOid,reviewDecision
gh pr checks 55 --repo OWNER/NAME
```

Если пользователь попросил открыть страницу, используй `gh pr view 55 --repo OWNER/NAME --web`. Сливай только по явной просьбе после проверки статуса и согласования способа. Например, для слияния с отдельным коммитом: `gh pr merge 55 --repo OWNER/NAME --merge --match-head-commit SHA`.

## Выпуск

Проверь версию и существование метки. Не публикуй выпуск повторно.

```bash
gh release view v1.2.3 --repo OWNER/NAME
gh release create v1.2.3 --repo OWNER/NAME --verify-tag --title "v1.2.3" --notes "Описание выпуска"
```

Верни ссылки на созданные объекты. Перед удалением или принудительной отправкой отдельно согласуй владельца, проект и последствия.
