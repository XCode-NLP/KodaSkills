#!/usr/bin/env bash
# Диагностика состояния репозитория Git.
# Скрипт только читает данные и не меняет ни файлы, ни историю.

set -u

if ! command -v git >/dev/null 2>&1; then
    echo "Ошибка: Git не установлен или недоступен в PATH." >&2
    exit 1
fi

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "Ошибка: текущий каталог не является рабочим деревом Git." >&2
    exit 1
fi

GIT_DIR=$(git rev-parse --absolute-git-dir 2>/dev/null || echo "")

section() {
    printf '\n== %s ==\n' "$1"
}

section "Репозиторий"
echo "Корень: $(git rev-parse --show-toplevel 2>/dev/null || echo 'не определено')"
echo "Каталог Git: ${GIT_DIR:-не определено}"
echo "Версия Git: $(git --version)"
if [ -n "$GIT_DIR" ] && [ -d "$GIT_DIR" ]; then
    echo "Размер .git: $(du -sh "$GIT_DIR" 2>/dev/null | awk '{print $1}')"
fi

section "Ветка и связь с сервером"
BRANCH=$(git symbolic-ref --quiet --short HEAD 2>/dev/null || echo "")
if [ -z "$BRANCH" ]; then
    echo "HEAD: отделённый (detached) на $(git rev-parse --short HEAD 2>/dev/null || echo '?')"
else
    echo "Ветка: $BRANCH"
fi
UPSTREAM=$(git rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || echo "")
if [ -n "$UPSTREAM" ]; then
    COUNTS=$(git rev-list --left-right --count "HEAD...@{upstream}" 2>/dev/null || echo "? ?")
    AHEAD=$(echo "$COUNTS" | awk '{print $1}')
    BEHIND=$(echo "$COUNTS" | awk '{print $2}')
    echo "Отслеживается: $UPSTREAM (впереди: $AHEAD, позади: $BEHIND)"
else
    echo "Отслеживаемая ветка не настроена"
fi
echo "Удалённые репозитории: $(git remote | tr '\n' ' ')"

section "Незавершённые операции"
FOUND_OPERATION=0
if [ -n "$GIT_DIR" ] && [ -d "$GIT_DIR" ]; then
    for entry in "MERGE_HEAD:слияние" "CHERRY_PICK_HEAD:cherry-pick" "REVERT_HEAD:revert" "BISECT_LOG:bisect" "rebase-merge:перебазирование" "rebase-apply:перебазирование или am"; do
        path=${entry%%:*}
        label=${entry#*:}
        if [ -e "$GIT_DIR/$path" ]; then
            echo "Идёт операция: $label"
            FOUND_OPERATION=1
        fi
    done
fi
if [ "$FOUND_OPERATION" -eq 0 ]; then
    echo "Незавершённых операций не найдено"
fi

section "Рабочая копия"
STATUS=$(git --no-optional-locks status --porcelain=v1 2>/dev/null || true)
if [ -z "$STATUS" ]; then
    echo "Изменений нет"
else
    printf '%s\n' "$STATUS"
    echo "Изменено: $(printf '%s\n' "$STATUS" | grep -cE '^.[MADRC]' || true)"
    echo "Подготовлено: $(printf '%s\n' "$STATUS" | grep -cE '^[MADRC].' || true)"
    echo "Неотслеживаемых: $(printf '%s\n' "$STATUS" | grep -c '^??' || true)"
    echo "Конфликтов: $(printf '%s\n' "$STATUS" | grep -cE '^(DD|AU|UD|UA|DU|AA|UU)' || true)"
fi

section "Последние коммиты"
if git rev-parse --verify HEAD >/dev/null 2>&1; then
    git log --oneline --decorate -5
else
    echo "Коммитов ещё нет"
fi

section "Отложенные изменения"
STASH_COUNT=$(git stash list 2>/dev/null | wc -l | tr -d ' ')
echo "Снимков stash: $STASH_COUNT"
if [ "$STASH_COUNT" -gt 0 ]; then
    git stash list | head -5
fi

section "Настройки и хуки"
echo "user.name: $(git config --get user.name || echo 'не задано')"
echo "user.email: $(git config --get user.email || echo 'не задано')"
echo "Подпись коммитов: $(git config --get commit.gpgsign || echo 'не задана')"
HOOKS_PATH=$(git config --get core.hooksPath || echo "")
echo "Каталог хуков: ${HOOKS_PATH:-$GIT_DIR/hooks}"
if [ -n "$GIT_DIR" ] && [ -d "${HOOKS_PATH:-$GIT_DIR/hooks}" ]; then
    HOOKS=$(ls -1 "${HOOKS_PATH:-$GIT_DIR/hooks}" 2>/dev/null | grep -v '\.sample$' || true)
    if [ -n "$HOOKS" ]; then
        echo "Активные хуки: $(printf '%s\n' "$HOOKS" | tr '\n' ' ')"
    else
        echo "Активных хуков не найдено"
    fi
fi

section "Предупреждения"
if [ -n "$GIT_DIR" ] && [ -e "$GIT_DIR/index.lock" ]; then
    echo "Внимание: существует index.lock — возможно, Git-процесс ещё выполняется"
fi
if [ -n "$BRANCH" ] && [ -z "$UPSTREAM" ] && git remote | grep -q .; then
    echo "Внимание: у ветки не настроена отслеживаемая ветка (push -u)"
fi
echo "Готово. Скрипт ничего не изменил."
