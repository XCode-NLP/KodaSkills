# Сервер MCP на Python с FastMCP

В [официальном Python SDK](https://raw.githubusercontent.com/modelcontextprotocol/python-sdk/main/README.md) класс `FastMCP` строит схему аргументов по сигнатуре функции, а описание берёт из строки документации.
Регистрация выполняется декоратором `@mcp.tool`. Здесь используется `mcp.server.fastmcp` из пакета `mcp` ветки 1.x, а не одноимённый самостоятельный пакет.
Прежде чем переносить примеры, проверьте версии зависимостей и [общие рекомендации](./mcp_best_practices.md).

## Имена и организация модуля

Для сервера подходит имя вида `{service}_mcp`, например `github_mcp`, `jira_mcp`, `stripe_mcp`.
В названии инструмента после сервиса идут действие и объект: `slack_send_message`, `github_create_issue`, `asana_list_tasks`.
Так клиент отличит одноимённые операции разных серверов.

Для небольшого сервера хватит одного файла. Сначала идут импорты стандартной библиотеки, затем сторонних пакетов и локальных модулей, константы `UPPER_CASE`, модели, общие функции, регистрация инструментов и точка входа.
По мере роста проекта клиент, проверку прав, фильтрацию, пагинацию, обработку исключений и форматирование стоит вынести в отдельные модули.

## Проверка аргументов в Pydantic v2

Вместо вложенного `Config` используется `model_config`, вместо `validator` — `field_validator`, вместо `.dict()` — `.model_dump()`.
Задайте типы параметров и возвращаемых значений, ограничения и пояснения в `Field`. Для изменяемых значений по умолчанию подходит `default_factory`.
Проверки, уже выраженные в схеме, не нужно повторять вручную в обработчике.

```python
from pydantic import BaseModel, ConfigDict, Field, field_validator


class ServiceToolInput(BaseModel):
    """Обязательный идентификатор, необязательное число и метки."""

    model_config = ConfigDict(
        str_strip_whitespace=True,
        validate_assignment=True,
        extra="forbid",
    )
    param1: str = Field(min_length=1, max_length=100, description="Например, user123 или project-abc")
    param2: int | None = Field(default=None, ge=0, le=1000, description="Порог отбора")
    tags: list[str] = Field(default_factory=list, max_length=10, description="До десяти меток")


class CreateUserInput(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra="forbid")
    name: str = Field(min_length=1, max_length=100, description="Полное имя")
    email: str = Field(pattern=r"^[\w.\-]+@[\w.\-]+\.\w+$", description="Адрес почты")
    age: int = Field(ge=0, le=150, description="Возраст в полных годах")

    @field_validator("email")
    @classmethod
    def validate_email(cls, v: str) -> str:
        # Пример для сервиса, в котором регистр адреса незначим
        return v.lower()
```

Шаблон адреса здесь упрощён. Для полноценной проверки формата можно использовать `EmailStr` с соответствующей зависимостью.
`int | None` разрешает явный `null`, а `default=None` позволяет не передавать поле вовсе. Для размера страницы обычно нужен именно `int` с числовым значением по умолчанию.

## Полный пример поиска пользователей

Пример рассчитан на Python 3.11+, Pydantic v2 и версию SDK 1.x с поддержкой `CallToolResult` в FastMCP.
В отдельном виртуальном окружении установите зависимости:

```bash
python -m pip install 'mcp>=1.20,<2' 'pydantic>=2,<3' httpx
```

Сервис Example условный. Для проверки используйте тестовый сервер или замените `API_BASE_URL` и способ аутентификации на соответствующие вашему сервису.
Предполагается, что `GET users/search` принимает `q`, `limit`, `offset` и возвращает `total` и массив `users` в устойчивом порядке.
Ключ `EXAMPLE_API_KEY` задаётся через окружение, а не аргументами инструмента.

```python
#!/usr/bin/env python3
"""Поиск пользователей Example через MCP."""

import json
import os
from enum import Enum

import httpx
from mcp import types
from mcp.server.fastmcp import FastMCP
from pydantic import BaseModel, ConfigDict, Field, ValidationError

API_BASE_URL = "https://api.example.com/v1/"
CHARACTER_LIMIT = 25000
mcp = FastMCP("example_mcp")


class ResponseFormat(str, Enum):
    MARKDOWN = "markdown"
    JSON = "json"


class ListInput(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True, validate_assignment=True)
    limit: int = Field(default=20, ge=1, le=100, description="Максимальный размер страницы")
    offset: int = Field(default=0, ge=0, description="Число пропускаемых записей")


class UserSearchInput(ListInput):
    query: str = Field(min_length=2, max_length=200, description="Имя, почта или команда: john, team:marketing")
    response_format: ResponseFormat = Field(
        default=ResponseFormat.MARKDOWN, description="markdown для чтения или json для обработки"
    )


class User(BaseModel):
    id: str
    name: str
    email: str
    team: str | None = None
    active: bool


class SearchResult(BaseModel):
    total: int = Field(ge=0)
    users: list[User]


async def _make_api_request(endpoint: str, params: dict[str, str | int]) -> object:
    """Адрес операции задаёт сервер, а не вызывающая модель."""
    headers = {"Authorization": f"Bearer {os.environ['EXAMPLE_API_KEY']}"}
    async with httpx.AsyncClient(base_url=API_BASE_URL, headers=headers, timeout=30.0) as client:
        response = await client.get(endpoint, params=params)
        response.raise_for_status()
        return response.json()


def _handle_api_error(error: httpx.HTTPError) -> str:
    if isinstance(error, httpx.HTTPStatusError):
        status = error.response.status_code
        return {
            401: "Проверьте учётные данные сервиса.",
            403: "Нет разрешения на просмотр пользователей.",
            404: "Ресурс не найден. Проверьте адрес и идентификатор.",
            429: "Квота исчерпана. Подождите перед повторным запросом.",
        }.get(status, f"Сервис вернул код {status}. Проверьте доступность операции.")
    if isinstance(error, httpx.TimeoutException):
        return "Время ожидания истекло. Повторите поиск позже."
    return "Не удалось подключиться к сервису. Проверьте соединение."


def _reply(text: str, *, error: bool = False) -> types.CallToolResult:
    return types.CallToolResult(content=[types.TextContent(type="text", text=text)], isError=error)


def _format_results(data: SearchResult, params: UserSearchInput) -> types.CallToolResult:
    total, offset = data.total, params.offset
    count = min(params.limit, len(data.users))
    while True:
        users = data.users[:count]
        end = offset + count
        more = end < total
        if not count and more:
            return _reply("Получена пустая промежуточная страница. Начните с offset=0.", error=True)
        truncated = count < len(data.users)
        notice = "Выдача сокращена. Уточните фильтр или запросите следующую страницу."
        if params.response_format == ResponseFormat.JSON:
            page: dict[str, object] = {
                "total": total, "count": count, "offset": offset,
                "users": [user.model_dump(exclude_none=True) for user in users],
                "has_more": more, "truncated": truncated,
            }
            if more:
                page["next_offset"] = end
            if truncated:
                page["truncation_message"] = notice
            text = json.dumps(page, ensure_ascii=False)
        else:
            lines = ["# Результаты поиска", f"Найдено: {total}. На странице: {count}."]
            for user in users:
                lines.extend([f"## {user.name} ({user.id})", f"- Почта: {user.email}"])
                if user.team:
                    lines.append(f"- Команда: {user.team}")
            if not count:
                lines.append("На этой странице нет пользователей.")
            if truncated:
                lines.append(notice)
            if more:
                lines.append(f"Продолжение: offset={end}")
            text = "\n".join(lines)
        if len(text) <= CHARACTER_LIMIT:
            return _reply(text)
        if count <= 1:
            return _reply("Запись слишком велика. Нужен сокращённый набор полей.", error=True)
        count //= 2


@mcp.tool(
    name="example_search_users",
    annotations=types.ToolAnnotations(
        title="Поиск пользователей Example", readOnlyHint=True, destructiveHint=False,
        idempotentHint=True, openWorldHint=True,
    ),
)
async def example_search_users(params: UserSearchInput) -> types.CallToolResult:
    """Ищет существующие профили по имени, почте или команде. Ничего не меняет.

    Аргументы:
        params (UserSearchInput): query (str, 2–200 символов), limit (int, 1–100,
        по умолчанию 20), offset (int от 0, по умолчанию 0), response_format
        (markdown по умолчанию либо json).

    Результат:
        CallToolResult с текстом Markdown или JSON. В JSON поля total, count,
        offset — целые числа; users — массив объектов со строками id, name,
        email, необязательной team и логическим active. Поля has_more и truncated
        логические. При наличии продолжения возвращается next_offset (int),
        при сокращении — truncation_message (str). Пустой массив не ошибка.

    Примеры:
        john — поиск по части имени, team:marketing — по команде.
        Для создания профиля или чтения полной карточки по ID нужен другой инструмент.
        При 401 проверьте авторизацию, при 429 подождите перед повтором.
    """
    try:
        raw = await _make_api_request("users/search", {
            "q": params.query, "limit": params.limit, "offset": params.offset,
        })
        return _format_results(SearchResult.model_validate(raw), params)
    except httpx.HTTPError as error:
        return _reply(_handle_api_error(error), error=True)
    except (ValidationError, json.JSONDecodeError):
        return _reply("Ответ сервиса не соответствует ожидаемой схеме.", error=True)


if __name__ == "__main__":
    if not os.getenv("EXAMPLE_API_KEY"):
        raise SystemExit("Не задана переменная окружения EXAMPLE_API_KEY")
    mcp.run()
```

### Как проверить аргументы и результат

Аргумент обработчика называется `params`, поэтому в `tools/call` требуется вложенный объект. Сверьте его с `inputSchema` из `tools/list`:

```json
{
    "name": "example_search_users",
    "arguments": {"params": {"query": "team:marketing", "limit": 1, "response_format": "json"}}
}
```

Пример содержимого текстового блока после разбора JSON:

```json
{
    "total": 2, "count": 1, "offset": 0,
    "users": [{"id":"U123","name":"John Doe","email":"john@example.com","team":"Marketing","active":true}],
    "has_more": true, "next_offset": 1, "truncated": false
}
```

С теми же фильтрами и `offset=1` должна вернуться вторая запись без `next_offset`. Если убрать `response_format`, результатом станет Markdown.
При `query=" "`, `limit=101` или лишнем поле запрос должен остановиться до обращения к сервису.
Проверьте отдельно, что сокращение страницы меняет `count` и `next_offset` по фактическому числу записей, но сохраняет `total`.

## Контекст, ресурсы и типизированный результат

FastMCP подставляет `Context` по аннотации типа. Модель не должна заполнять этот параметр.
Контекст позволяет сообщать о ходе операции, читать ресурсы и отправлять диагностические сообщения без записи в стандартный вывод.
Следующие примеры регистрируются до `mcp.run()`.

```python
from mcp.server.fastmcp import Context


@mcp.tool()
async def advanced_search(query: str, ctx: Context) -> str:
    """Возвращает число подходящих профилей и сообщает о ходе поиска."""
    params = UserSearchInput(query=query, limit=1)
    await ctx.report_progress(progress=1, total=3, message="Начало поиска")
    await ctx.info("Запрашивается число совпадений")
    raw = await _make_api_request("users/search", {"q": params.query, "limit": 1, "offset": 0})
    await ctx.report_progress(progress=2, total=3, message="Проверка результата")
    data = SearchResult.model_validate(raw)
    await ctx.report_progress(progress=3, total=3, message="Готово")
    return f"{ctx.fastmcp.name}: найдено {data.total}"
```

Для диагностики доступны `ctx.debug`, `ctx.info`, `ctx.error`, для чтения — `await ctx.read_resource(uri)`.
Если клиент поддерживает уточнения, через `ctx.elicit` можно запросить несекретные данные по схеме и обработать отказ или отмену. Пароли и ключи в такой форме запрашивать нельзя.

```python
class Choice(BaseModel):
    team: str = Field(min_length=1, max_length=80, description="Название команды")


@mcp.tool()
async def interactive_tool(ctx: Context) -> str:
    """Уточняет название команды для поиска."""
    result = await ctx.elicit(message="В какой команде искать?", schema=Choice)
    if result.action != "accept" or result.data is None:
        return "Поиск отменён."
    return f"team:{result.data.team}"
```

### Ресурсы по URI

Для простого доступа к разрешённым документам или публичной конфигурации удобнее шаблон URI. Не подставляйте введённое имя напрямую в путь к файлу.

```python
DOCUMENTS = {"intro": "Введение", "help": "Справка"}
PUBLIC_SETTINGS = {"page_size": 20}


@mcp.resource("file://documents/{name}")
async def get_document(name: str) -> str:
    """Предоставляет документ из опубликованного набора."""
    if name not in DOCUMENTS:
        raise ValueError("Документ не найден")
    return DOCUMENTS[name]


@mcp.resource("config://settings/{key}")
async def get_setting(key: str) -> str:
    """Возвращает только общедоступные настройки."""
    if key not in PUBLIC_SETTINGS:
        raise ValueError("Настройка недоступна")
    return json.dumps(PUBLIC_SETTINGS[key])
```

### Структурированный вывод

Когда клиенту нужна схема результата, вместо сериализованной строки можно вернуть `TypedDict` или модель Pydantic. FastMCP сформирует схему по аннотации возвращаемого типа.

```python
from datetime import datetime
from typing import TypedDict
from urllib.parse import quote


class UserData(TypedDict):
    id: str
    name: str
    email: str


class DetailedUser(User):
    created_at: datetime
    metadata: dict[str, str]


@mcp.tool()
async def get_user_typed(user_id: str) -> UserData:
    """Возвращает учебную карточку для проверки сериализации."""
    return {"id": user_id, "name": "John Doe", "email": "john@example.com"}


@mcp.tool()
async def get_user_detailed(user_id: str) -> DetailedUser:
    """Читает подробную карточку и проверяет её структуру."""
    if not user_id.isalnum():
        raise ValueError("Ожидается буквенно-цифровой идентификатор")
    raw = await _make_api_request(f"users/{quote(user_id, safe='')}", {})
    return DetailedUser.model_validate(raw)
```

В рабочем сервере примените к дополнительным инструментам те же проверки прав, обработку ошибок, аннотации и ограничения объёма, что и к основному поиску.

## Жизненный цикл и транспорт

Для частых запросов эффективнее один пул соединений на время работы сервера. Вместо начальной инициализации `mcp` используйте вариант с `lifespan` и передавайте клиент из контекста в общие функции.
`async with` закроет соединения и при исключении. В общем клиенте нельзя сохранять токен отдельного пользователя между запросами разных пользователей.

```python
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager


@asynccontextmanager
async def app_lifespan(server: FastMCP) -> AsyncIterator[dict[str, httpx.AsyncClient]]:
    async with httpx.AsyncClient(base_url=API_BASE_URL, timeout=30.0) as client:
        yield {"client": client}


mcp = FastMCP("example_mcp", lifespan=app_lifespan, host="127.0.0.1", port=8000)


@mcp.tool()
async def query_data(ctx: Context) -> str:
    """Проверяет доступность публичного эндпоинта состояния."""
    client = ctx.request_context.lifespan_context["client"]
    response = await client.get("status")
    response.raise_for_status()
    return "Сервис доступен"
```

В точке входа выберите один вариант запуска:

```python
mcp.run()                              # Локальный дочерний процесс через stdio
# mcp.run(transport="streamable-http")  # Веб-служба для нескольких клиентов
# mcp.run(transport="sse")              # Совместимость с прежними клиентами
```

Для сетевой службы дополнительно настройте проверку происхождения запросов, авторизацию, защищённый транспорт и разделение сессий.
Для `stdio` журналы направляйте в `stderr`. Синхронный `requests.get` внутри `async def` блокирует цикл событий, поэтому сетевые операции должны использовать асинхронный клиент.

## Контрольный список

- [ ] Название сервера соответствует `{service}_mcp`, а набор инструментов покрывает наиболее важные задачи.
- [ ] У инструментов есть имена, точные аннотации, строки документации с типами, примерами, ограничениями, схемой результата и действиями при ошибках.
- [ ] Модели Pydantic v2 проверяют вход, а полученные от сервиса данные проверяются до форматирования.
- [ ] Параметры и результаты типизированы, общие функции не дублируются, сетевые операции асинхронны и ограничены по времени.
- [ ] Фильтрация и пагинация выполняются на стороне сервиса. Большой ответ сокращается с уведомлением без повреждения JSON.
- [ ] Контекст, ресурсы и длительно живущие соединения используются по назначению. При остановке соединения закрываются.
- [ ] `python -m py_compile your_server.py` проходит, импорты разрешаются, клиент видит инструменты и выполняет пробные вызовы.
- [ ] Проверены неверные параметры, отказ в доступе, квоты, тайм-ауты и пустой результат. Выполнена [оценка на независимых задачах](./evaluation.md).
