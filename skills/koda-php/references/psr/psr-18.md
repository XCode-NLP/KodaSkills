# PSR-18. HTTP-клиент

> Неофициальный перевод · [PHP-FIG — оригинал](https://github.com/php-fig/fig-standards/blob/229d92c7d6aeb087746cfb622f9fc12e62a4dd59/accepted/PSR-18-http-client.md) · [Лицензии](../../LICENSE.md)

Документ описывает общий интерфейс для отправки HTTP-запросов и получения HTTP-ответов.

Ключевые слова «MUST», «MUST NOT», «REQUIRED», «SHALL», «SHALL NOT», «SHOULD», «SHOULD NOT», «RECOMMENDED», «MAY» и «OPTIONAL» следует понимать в соответствии с [RFC 2119](http://tools.ietf.org/html/rfc2119).

## Цель { id="goal" }

Цель этого PSR — дать разработчикам возможность создавать библиотеки, которые не зависят от реализаций HTTP-клиентов.
Такие библиотеки проще использовать повторно, поскольку у них меньше зависимостей и ниже вероятность конфликтов версий.

Вторая цель — обеспечить взаимозаменяемость HTTP-клиентов согласно [принципу подстановки Лисков][Liskov].
Иными словами, при отправке запроса все клиенты ДОЛЖНЫ (MUST) вести себя одинаково.

## Определения { id="definitions" }

- **Клиент** — библиотека, которая реализует эту спецификацию, чтобы отправлять HTTP-запросы, совместимые с PSR-7, и возвращать вызывающей библиотеке HTTP-ответ, совместимый с PSR-7.
- **Вызывающая библиотека** — любой код, который использует клиент.
    Он не реализует интерфейсы этой спецификации, а использует объект, который их реализует (клиент).

## Клиент { id="client" }

Клиент — объект, который реализует `ClientInterface`.

Клиент МОЖЕТ (MAY):

- Отправить изменённую версию переданного ему HTTP-запроса.
    Например, сжать тело исходящего сообщения.
- Изменить полученный HTTP-ответ, прежде чем вернуть его вызывающей библиотеке.
    Например, распаковать тело входящего сообщения.

Если клиент изменяет HTTP-запрос или HTTP-ответ, он ДОЛЖЕН (MUST) сохранить внутреннюю согласованность объекта.
Например, если клиент распаковывает тело сообщения, он также ДОЛЖЕН (MUST) удалить заголовок `Content-Encoding` и скорректировать заголовок `Content-Length`.

Поскольку [объекты PSR-7 неизменяемы](https://github.com/php-fig/fig-standards/blob/master/accepted/PSR-7-http-message-meta.md#why-value-objects), вызывающая библиотека НЕ ДОЛЖНА (MUST NOT) считать, что клиент фактически отправит тот же объект PHP, который она передала в `ClientInterface::sendRequest()`.
Например, исключение МОЖЕТ (MAY) вернуть объект запроса, отличный от переданного в `sendRequest()`, поэтому сравнение по ссылке (===) невозможно.

Клиент ДОЛЖЕН (MUST):

- Самостоятельно собрать многоэтапный ответ HTTP с промежуточными кодами 1xx так, чтобы вызывающая библиотека получила корректный HTTP-ответ с кодом состояния 200 или выше.

## Обработка ошибок { id="error-handling" }

Клиент НЕ ДОЛЖЕН (MUST NOT) считать ошибкой корректно сформированный HTTP-запрос или HTTP-ответ.
Например, коды состояния ответа в диапазонах 4xx и 5xx НЕ ДОЛЖНЫ (MUST NOT) приводить к исключению, а клиент ДОЛЖЕН (MUST) возвращать их вызывающей библиотеке в обычном порядке.

Клиент ДОЛЖЕН (MUST) выбросить исключение `Psr\Http\Client\ClientExceptionInterface` тогда и только тогда, когда он вообще не может отправить HTTP-запрос либо не может разобрать HTTP-ответ и получить из него объект ответа PSR-7.

Если запрос невозможно отправить из-за нарушения формата HTTP-запроса или отсутствия критически важных сведений (например, имени хоста или метода), клиент ДОЛЖЕН (MUST) выбросить исключение `Psr\Http\Client\RequestExceptionInterface`.

Если запрос невозможно отправить из-за любого сетевого сбоя, включая истечение времени ожидания, клиент ДОЛЖЕН (MUST) выбросить исключение `Psr\Http\Client\NetworkExceptionInterface`.

Клиенты МОГУТ (MAY) выбрасывать более специализированные исключения, чем описанные здесь (например, `TimeOutException` или `HostNotFoundException`), если те реализуют соответствующий интерфейс из перечисленных выше.

## Интерфейсы { id="interfaces" }

### ClientInterface { id="clientinterface" }

```php
namespace Psr\Http\Client;

use Psr\Http\Message\RequestInterface;
use Psr\Http\Message\ResponseInterface;

interface ClientInterface
{
    /**
     * Отправляет запрос PSR-7 и возвращает ответ PSR-7.
     *
     * @param RequestInterface $request
     *
     * @return ResponseInterface
     *
     * @throws \Psr\Http\Client\ClientExceptionInterface Если при обработке запроса произошла ошибка.
     */
    public function sendRequest(RequestInterface $request): ResponseInterface;
}
```

### ClientExceptionInterface { id="clientexceptioninterface" }

```php
namespace Psr\Http\Client;

/**
 * Каждое исключение, связанное с HTTP-клиентом, ДОЛЖНО (MUST) реализовывать этот интерфейс.
 */
interface ClientExceptionInterface extends \Throwable
{
}
```

### RequestExceptionInterface { id="requestexceptioninterface" }

```php
namespace Psr\Http\Client;

use Psr\Http\Message\RequestInterface;

/**
 * Исключение при неудачном выполнении запроса.
 *
 * Примеры:
 *      - Некорректный запрос (например, не указан метод).
 *      - Ошибки во время выполнения запроса (например, поток тела не поддерживает перемотку).
 */
interface RequestExceptionInterface extends ClientExceptionInterface
{
    /**
     * Возвращает запрос.
     *
     * Это МОЖЕТ (MAY) быть не тот объект запроса, который передали в ClientInterface::sendRequest().
     *
     * @return RequestInterface
     */
    public function getRequest(): RequestInterface;
}
```

### NetworkExceptionInterface { id="networkexceptioninterface" }

```php
namespace Psr\Http\Client;

use Psr\Http\Message\RequestInterface;

/**
 * Возникает, когда сетевые неполадки не позволяют завершить запрос.
 *
 * Объекта ответа нет, поскольку это исключение возникает, когда клиент не получил ответ.
 *
 * Пример: не удалось разрешить имя целевого хоста или установить соединение.
 */
interface NetworkExceptionInterface extends ClientExceptionInterface
{
    /**
     * Возвращает запрос.
     *
     * Это МОЖЕТ (MAY) быть не тот объект запроса, который передали в ClientInterface::sendRequest().
     *
     * @return RequestInterface
     */
    public function getRequest(): RequestInterface;
}
```

[Liskov]: https://en.wikipedia.org/wiki/Liskov_substitution_principle
