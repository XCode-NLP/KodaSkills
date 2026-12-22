> **Неофициальный перевод.** [PHP-FIG — оригинал](https://github.com/php-fig/fig-standards/blob/229d92c7d6aeb087746cfb622f9fc12e62a4dd59/accepted/PSR-2-coding-style-guide.md) · [Лицензии](../../LICENSE.md)

# Руководство по оформлению кода

> **Устарел.** С 10 августа 2019 года PSR-2 считается устаревшим.
> Вместо него теперь рекомендуется [PSR-12].

[PSR-12]: https://www.php-fig.org/psr/psr-12/

Это руководство дополняет и расширяет базовый стандарт написания кода [PSR-1].

Цель руководства — облегчить чтение кода разных авторов.
Для этого здесь собраны общие правила и договорённости об оформлении PHP-кода.

В основе правил оформления лежат общие черты проектов участников группы.
Когда одни и те же авторы работают вместе над несколькими проектами, удобно придерживаться единых рекомендаций во всех проектах.
Поэтому ценность руководства не в самих правилах, а в том, что они общие.

Ключевые слова «MUST», «MUST NOT», «REQUIRED», «SHALL», «SHALL NOT», «SHOULD», «SHOULD NOT», «RECOMMENDED», «MAY» и «OPTIONAL» в этом документе следует понимать согласно [RFC 2119].

[RFC 2119]: http://www.ietf.org/rfc/rfc2119.txt
[PSR-0]: https://github.com/php-fig/fig-standards/blob/master/accepted/PSR-0.md
[PSR-1]: https://github.com/php-fig/fig-standards/blob/master/accepted/PSR-1-basic-coding-standard.md

## 1. Обзор

- Код должен (MUST) соответствовать стандарту оформления кода [[PSR-1]].

- Для отступов необходимо (MUST) использовать четыре пробела, а не табуляцию.

- Жёсткое ограничение длины строки запрещено (MUST NOT); мягкое ограничение должно (MUST) составлять 120 символов; рекомендуется (SHOULD) ограничиваться 80 символами.

- После объявления `namespace` должна (MUST) быть одна пустая строка, после блока объявлений `use` также должна (MUST) быть одна пустая строка.

- В классе открывающая фигурная скобка должна (MUST) стоять на следующей строке после объявления, а закрывающая — на следующей строке после тела класса (MUST).

- В методе открывающая фигурная скобка должна (MUST) стоять на следующей строке после объявления, а закрывающая — на следующей строке после тела метода (MUST).

- Для всех свойств и методов необходимо (MUST) объявлять видимость; `abstract` и `final` необходимо (MUST) указывать перед модификатором видимости, а `static` — после него (MUST).

- После ключевого слова управляющей конструкции обязателен (MUST) один пробел; после имени вызываемого метода или функции пробел запрещён (MUST NOT).

- Открывающая фигурная скобка управляющей конструкции должна (MUST) стоять на той же строке, а закрывающая — на следующей строке после тела (MUST).

- В управляющих конструкциях запрещены пробелы сразу после открывающей круглой скобки (MUST NOT) и перед закрывающей (MUST NOT).

### 1.1. Пример

Для наглядности в этом примере собраны некоторые из приведённых ниже правил:

```php
<?php
namespace Vendor\Package;

use FooInterface;
use BarClass as Bar;
use OtherVendor\OtherPackage\BazClass;

class Foo extends Bar implements FooInterface
{
    public function sampleMethod($a, $b = null)
    {
        if ($a === $b) {
            bar();
        } elseif ($a > $b) {
            $foo->bar($arg1);
        } else {
            BazClass::bar($arg2, $arg3);
        }
    }

    final public static function bar()
    {
        // Тело метода
    }
}
```

## 2. Общие правила

### 2.1. Базовый стандарт написания кода

Код должен (MUST) соответствовать всем правилам [PSR-1].

### 2.2. Файлы

Во всех PHP-файлах необходимо (MUST) использовать окончание строки Unix LF (перевод строки).

Все PHP-файлы должны (MUST) заканчиваться одной пустой строкой.

В файлах, содержащих только PHP-код, необходимо (MUST) опускать закрывающий тег `?>`.

### 2.3. Строки

Жёсткое ограничение длины строки запрещено (MUST NOT).

Мягкое ограничение длины строки должно (MUST) составлять 120 символов; при достижении этого предела автоматические средства проверки стиля должны (MUST) выдавать предупреждение, но не должны (MUST NOT) сообщать об ошибке.

Не следует (SHOULD NOT) писать строки длиннее 80 символов; более длинные строки следует (SHOULD) разбивать на несколько последовательных строк длиной не более 80 символов каждая.

В конце непустых строк запрещены (MUST NOT) пробельные символы.

Для удобства чтения и выделения связанных блоков кода можно (MAY) добавлять пустые строки.

Запрещено (MUST NOT) размещать несколько инструкций на одной строке.

### 2.4. Отступы

На каждый уровень отступа необходимо (MUST) использовать четыре пробела; табуляция для отступов запрещена (MUST NOT).

> Примечание: если использовать только пробелы и не смешивать их с табуляцией, можно избежать проблем при сравнении версий, применении патчей, просмотре истории и аннотаций.
> Пробелы также позволяют точно подбирать дополнительные отступы для выравнивания кода на разных строках.

### 2.5. Ключевые слова и значения true, false и null

[Ключевые слова][keywords] PHP необходимо (MUST) писать строчными буквами.

Константы PHP `true`, `false` и `null` необходимо (MUST) писать строчными буквами.

[keywords]: http://php.net/manual/en/reserved.keywords.php

## 3. Объявления namespace и use

Если есть объявление `namespace`, за ним должна (MUST) идти одна пустая строка.

Все объявления `use`, если они есть, должны (MUST) идти после объявления `namespace`.

На каждое объявление должно (MUST) приходиться одно ключевое слово `use`.

За блоком `use` должна (MUST) идти одна пустая строка.

Например:

```php
<?php
namespace Vendor\Package;

use FooClass;
use BarClass as Bar;
use OtherVendor\OtherPackage\BazClass;

// ... остальной PHP-код ...

```

## 4. Классы, свойства и методы

Термин «класс» охватывает все классы, интерфейсы и трейты.

### 4.1. Наследование и реализация интерфейсов

Ключевые слова `extends` и `implements` должны (MUST) стоять на одной строке с именем класса.

Открывающая фигурная скобка класса должна (MUST) занимать отдельную строку, а закрывающая должна (MUST) стоять на следующей строке после тела класса.

```php
<?php
namespace Vendor\Package;

use FooClass;
use BarClass as Bar;
use OtherVendor\OtherPackage\BazClass;

class ClassName extends ParentClass implements \ArrayAccess, \Countable
{
    // Константы, свойства, методы
}
```

Список `implements` можно (MAY) разбить на несколько строк с отступом в один уровень на каждой последующей строке.
В этом случае первый элемент должен (MUST) начинаться со следующей строки, а на каждой строке должен (MUST) быть только один интерфейс.

```php
<?php
namespace Vendor\Package;

use FooClass;
use BarClass as Bar;
use OtherVendor\OtherPackage\BazClass;

class ClassName extends ParentClass implements
    \ArrayAccess,
    \Countable,
    \Serializable
{
    // Константы, свойства, методы
}
```

### 4.2. Свойства

Для всех свойств необходимо (MUST) объявлять видимость.

Запрещено (MUST NOT) объявлять свойства с помощью ключевого слова `var`.

Запрещено (MUST NOT) объявлять несколько свойств одной инструкцией.

Не следует (SHOULD NOT) начинать имена свойств с одиночного подчёркивания для обозначения видимости protected или private.

Пример объявления свойства:

```php
<?php
namespace Vendor\Package;

class ClassName
{
    public $foo = null;
}
```

### 4.3. Методы

Для всех методов необходимо (MUST) объявлять видимость.

Не следует (SHOULD NOT) начинать имена методов с одиночного подчёркивания для обозначения видимости protected или private.

При объявлении после имени метода запрещён (MUST NOT) пробел.
Открывающая фигурная скобка должна (MUST) занимать отдельную строку, а закрывающая должна (MUST) стоять на следующей строке после тела.
Запрещены пробелы сразу после открывающей круглой скобки (MUST NOT) и перед закрывающей (MUST NOT).

Пример объявления метода.
Обратите внимание на расположение круглых скобок, запятых, пробелов и фигурных скобок:

```php
<?php
namespace Vendor\Package;

class ClassName
{
    public function fooBarBaz($arg1, &$arg2, $arg3 = [])
    {
        // Тело метода
    }
}
```

### 4.4. Аргументы методов

В списке аргументов пробел перед каждой запятой запрещён (MUST NOT), а после каждой запятой обязателен (MUST) один пробел.

Аргументы метода со значениями по умолчанию должны (MUST) стоять в конце списка аргументов.

```php
<?php
namespace Vendor\Package;

class ClassName
{
    public function foo($arg1, &$arg2, $arg3 = [])
    {
        // Тело метода
    }
}
```

Список аргументов можно (MAY) разбить на несколько строк с отступом в один уровень на каждой последующей строке.
В этом случае первый элемент должен (MUST) начинаться со следующей строки, а на каждой строке должен (MUST) быть только один аргумент.

Если список аргументов занимает несколько строк, закрывающую круглую и открывающую фигурную скобки необходимо (MUST) поместить вместе на отдельной строке, разделив одним пробелом.

```php
<?php
namespace Vendor\Package;

class ClassName
{
    public function aVeryLongMethodName(
        ClassTypeHint $arg1,
        &$arg2,
        array $arg3 = []
    ) {
        // Тело метода
    }
}
```

### 4.5. `abstract`, `final` и `static`

Модификаторы `abstract` и `final`, если они есть, должны (MUST) предшествовать модификатору видимости.

Модификатор `static`, если он есть, должен (MUST) идти после модификатора видимости.

```php
<?php
namespace Vendor\Package;

abstract class ClassName
{
    protected static $foo;

    abstract protected function zim();

    final public static function bar()
    {
        // Тело метода
    }
}
```

### 4.6. Вызовы методов и функций

При вызове метода или функции запрещены пробелы между именем и открывающей круглой скобкой (MUST NOT), сразу после открывающей скобки (MUST NOT) и перед закрывающей (MUST NOT).
В списке аргументов пробел перед каждой запятой запрещён (MUST NOT), а после каждой запятой обязателен (MUST) один пробел.

```php
<?php
bar();
$foo->bar($arg1);
Foo::bar($arg2, $arg3);
```

Список аргументов можно (MAY) разбить на несколько строк с отступом в один уровень на каждой последующей строке.
В этом случае первый элемент должен (MUST) начинаться со следующей строки, а на каждой строке должен (MUST) быть только один аргумент.

```php
<?php
$foo->bar(
    $longArgument,
    $longerArgument,
    $muchLongerArgument
);
```

## 5. Управляющие конструкции

Общие правила оформления управляющих конструкций:

- После ключевого слова управляющей конструкции обязателен (MUST) один пробел.
- Сразу после открывающей круглой скобки пробел запрещён (MUST NOT).
- Перед закрывающей круглой скобкой пробел запрещён (MUST NOT).
- Между закрывающей круглой и открывающей фигурной скобками обязателен (MUST) один пробел.
- Тело конструкции должно (MUST) иметь отступ в один уровень.
- Закрывающая фигурная скобка должна (MUST) стоять на следующей строке после тела.

Тело каждой конструкции необходимо (MUST) заключать в фигурные скобки.
Это придаёт конструкциям единообразный вид и снижает вероятность ошибок при добавлении новых строк в тело конструкции.

### 5.1. `if`, `elseif`, `else`

Пример конструкции `if`.
Обратите внимание на расположение круглых скобок, пробелов и фигурных скобок, а также на то, что `else` и `elseif` стоят на одной строке с закрывающей фигурной скобкой предыдущей ветви.

```php
<?php
if ($expr1) {
    // Тело if
} elseif ($expr2) {
    // Тело elseif
} else {
    // Тело else;
}
```

Вместо `else if` следует (SHOULD) использовать `elseif`, чтобы все ключевые слова управляющих конструкций выглядели как одно слово каждое.

### 5.2. `switch`, `case`

Пример конструкции `switch`.
Обратите внимание на расположение круглых скобок, пробелов и фигурных скобок.
У `case` должен (MUST) быть отступ в один уровень относительно `switch`, а у `break` (или другого завершающего ключевого слова) — такой же отступ, как у тела `case` (MUST).
Если из непустого тела `case` намеренно переходят в следующую ветвь, обязателен (MUST) комментарий, например `// без break`.

```php
<?php
switch ($expr) {
    case 0:
        echo 'First case, with a break';
        break;
    case 1:
        echo 'Second case, which falls through';
        // Без break
    case 2:
    case 3:
    case 4:
        echo 'Third case, return instead of break';
        return;
    default:
        echo 'Default case';
        break;
}
```

### 5.3. `while`, `do while`

Пример цикла `while`.
Обратите внимание на расположение круглых скобок, пробелов и фигурных скобок.

```php
<?php
while ($expr) {
    // Тело конструкции
}
```

Аналогично выглядит цикл `do while`.
Обратите внимание на расположение круглых скобок, пробелов и фигурных скобок.

```php
<?php
do {
    // Тело конструкции;
} while ($expr);
```

### 5.4. `for`

Пример цикла `for`.
Обратите внимание на расположение круглых скобок, пробелов и фигурных скобок.

```php
<?php
for ($i = 0; $i < 10; $i++) {
    // Тело for
}
```

### 5.5. `foreach`

Пример цикла `foreach`.
Обратите внимание на расположение круглых скобок, пробелов и фигурных скобок.

```php
<?php
foreach ($iterable as $key => $value) {
    // Тело foreach
}
```

### 5.6. `try`, `catch`

Пример блока `try catch`.
Обратите внимание на расположение круглых скобок, пробелов и фигурных скобок.

```php
<?php
try {
    // Тело try
} catch (FirstExceptionType $e) {
    // Тело catch
} catch (OtherExceptionType $e) {
    // Тело catch
}
```

## 6. Замыкания

При объявлении замыкания обязательны (MUST) пробел после ключевого слова `function` и пробелы до и после ключевого слова `use`.

Открывающая фигурная скобка должна (MUST) стоять на той же строке, а закрывающая должна (MUST) стоять на следующей строке после тела.

В списках аргументов и переменных запрещены пробелы сразу после открывающей круглой скобки (MUST NOT) и перед закрывающей (MUST NOT).

В списках аргументов и переменных пробел перед каждой запятой запрещён (MUST NOT), а после каждой запятой обязателен (MUST) один пробел.

Аргументы замыкания со значениями по умолчанию должны (MUST) стоять в конце списка аргументов.

Пример объявления замыкания.
Обратите внимание на расположение круглых скобок, запятых, пробелов и фигурных скобок:

```php
<?php
$closureWithArgs = function ($arg1, $arg2) {
    // Тело замыкания
};

$closureWithArgsAndVars = function ($arg1, $arg2) use ($var1, $var2) {
    // Тело замыкания
};
```

Списки аргументов и переменных можно (MAY) разбить на несколько строк с отступом в один уровень на каждой последующей строке.
В этом случае первый элемент должен (MUST) начинаться со следующей строки, а на каждой строке должен (MUST) быть только один аргумент или одна переменная.

Если последний список (аргументов или переменных) занимает несколько строк, закрывающую круглую и открывающую фигурную скобки необходимо (MUST) поместить вместе на отдельной строке, разделив одним пробелом.

Ниже приведены примеры замыканий с разными сочетаниями однострочных и многострочных списков аргументов и переменных, а также без одного из списков.

```php
<?php
$longArgs_noVars = function (
    $longArgument,
    $longerArgument,
    $muchLongerArgument
) {
    // Тело замыкания
};

$noArgs_longVars = function () use (
    $longVar1,
    $longerVar2,
    $muchLongerVar3
) {
    // Тело замыкания
};

$longArgs_longVars = function (
    $longArgument,
    $longerArgument,
    $muchLongerArgument
) use (
    $longVar1,
    $longerVar2,
    $muchLongerVar3
) {
    // Тело замыкания
};

$longArgs_shortVars = function (
    $longArgument,
    $longerArgument,
    $muchLongerArgument
) use ($var1) {
    // Тело замыкания
};

$shortArgs_longVars = function ($arg) use (
    $longVar1,
    $longerVar2,
    $muchLongerVar3
) {
    // Тело замыкания
};
```

Эти правила оформления действуют и тогда, когда замыкание передают как аргумент непосредственно при вызове функции или метода.

```php
<?php
$foo->bar(
    $arg1,
    function ($arg2) use ($var1) {
        // Тело замыкания
    },
    $arg3
);
```

## 7. Заключение

В этом руководстве намеренно оставлены без рассмотрения многие вопросы стиля и практики разработки.
Среди них:

- Объявление глобальных переменных и глобальных констант

- Объявление функций

- Операторы и присваивание

- Выравнивание кода на разных строках

- Комментарии и блоки документации

- Префиксы и суффиксы имён классов

- Лучшие практики

Будущие рекомендации могут (MAY) пересмотреть и дополнить это руководство, чтобы охватить эти и другие вопросы стиля и практики разработки.

## Приложение A. Опрос

При подготовке руководства группа опросила представителей проектов-участников, чтобы выявить общие подходы.
Материалы опроса сохранены здесь для истории.

### A.1. Данные опроса

    url,http://www.horde.org/apps/horde/docs/CODING_STANDARDS,http://pear.php.net/manual/en/standards.php,http://solarphp.com/manual/appendix-standards.style,http://framework.zend.com/manual/en/coding-standard.html,https://symfony.com/doc/2.0/contributing/code/standards.html,http://www.ppi.io/docs/coding-standards.html,https://github.com/ezsystems/ezp-next/wiki/codingstandards,http://book.cakephp.org/2.0/en/contributing/cakephp-coding-conventions.html,https://github.com/UnionOfRAD/lithium/wiki/Spec%3A-Coding,http://drupal.org/coding-standards,http://code.google.com/p/sabredav/,http://area51.phpbb.com/docs/31x/coding-guidelines.html,https://docs.google.com/a/zikula.org/document/edit?authkey=CPCU0Us&hgd=1&id=1fcqb93Sn-hR9c0mkN6m_tyWnmEvoswKBtSc0tKkZmJA,http://www.chisimba.com,n/a,https://github.com/Respect/project-info/blob/master/coding-standards-sample.php,n/a,Object Calisthenics for PHP,http://doc.nette.org/en/coding-standard,http://flow3.typo3.org,https://github.com/propelorm/Propel2/wiki/Coding-Standards,http://developer.joomla.org/coding-standards.html
    voting,yes,yes,yes,yes,yes,yes,yes,yes,yes,yes,yes,yes,yes,yes,yes,no,no,no,?,yes,no,yes
    indent_type,4,4,4,4,4,tab,4,tab,tab,2,4,tab,4,4,4,4,4,4,tab,tab,4,tab
    line_length_limit_soft,75,75,75,75,no,85,120,120,80,80,80,no,100,80,80,?,?,120,80,120,no,150
    line_length_limit_hard,85,85,85,85,no,no,no,no,100,?,no,no,no,100,100,?,120,120,no,no,no,no
    class_names,studly,studly,studly,studly,studly,studly,studly,studly,studly,studly,studly,lower_under,studly,lower,studly,studly,studly,studly,?,studly,studly,studly
    class_brace_line,next,next,next,next,next,same,next,same,same,same,same,next,next,next,next,next,next,next,next,same,next,next
    constant_names,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper,upper
    true_false_null,lower,lower,lower,lower,lower,lower,lower,lower,lower,upper,lower,lower,lower,upper,lower,lower,lower,lower,lower,upper,lower,lower
    method_names,camel,camel,camel,camel,camel,camel,camel,camel,camel,camel,camel,lower_under,camel,camel,camel,camel,camel,camel,camel,camel,camel,camel
    method_brace_line,next,next,next,next,next,same,next,same,same,same,same,next,next,same,next,next,next,next,next,same,next,next
    control_brace_line,same,same,same,same,same,same,next,same,same,same,same,next,same,same,next,same,same,same,same,same,same,next
    control_space_after,yes,yes,yes,yes,yes,no,yes,yes,yes,yes,no,yes,yes,yes,yes,yes,yes,yes,yes,yes,yes,yes
    always_use_control_braces,yes,yes,yes,yes,yes,yes,no,yes,yes,yes,no,yes,yes,yes,yes,no,yes,yes,yes,yes,yes,yes
    else_elseif_line,same,same,same,same,same,same,next,same,same,next,same,next,same,next,next,same,same,same,same,same,same,next
    case_break_indent_from_switch,0/1,0/1,0/1,1/2,1/2,1/2,1/2,1/1,1/1,1/2,1/2,1/1,1/2,1/2,1/2,1/2,1/2,1/2,0/1,1/1,1/2,1/2
    function_space_after,no,no,no,no,no,no,no,no,no,no,no,no,no,no,no,no,no,no,no,no,no,no
    closing_php_tag_required,no,no,no,no,no,no,no,no,yes,no,no,no,no,yes,no,no,no,no,no,yes,no,no
    line_endings,LF,LF,LF,LF,LF,LF,LF,LF,?,LF,?,LF,LF,LF,LF,?,,LF,?,LF,LF,LF
    static_or_visibility_first,static,?,static,either,either,either,visibility,visibility,visibility,either,static,either,?,visibility,?,?,either,either,visibility,visibility,static,?
    control_space_parens,no,no,no,no,no,no,yes,no,no,no,no,no,no,yes,?,no,no,no,no,no,no,no
    blank_line_after_php,no,no,no,no,yes,no,no,no,no,yes,yes,no,no,yes,?,yes,yes,no,yes,no,yes,no
    class_method_control_brace,next/next/same,next/next/same,next/next/same,next/next/same,next/next/same,same/same/same,next/next/next,same/same/same,same/same/same,same/same/same,same/same/same,next/next/next,next/next/same,next/same/same,next/next/next,next/next/same,next/next/same,next/next/same,next/next/same,same/same/same,next/next/same,next/next/next

### A.2. Условные обозначения опроса

`indent_type`:
Тип отступа. `tab` — табуляция, `2` или `4` — число пробелов.

`line_length_limit_soft`:
Мягкое ограничение длины строки в символах. `?` — не удалось определить или нет ответа, `no` — ограничения нет.

`line_length_limit_hard`:
Жёсткое ограничение длины строки в символах. `?` — не удалось определить или нет ответа, `no` — ограничения нет.

`class_names`:
Правило именования классов. `lower` — только строчные буквы, `lower_under` — строчные буквы с разделением слов подчёркиваниями, `studly` — StudlyCase.

`class_brace_line`:
Где стоит открывающая фигурная скобка класса: на одной строке с ключевым словом class (`same`) или на следующей (`next`)?

`constant_names`:
Как именуют константы классов? `upper` — прописными буквами с разделением слов подчёркиваниями.

`true_false_null`:
Как пишут ключевые слова `true`, `false` и `null`: только строчными (`lower`) или только прописными (`upper`) буквами?

`method_names`:
Как именуют методы? `camel` — `camelCase`, `lower_under` — строчными буквами с разделением слов подчёркиваниями.

`method_brace_line`:
Где стоит открывающая фигурная скобка метода: на одной строке с его именем (`same`) или на следующей (`next`)?

`control_brace_line`:
Где стоит открывающая фигурная скобка управляющей конструкции: на той же строке (`same`) или на следующей (`next`)?

`control_space_after`:
Есть ли пробел после ключевого слова управляющей конструкции?

`always_use_control_braces`:
Всегда ли в управляющих конструкциях используют фигурные скобки?

`else_elseif_line`:
Где стоит `else` или `elseif`: на одной строке с предыдущей закрывающей фигурной скобкой (`same`) или на следующей (`next`)?

`case_break_indent_from_switch`:
На сколько уровней отступают `case` и `break` от начального `switch`?

`function_space_after`:
Есть ли при вызове функции пробел между её именем и открывающей круглой скобкой?

`closing_php_tag_required`:
Обязателен ли закрывающий тег `?>` в файлах, содержащих только PHP-код?

`line_endings`:
Какое окончание строки используется?

`static_or_visibility_first`:
Что указывают первым при объявлении метода: `static` или модификатор видимости?

`control_space_parens`:
Есть ли в выражении управляющей конструкции пробел после открывающей круглой скобки и перед закрывающей? `yes` — `if ( $expr )`, `no` — `if ($expr)`.

`blank_line_after_php`:
Есть ли пустая строка после открывающего тега PHP?

`class_method_control_brace`:
Сводка расположения открывающих фигурных скобок классов, методов и управляющих конструкций.

### A.3. Результаты опроса

    indent_type:
        tab: 7
        2: 1
        4: 14
    line_length_limit_soft:
        ?: 2
        no: 3
        75: 4
        80: 6
        85: 1
        100: 1
        120: 4
        150: 1
    line_length_limit_hard:
        ?: 2
        no: 11
        85: 4
        100: 3
        120: 2
    class_names:
        ?: 1
        lower: 1
        lower_under: 1
        studly: 19
    class_brace_line:
        next: 16
        same: 6
    constant_names:
        upper: 22
    true_false_null:
        lower: 19
        upper: 3
    method_names:
        camel: 21
        lower_under: 1
    method_brace_line:
        next: 15
        same: 7
    control_brace_line:
        next: 4
        same: 18
    control_space_after:
        no: 2
        yes: 20
    always_use_control_braces:
        no: 3
        yes: 19
    else_elseif_line:
        next: 6
        same: 16
    case_break_indent_from_switch:
        0/1: 4
        1/1: 4
        1/2: 14
    function_space_after:
        no: 22
    closing_php_tag_required:
        no: 19
        yes: 3
    line_endings:
        ?: 5
        LF: 17
    static_or_visibility_first:
        ?: 5
        either: 7
        static: 4
        visibility: 6
    control_space_parens:
        ?: 1
        no: 19
        yes: 2
    blank_line_after_php:
        ?: 1
        no: 13
        yes: 8
    class_method_control_brace:
        next/next/next: 4
        next/next/same: 11
        next/same/same: 1
        same/same/same: 6
