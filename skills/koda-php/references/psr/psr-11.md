# PSR-11. Интерфейс контейнера

> Неофициальный перевод · [PHP-FIG — оригинал](https://github.com/php-fig/fig-standards/blob/229d92c7d6aeb087746cfb622f9fc12e62a4dd59/accepted/PSR-11-container.md) · [Лицензии](../../LICENSE.md)

Документ описывает общий интерфейс контейнеров внедрения зависимостей.

Цель `ContainerInterface` — унифицировать способ, которым фреймворки и библиотеки получают из контейнера объекты и параметры (далее — *элементы*).

Ключевые слова «MUST», «MUST NOT», «REQUIRED», «SHALL», «SHALL NOT», «SHOULD», «SHOULD NOT», «RECOMMENDED», «MAY» и «OPTIONAL» следует понимать в соответствии с [RFC 2119][].

Под `разработчиком` здесь понимается тот, кто реализует `ContainerInterface` в библиотеке или фреймворке для внедрения зависимостей.
Тех, кто использует контейнеры внедрения зависимостей (DIC), далее называем `пользователями`.

[RFC 2119]: http://tools.ietf.org/html/rfc2119

## 1. Спецификация { id="1-specification" }

### 1.1 Основы { id="11-basics" }

#### 1.1.1 Идентификаторы элементов { id="111-entry-identifiers" }

Идентификатор элемента — любая допустимая в PHP строка длиной не менее одного символа, которая однозначно определяет элемент в контейнере.
Идентификатор — непрозрачная строка, поэтому вызывающему коду НЕ СЛЕДУЕТ (SHOULD NOT) приписывать её структуре какой-либо смысл.

#### 1.1.2 Чтение из контейнера { id="112-reading-from-a-container" }

- `Psr\Container\ContainerInterface` предоставляет два метода: `get` и `has`.

- `get` принимает один обязательный параметр — идентификатор элемента, который ДОЛЖЕН (MUST) быть строкой.
    `get` может вернуть любое значение (*mixed*) либо выбросить исключение `NotFoundExceptionInterface`, если контейнеру неизвестен идентификатор.
    Двум последовательным вызовам `get` с одним идентификатором СЛЕДУЕТ (SHOULD) возвращать одно и то же значение.
    Однако в зависимости от решений `разработчика` и/или настроек `пользователя` значения могут различаться, поэтому `пользователю` НЕ СЛЕДУЕТ (SHOULD NOT) рассчитывать на одинаковый результат двух последовательных вызовов.

- `has` принимает единственный параметр — идентификатор элемента, который ДОЛЖЕН (MUST) быть строкой.
    `has` ДОЛЖЕН (MUST) вернуть `true`, если контейнеру известен идентификатор элемента, и `false` в противном случае.
    Если `has($id)` возвращает false, `get($id)` ДОЛЖЕН (MUST) выбросить исключение `NotFoundExceptionInterface`.

### 1.2 Исключения { id="12-exceptions" }

Исключениям, которые выбрасывает сам контейнер, СЛЕДУЕТ (SHOULD) реализовывать [`Psr\Container\ContainerExceptionInterface`](#container-exception).

При вызове с несуществующим идентификатором метод `get` ДОЛЖЕН (MUST) выбросить исключение [`Psr\Container\NotFoundExceptionInterface`](#not-found-exception).

### 1.3 Рекомендации по использованию { id="13-recommended-usage" }

Пользователям НЕ СЛЕДУЕТ (SHOULD NOT) передавать контейнер объекту, чтобы объект мог получить *собственные зависимости*.
В этом случае контейнер служит [локатором служб](https://en.wikipedia.org/wiki/Service_locator_pattern), а этот шаблон обычно не рекомендуют применять.

Подробности см. в разделе 4 документа META.

## 2. Пакет { id="2-package" }

Описанные интерфейсы, классы и соответствующие исключения входят в пакет [psr/container](https://packagist.org/packages/psr/container).

Пакетам с реализацией контейнера по PSR следует указывать, что они предоставляют `psr/container-implementation` `1.0.0`.

Проектам, которым нужна реализация, следует указывать `psr/container-implementation` `1.0.0` как обязательную зависимость.

## 3. Интерфейсы { id="3-interfaces" }

<a name="container-interface"></a>

### 3.1. `Psr\Container\ContainerInterface` { id="31-psrcontainercontainerinterface" }

```php
<?php
namespace Psr\Container;

/**
 * Описывает интерфейс контейнера с методами чтения его элементов.
 */
interface ContainerInterface
{
    /**
     * Находит элемент контейнера по идентификатору и возвращает его.
     *
     * @param string $id Идентификатор искомого элемента.
     *
     * @throws NotFoundExceptionInterface  Элемент с **этим** идентификатором не найден.
     * @throws ContainerExceptionInterface Ошибка при получении элемента.
     *
     * @return mixed Элемент.
     */
    public function get($id);

    /**
     * Возвращает true, если контейнер может вернуть элемент с указанным идентификатором.
     * В противном случае возвращает false.
     *
     * Если `has($id)` вернул true, это не гарантирует, что `get($id)` не выбросит исключение.
     * Однако это гарантирует, что `get($id)` не выбросит `NotFoundExceptionInterface`.
     *
     * @param string $id Идентификатор искомого элемента.
     *
     * @return bool
     */
    public function has($id);
}
```

В [версии 1.1 psr/container](https://packagist.org/packages/psr/container#1.1.0) в приведённый выше интерфейс добавили объявления типов аргументов.

В [версии 2.0 psr/container](https://packagist.org/packages/psr/container#2.0.0) добавили объявление типа возвращаемого значения, но только для метода `has()`.

<a name="container-exception"></a>

### 3.2. `Psr\Container\ContainerExceptionInterface` { id="32-psrcontainercontainerexceptioninterface" }

```php
<?php
namespace Psr\Container;

/**
 * Базовый интерфейс для общих исключений контейнера.
 */
interface ContainerExceptionInterface
{
}
```

<a name="not-found-exception"></a>

### 3.3. `Psr\Container\NotFoundExceptionInterface` { id="33-psrcontainernotfoundexceptioninterface" }

```php
<?php
namespace Psr\Container;

/**
 * Элемент не найден в контейнере.
 */
interface NotFoundExceptionInterface extends ContainerExceptionInterface
{
}
```
