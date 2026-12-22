---
name: glab-cli
description: "Используй glab для управления конвейерами GitLab, чтения журналов заданий, проверки .gitlab-ci.yml, работы с задачами, выпусками и запросами на слияние на gitlab.com или собственном сервере. Для проверки кода в MR используй gitlab-cli."
license: MIT-0
compatibility: "Нужен GitLab CLI (glab)."
metadata:
  author: portavion
  source: https://clawhub.ai/portavion/glab-cli
  tags: [gitlab, glab, cli, ci-cd]
---

# GitLab через glab

Определи сервер и полный путь проекта, включая подгруппы. Проверь авторизацию на выбранном сервере. Не отправляй запросы на другой сервер без подтверждения. В примерах замени значения переменных и номера объектов.

```bash
HOST=gitlab.com
REPO="$HOST/group/subgroup/project"
glab auth status --hostname "$HOST"
```

## Конвейеры и задания

В отличие от `gh run`, здесь используй `glab ci`. Сверь ветку и коммит, затем найди первое упавшее задание. Не путай идентификаторы конвейера и задания.

```bash
glab ci list --repo "$REPO"
glab ci status --repo "$REPO"
glab ci trace 224356863 --repo "$REPO"
glab ci trace lint --repo "$REPO"
glab ci lint --repo "$REPO"
```

`glab ci view` открывает интерактивный просмотр. В неинтерактивной среде указывай номер задания. Для повтора конкретного задания после согласования используй `glab ci retry 224356863 --repo "$REPO"`. Перед повтором развёртывания проверь возможные побочные эффекты. Не публикуй секреты из журналов.

## Запросы на слияние

В GitLab вместо `gh pr` используй `glab mr`. Перед переключением ветки проверь локальные изменения. Создание, одобрение и слияние — отдельные действия, выполняй только запрошенное.

```bash
glab mr list --repo "$REPO"
glab mr view 55 --repo "$REPO"
glab mr diff 55 --repo "$REPO"
glab mr checkout 55 --repo "$REPO"
glab mr create --fill --target-branch main --repo "$REPO"
glab mr approve 55 --repo "$REPO"
glab mr merge 55 --repo "$REPO"
```

## Задачи и выпуски

```bash
glab issue list --repo "$REPO"
glab issue view 42 --repo "$REPO"
glab issue create --repo "$REPO" --title "Ошибка сборки" --description "Шаги воспроизведения" --label bug
glab issue note 42 --repo "$REPO" -m "Исправление в !55"
glab release list --repo "$REPO"
glab release view v1.2.3 --repo "$REPO"
```

## Дополнительные запросы

Для вложенных групп замени каждый `/` в пути проекта на `%2F` или укажи числовой идентификатор. Для списков запрашивай все страницы. Например, чтобы получить задания определённого конвейера:

```bash
glab api --hostname "$HOST" --paginate 'projects/group%2Fsubgroup%2Fproject/pipelines/123/jobs' | jq '.[] | {id, name, status, web_url}'
```

Верни ссылку на нужный объект, его состояние и проверенную причину ошибки, если её удалось установить.
