# PostgreSQL: настройка подключений

Перевод и адаптация Koda по [материалам sanjay3290](https://github.com/sanjay3290/ai-skills/tree/main/skills/postgres), [Apache-2.0](LICENSE.md).

1. Проверь наличие Python 3.8 или новее. В отдельном виртуальном окружении установи зависимости из [requirements.txt](requirements.txt): `python3 -m pip install -r requirements.txt`.
2. Возьми за основу [connections.example.json](connections.example.json). Предложи пользователю сохранить личную копию вне проекта в `~/.config/claude/postgres-connections.json` и ограничить доступ командой `chmod 600 ~/.config/claude/postgres-connections.json` до ввода паролей.
3. Для каждого подключения укажи уникальное `name`, назначение в `description`, адрес `host`, имя базы `database`, роль `user` только для чтения и `password`. Пароль пользователь вводит локально, не в чате.
4. Если не заданы `port` и `sslmode`, применяются `5432` и `prefer`. Допустимы `disable`, `allow`, `prefer`, `require`, `verify-ca`, `verify-full`. Для удалённой базы предпочитай `verify-full` с доверенным корневым сертификатом.

## Проверка

Выполни команды из каталога установленного навыка, подставив имя нужного подключения:

```bash
python3 scripts/query.py --list
python3 scripts/query.py --db staging --tables
python3 scripts/query.py --db staging --schema
python3 scripts/query.py --db staging --query 'SHOW transaction_read_only'
```

Ожидаемое значение — `on`. Скрипт отводит 10 секунд на подключение и 30 секунд на запрос. Он проверяет начало единственной инструкции и выводит до 10 000 строк. Не полагайся на эти ограничения вместо прав доступа и явного `LIMIT`.

Подробнее: [выбор базы и запросы](SKILL.md).
