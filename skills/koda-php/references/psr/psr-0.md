> **Неофициальный перевод.** [PHP-FIG — оригинал](https://github.com/php-fig/fig-standards/blob/229d92c7d6aeb087746cfb622f9fc12e62a4dd59/accepted/PSR-0.md) · [Лицензии](../../LICENSE.md)

Стандарт автозагрузки
====================

> **Устарел.** С 21 октября 2014 года PSR-0 считается устаревшим.
> Вместо него теперь рекомендуется [PSR-4].

[PSR-4]: https://www.php-fig.org/psr/psr-4/

Ниже перечислены обязательные требования для совместной работы автозагрузчиков.

Обязательные требования
---------

- Полное имя класса с пространством имён должно иметь вид `\<Vendor Name>\(<Namespace>\)*<Class Name>`.
- У каждого пространства имён должно быть пространство имён верхнего уровня («имя поставщика»).
- Каждое пространство имён может содержать сколько угодно вложенных пространств имён.
- При загрузке из файловой системы каждый разделитель пространств имён заменяется на `DIRECTORY_SEPARATOR`.
- В ИМЕНИ КЛАССА каждый символ `_` заменяется на `DIRECTORY_SEPARATOR`.
  В пространстве имён символ `_` не имеет особого значения.
- При загрузке из файловой системы к полному имени класса с пространством имён добавляется суффикс `.php`.
- В именах поставщиков, пространств имён и классов допускаются любые сочетания строчных и прописных букв.

Примеры
--------

* `\Doctrine\Common\IsolatedClassLoader` => `/path/to/project/lib/vendor/Doctrine/Common/IsolatedClassLoader.php`
* `\Symfony\Core\Request` => `/path/to/project/lib/vendor/Symfony/Core/Request.php`
* `\Zend\Acl` => `/path/to/project/lib/vendor/Zend/Acl.php`
* `\Zend\Mail\Message` => `/path/to/project/lib/vendor/Zend/Mail/Message.php`

Подчёркивания в пространствах имён и именах классов
-----------------------------------------

* `\namespace\package\Class_Name` => `/path/to/project/lib/vendor/namespace/package/Class/Name.php`
* `\namespace\package_name\Class_Name` => `/path/to/project/lib/vendor/namespace/package_name/Class/Name.php`

Эти правила призваны задать общий минимум для беспрепятственной совместной работы автозагрузчиков.
Проверить соблюдение правил можно с помощью приведённой ниже реализации SplClassLoader, которая загружает классы PHP 5.3.

Пример реализации
----------------------

Следующая функция на простом примере показывает, как работает автозагрузка по предложенным правилам.

```php
<?php

function autoload($className)
{
    $className = ltrim($className, '\\');
    $fileName  = '';
    $namespace = '';
    if ($lastNsPos = strrpos($className, '\\')) {
        $namespace = substr($className, 0, $lastNsPos);
        $className = substr($className, $lastNsPos + 1);
        $fileName  = str_replace('\\', DIRECTORY_SEPARATOR, $namespace) . DIRECTORY_SEPARATOR;
    }
    $fileName .= str_replace('_', DIRECTORY_SEPARATOR, $className) . '.php';

    require $fileName;
}
spl_autoload_register('autoload');
```

Реализация SplClassLoader
-----------------------------

По ссылке ниже приведён пример реализации SplClassLoader, которая может загружать ваши классы, если они соответствуют предложенным выше правилам совместной работы автозагрузчиков.
На данный момент для загрузки таких классов PHP 5.3 рекомендуется именно этот способ.

* [http://gist.github.com/221634](http://gist.github.com/221634)
