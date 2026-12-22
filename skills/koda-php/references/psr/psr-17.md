# PSR-17. Фабрики HTTP-объектов

> Неофициальный перевод · [PHP-FIG — оригинал](https://github.com/php-fig/fig-standards/blob/229d92c7d6aeb087746cfb622f9fc12e62a4dd59/accepted/PSR-17-http-factory.md) · [Лицензии](../../LICENSE.md)

Документ описывает единый стандарт для фабрик, которые создают HTTP-объекты, соответствующие [PSR-7][psr7].

PSR-7 не содержит рекомендаций по созданию HTTP-объектов.
Из-за этого возникают трудности, когда нужно создать новые HTTP-объекты в компонентах, которые не привязаны к конкретной реализации PSR-7.

Приведённые в документе интерфейсы описывают методы создания экземпляров объектов PSR-7.

Ключевые слова «MUST», «MUST NOT», «REQUIRED», «SHALL», «SHALL NOT», «SHOULD», «SHOULD NOT», «RECOMMENDED», «MAY» и «OPTIONAL» следует понимать в соответствии с [RFC 2119][rfc2119].

[psr7]: https://www.php-fig.org/psr/psr-7/
[rfc2119]: https://tools.ietf.org/html/rfc2119

## 1. Спецификация { id="1-specification" }

Фабрика HTTP-объектов — способ создать новый HTTP-объект согласно PSR-7.
Фабрики HTTP-объектов ДОЛЖНЫ (MUST) реализовывать соответствующие интерфейсы из приведённых ниже для каждого типа объектов, который предоставляет пакет.

## 2. Интерфейсы { id="2-interfaces" }

Следующие интерфейсы МОЖНО (MAY) реализовать вместе в одном классе или в отдельных классах.

### 2.1 RequestFactoryInterface { id="21-requestfactoryinterface" }

Позволяет создавать клиентские запросы.

```php
namespace Psr\Http\Message;

use Psr\Http\Message\RequestInterface;
use Psr\Http\Message\UriInterface;

interface RequestFactoryInterface
{
    /**
     * Создаёт новый запрос.
     *
     * @param string $method Метод HTTP для запроса.
     * @param UriInterface|string $uri URI запроса.
     */
    public function createRequest(string $method, $uri): RequestInterface;
}
```

### 2.2 ResponseFactoryInterface { id="22-responsefactoryinterface" }

Позволяет создавать ответы.

```php
namespace Psr\Http\Message;

use Psr\Http\Message\ResponseInterface;

interface ResponseFactoryInterface
{
    /**
     * Создаёт новый ответ.
     *
     * @param int $code Код состояния HTTP. По умолчанию — 200.
     * @param string $reasonPhrase Пояснение к коду состояния в создаваемом ответе.
     *     Если пояснение не указано, реализации МОГУТ (MAY) использовать
     *     значения по умолчанию, предложенные в спецификации HTTP.
     */
    public function createResponse(int $code = 200, string $reasonPhrase = ''): ResponseInterface;
}
```

### 2.3 ServerRequestFactoryInterface { id="23-serverrequestfactoryinterface" }

Позволяет создавать серверные запросы.

```php
namespace Psr\Http\Message;

use Psr\Http\Message\ServerRequestInterface;
use Psr\Http\Message\UriInterface;

interface ServerRequestFactoryInterface
{
    /**
     * Создаёт новый серверный запрос.
     *
     * Фабрика принимает параметры сервера в исходном виде, не разбирая и не обрабатывая значения.
     * В частности, она не пытается определить метод HTTP или URI:
     * их нужно передать явно.
     *
     * @param string $method Метод HTTP для запроса.
     * @param UriInterface|string $uri URI запроса.
     * @param array $serverParams Массив параметров серверного интерфейса (SAPI)
     *     для инициализации создаваемого экземпляра запроса.
     */
    public function createServerRequest(string $method, $uri, array $serverParams = []): ServerRequestInterface;
}
```

### 2.4 StreamFactoryInterface { id="24-streamfactoryinterface" }

Позволяет создавать потоки для запросов и ответов.

```php
namespace Psr\Http\Message;

use Psr\Http\Message\StreamInterface;

interface StreamFactoryInterface
{
    /**
     * Создаёт новый поток из строки.
     *
     * Для создания потока СЛЕДУЕТ (SHOULD) использовать временный ресурс.
     *
     * @param string $content Строка с данными для заполнения потока.
     */
    public function createStream(string $content = ''): StreamInterface;

    /**
     * Создаёт поток из существующего файла.
     *
     * Фабрика ДОЛЖНА (MUST) открыть файл в указанном режиме.
     * Допустим любой режим, который поддерживает функция `fopen`.
     *
     * Значением `$filename` МОЖЕТ (MAY) быть любая строка, которую поддерживает `fopen()`.
     *
     * @param string $filename Имя файла или URI потока, на основе которого создаётся поток.
     * @param string $mode Режим открытия исходного файла или потока.
     *
     * @throws \RuntimeException Если не удалось открыть файл.
     * @throws \InvalidArgumentException Если режим недопустим.
     */
    public function createStreamFromFile(string $filename, string $mode = 'r'): StreamInterface;

    /**
     * Создаёт новый поток из существующего ресурса.
     *
     * Поток ДОЛЖЕН (MUST) поддерживать чтение и может поддерживать запись.
     *
     * @param resource $resource Ресурс PHP, на основе которого создаётся поток.
     */
    public function createStreamFromResource($resource): StreamInterface;
}
```

При создании ресурсов из строк реализациям этого интерфейса СЛЕДУЕТ (SHOULD) использовать временный поток.
РЕКОМЕНДУЕТСЯ (RECOMMENDED) делать это так:

```php
$resource = fopen('php://temp', 'r+');
```

### 2.5 UploadedFileFactoryInterface { id="25-uploadedfilefactoryinterface" }

Позволяет создавать потоки для загруженных файлов.

```php
namespace Psr\Http\Message;

use Psr\Http\Message\StreamInterface;
use Psr\Http\Message\UploadedFileInterface;

interface UploadedFileFactoryInterface
{
    /**
     * Создаёт новый объект загруженного файла.
     *
     * Если размер не указан, фабрика определит его по размеру потока.
     *
     * @link http://php.net/manual/features.file-upload.post-method.php
     * @link http://php.net/manual/features.file-upload.errors.php
     *
     * @param StreamInterface $stream Исходный поток с содержимым загруженного файла.
     * @param int $size Размер файла в байтах.
     * @param int $error Код ошибки PHP при загрузке файла.
     * @param string $clientFilename Имя файла, переданное клиентом, если оно указано.
     * @param string $clientMediaType Тип содержимого, переданный клиентом, если он указан.
     *
     * @throws \InvalidArgumentException Если файловый ресурс недоступен для чтения.
     */
    public function createUploadedFile(
        StreamInterface $stream,
        ?int $size = null,
        int $error = \UPLOAD_ERR_OK,
        ?string $clientFilename = null,
        ?string $clientMediaType = null
    ): UploadedFileInterface;
}
```

Начиная с [версии 1.1 psr/http-factory](https://packagist.org/packages/psr/http-factory#1.1.0), в приведённом выше интерфейсе явно указано, какие типы допускают `null`.

### 2.6 UriFactoryInterface { id="26-urifactoryinterface" }

Позволяет создавать URI для клиентских и серверных запросов.

```php
namespace Psr\Http\Message;

use Psr\Http\Message\UriInterface;

interface UriFactoryInterface
{
    /**
     * Создаёт новый URI.
     *
     * @param string $uri URI для разбора.
     *
     * @throws \InvalidArgumentException Если не удалось разобрать указанный URI.
     */
    public function createUri(string $uri = '') : UriInterface;
}
```
