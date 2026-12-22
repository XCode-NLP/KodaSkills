# Отладка, проверка инструментами, тестирование и CI

## Синтаксис и отладка

```sh
bash -n script.sh          # проверить синтаксис Bash без выполнения
sh -n script.sh            # проверить синтаксис POSIX sh
dash -n script.sh          # проверить в конкретной оболочке
bash --posix -n script.sh  # проверить в режиме POSIX
bash -x script.sh          # трассировка выполняемых команд
bash -x -v script.sh       # трассировка и вывод строк ввода
```

- `set -n` (`noexec`) читает команды, но не выполняет их; это проверка синтаксиса, а не логики. `bash -n` делает то же для файла.
- `set -x` печатает раскрытые команды в stderr; `set +x` отключает трассировку. `set -v` печатает строки ввода до раскрытия.
- В Bash можно задать формат приглашения трассировки:

```bash
PS4='+ ${BASH_SOURCE[0]}:${LINENO}:${FUNCNAME[0]:-main}: '
set -x
```

- `BASH_XTRACEFD=3` (Bash 4.1+) направляет трассировку в отдельный дескриптор: `exec 3>trace.log; BASH_XTRACEFD=3; set -x`. Так трассировка не смешивается с данными в stdout и stderr.
- Ловушки для отладки:

```bash
trap 'printf "DEBUG %s:%s %s\n" "${BASH_SOURCE[0]}" "$LINENO" "$BASH_COMMAND" >&2' DEBUG
trap 'printf "ERROR line %s: %s (status %s)\n" "$LINENO" "$BASH_COMMAND" "$?" >&2' ERR
```

`DEBUG`-ловушка выполняется перед каждой простой командой; для наследования функциями и подстановками включи `set -T` (`functrace`). `ERR`-ловушка с `set -E` (`errtrace`) наследуется функциями и подстановками. Не оставляй `set -x` и отладочные ловушки в рабочем сценарии: они замедляют работу и раскрывают секреты.

- `set -x` в ловушке удобно для точечной отладки (например, `trap 'set -x' ERR` или `trap 'set -x' DEBUG`), но помни, что `ERR` при `set -e` завершает сценарий, а `DEBUG` включает трассировку для всех последующих команд. Для локальной отладки чаще достаточно `set -x`/`set +x` вокруг подозрительного блока.
- Полезные команды диагностики: `declare -p var` (Bash), `type -a cmd`, `command -v cmd`, `printf '%q\n' "$value"` (Bash, показывает экранирование), `printf '%s' "$value" | od -c` (невидимые символы), `set -o` (опции оболочки), `shopt` (опции Bash), `caller` и `FUNCNAME` (Bash), `time` для замера.
- Для проверки невидимых символов и переводов строк используй `od -c` или `file`; не полагайся на `cat -A`, который есть не во всех системах.

## ShellCheck

```sh
shellcheck script.sh
shellcheck -s sh script.sh
shellcheck -s bash script.sh
shellcheck -S warning script.sh
shellcheck -f gcc script.sh
shellcheck -f json1 script.sh
```

- `shellcheck` определяет оболочку по шебангу, расширению или директиве `# shellcheck shell=...`. Флаг `-s sh|bash|dash|ksh|busybox` задаёт диалект явно; `-s sh` включает проверки переносимости POSIX.
- `-S` задаёт минимальную важность (`error`, `warning`, `info`, `style`), `-e` исключает коды, `-i` включает только указанные коды, `-o` включает необязательные проверки (`--list-optional` покажет список), `-x` разрешает переход по `source`, `-a` проверяет подключаемые файлы, `--norc` и `--rcfile` управляют конфигурацией.
- Форматы вывода: `tty` (по умолчанию), `gcc`, `checkstyle`, `json1`, `json`, `diff`, `quiet`. `-f diff` выдаёт дифф с автоисправлениями; применяй его только после просмотра и запроса на изменение файлов.
- Коды возврата: `0` — проблем нет, `1` — найдены проблемы, `2` — файл не обработан, `3` — неверный синтаксис вызова, `4` — неверные опции/формат. В CI достаточно запустить `shellcheck` и смотреть на код возврата.
- Директивы в файле:

```sh
# shellcheck shell=bash
# shellcheck disable=SC2034
# Переменная используется через eval в другом файле.
```

Директива перед первой командой действует на весь файл, иначе — на следующую команду или блок. Отключай конкретные коды с объяснением причины, не используй `disable=all` без необходимости; диапазон задаётся как `disable=SC3000-SC4000`.
- Конфигурация: `.shellcheckrc` в каталоге сценария или выше, `shellcheckrc` без точки, глобальный `~/.shellcheckrc` или `$XDG_CONFIG_HOME/shellcheckrc`; ключи `shell=`, `disable=`, `enable=`, `source-path=SCRIPTDIR`, `external-sources=true`. Переменная `SHELLCHECK_OPTS` добавляет флаги по умолчанию. Учитывай существующий `.shellcheckrc` и `.editorconfig` проекта.
- Частые коды: SC2086 (не взято в кавычки), SC2046 (не взята в кавычки подстановка команды), SC2155 (объявление и присваивание в одной строке маскируют статус), SC2181 (проверка `$?` вместо прямого `if`), SC2006 (обратные кавычки), SC2034 (неиспользуемая переменная), SC2164 (`cd` без проверки), SC2044 (цикл по выводу `find`), SC2015 (`A && B || C`), SC2059 (переменная в формате `printf`), SC2154 (переменная не присвоена).
- Для подробного сценария линтинга и форматирования используй навык `bash-linting`; здесь приведены только ключевые флаги и интеграция.

## shfmt

```sh
shfmt -d script.sh      # показать различия форматирования
shfmt -l .              # перечислить файлы, которые будут изменены
shfmt -w script.sh      # записать форматирование (только по запросу)
shfmt -i 4 -ci -d .     # 4 пробела, отступ для case
shfmt -p -d script.sh   # POSIX-диалект
shfmt -f .              # найти файлы сценариев
```

- По умолчанию `shfmt` использует табуляцию и ищет файлы по расширениям и шебангам. Настройки `.editorconfig` (`indent_style`, `indent_size`, `language_dialect`, `binary_next_line`, `case_indent`, `space_redirects`, `ignore`) применяются автоматически; если передан любой флаг парсера или принтера, форматирование из EditorConfig не используется (см. `shfmt(1)`).
- `-ln bash|posix|mksh|bats|zsh` задаёт диалект, `-p` — сокращение для POSIX, `-s` упрощает код, `-bn` переносит бинарные операторы, `-ci` делает отступ в `case`, `-sr` ставит пробел после перенаправления, `--apply-ignore` учитывает правила `ignore` из EditorConfig, `--detect` управляет поиском файлов, `--filename` задаёт имя для stdin.
- `shfmt -f=0 .` печатает пути через NUL — удобно для `xargs -0`. `shfmt -d` возвращает ненулевой статус, если файлы нужно переформатировать; в CI не используй `-w`.
- `shfmt` разбирает синтаксис строже `bash -n` в ряде случаев (например, ловит некорректные арифметические выражения и требует корректный UTF-8); его можно использовать как дополнительную проверку синтаксиса.
- В репозиториях с `.editorconfig` и отступом в 4 пробела либо настрой `.editorconfig`, либо передавай `-i 4`, чтобы не менять стиль проекта.

## checkbashisms

```sh
checkbashisms script.sh
checkbashisms -p script.sh
checkbashisms -l script.sh
```

- `checkbashisms` ищет конструкции, не входящие в POSIX, в сценариях с `#!/bin/sh`; входит в `devscripts` (Debian) и может отсутствовать. `-p` проверяет и то, что разрешает Debian Policy, но не POSIX, `-f` проверяет даже файл с bash-шебангом, `-l` выдаёт формат для редактора, `-e` останавливается на первой находке.
- Код возврата `0` — чисто, `1` — найдены возможные bash-измы, `2` — файл не обработан, `4` — bash-измов нет в bash-сценарии (см. `man checkbashisms`). Это эвристика: подтверждай находки запуском под `dash`/`ash` и `shellcheck -s sh`.

## Тестирование

### bats-core

```bash
#!/usr/bin/env bats

setup() {
    tmpdir=$(mktemp -d)
}

teardown() {
    rm -rf -- "$tmpdir"
}

@test "приветствие с аргументом" {
    run "$BATS_TEST_DIRNAME/../hello.sh" "мир"
    [ "$status" -eq 0 ]
    [ "$output" = "Привет, мир!" ]
}
```

- bats-core требует Bash 3.2+ и выдаёт результаты в TAP; файл теста — сценарий Bash с шебангом `#!/usr/bin/env bats`. Запуск: `bats test/` или `bats --tap test/`.
- `@test` описывает тест; `run cmd` запускает команду, сохраняя `$status`, `$output` и `$lines`. `setup`/`teardown` выполняются до и после каждого теста, `setup_file`/`teardown_file` — на файл; `load helper` подключает вспомогательный файл. `BATS_TEST_DIRNAME` — каталог тестового файла.
- Внутри теста действует `set -e`, поэтому каждая строка должна завершаться успешно; проверяй ожидаемые ошибки через `run` и явные сравнения.
- Документация: <https://bats-core.readthedocs.io/>.

### shellspec

```sh
Describe 'hello.sh'
    It 'печатает приветствие'
        When run script ./hello.sh "мир"
        The output should eq "Привет, мир!"
        The status should be success
    End
End
```

- ShellSpec — инструмент для тестирования в стиле BDD, работает с dash, bash, ksh, zsh и POSIX-оболочками; поддерживает `Describe`, `It`, `When call`, `The output should eq`, `Include`, `Data`, `Mock`, `Parameters`, хуки `Before`/`After`, покрытие через `kcov` и параллельный запуск.
- Запуск: `shellspec`; выбор оболочки — `-s`/`--shell` (по умолчанию используется `/bin/sh`), настройки проекта — в `.shellspec`. Сверяй доступные опции в документации: <https://shellspec.info/>.
- Для POSIX-сценария прогоняй спецификации под `dash` и `ash`, если они доступны; для Bash — под нужной версией.

### Батареи примеров без отдельного инструмента

```sh
#!/bin/sh
set -eu

fail=0

check() {
    name=$1
    expected_status=$2
    expected_output=$3
    shift 3
    if output=$( "$@" 2>&1 ); then
        status=0
    else
        status=$?
    fi
    if [ "$status" -ne "$expected_status" ] || [ "$output" != "$expected_output" ]; then
        printf 'FAIL: %s\n  status: %s (expected %s)\n  output: %s\n  expected: %s\n' \
            "$name" "$status" "$expected_status" "$output" "$expected_output" >&2
        fail=1
    fi
}

check 'no args' 2 'Usage: ...' ./script.sh
check 'bad option' 2 '' ./script.sh -z

[ "$fail" -eq 0 ]
```

- В примере ожидаемые строки — заглушки, замени их на фактический вывод сценария. Проверяй код возврата, stdout и stderr отдельно, если это важно; `2>&1` в примере объединяет потоки для краткости. Для раздельного захвата используй временные файлы.
- Обязательно тестируй имена с пробелами, ведущим дефисом, пустые значения, отсутствие завершающего перевода строки, неверные аргументы и прерывание сигналом. Проверяй, что временные файлы удаляются после ошибки.
- В тестах изолируй окружение: временный каталог через `mktemp -d`, подмена `PATH`, `HOME`, `TMPDIR`; не запускай тесты, которые меняют реальные файлы пользователя.

## CI и хуки

```yaml
name: shell

on:
  push:
  pull_request:

jobs:
  shell:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Проверка сценариев
        run: |
          set -eu
          shellcheck --version
          shfmt --version
          shfmt -d .
          shfmt -f=0 . | xargs -0 -r shellcheck
          sh -n path/to/posix-script.sh
          bash -n path/to/bash-script.sh
```

- Установи `shellcheck` и `shfmt` в шаг CI или образ. Версии `actions/checkout`, `shellcheck` и `shfmt` сверяй с их выпусками и политикой проекта; для воспроизводимости закрепляй версии инструментов, а не используй `@latest`. В выводе CI показывай `shellcheck --version` и `shfmt --version`.
- В CI запускай проверки без записи: `shfmt -d`, `shellcheck`, `bash -n`/`sh -n`, `checkbashisms` для POSIX-сценариев. Автоисправления (`shfmt -w`, `shellcheck -f diff`) в CI не применяй.
- Для POSIX-сценариев добавь в матрицу `shellcheck -s sh`, `checkbashisms` и запуск под `dash`/`busybox ash`; для Bash — нужные версии Bash и `shellcheck -s bash`. Тесты `shellspec` можно запускать с `-s dash` и `-s bash`, `bats` — для Bash-сценариев.
- В GitLab CI аналогично задай `script:` с теми же командами и образом, в котором есть нужные оболочки и инструменты; версию образа закрепи по политике проекта.

Пример локального хука (не перезаписывай существующий `.git/hooks/pre-commit`, используй настроенную в проекте систему хуков):

```sh
#!/bin/sh
set -eu

git diff --cached --name-only --diff-filter=ACM -z -- '*.sh' '*.bash' |
    xargs -0 -r shellcheck
git diff --cached --name-only --diff-filter=ACM -z -- '*.sh' '*.bash' |
    xargs -0 -r shfmt -d
```

- Для `pre-commit` подойдут готовые хуки `shellcheck-precommit` и `pre-commit-shfmt`; версию `rev` закрепляй по их выпускам. Не запускай в хуке тяжёлые проверки всего репозитория: проверяй только изменённые файлы.
- Хук должен завершаться с ненулевым кодом при находках, но не менять файлы автоматически без явного действия разработчика.
