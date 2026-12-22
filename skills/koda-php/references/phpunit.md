# PHPUnit: тестирование и строгий режим

При необходимости и после согласования добавь зависимость для разработки: `composer require --dev phpunit/phpunit`.

Открой готовый файл [конфигурации](../assets/phpunit.xml.dist). Проверь результат из корня проекта командой `vendor/bin/phpunit -c phpunit.xml.dist --testsuite Unit`.

Базовые шаблоны тестов, утверждений и моков описаны в навыке `phpunit-skill`. Ниже — актуальные требования для PHPUnit 11 и 12, где устаревшие docblock-аннотации (`@test`, `@dataProvider`, `@covers`) объявлены устаревшими и удаляются.

Документация: [руководство PHPUnit](https://docs.phpunit.de/en/12.5/), [настройка](https://docs.phpunit.de/en/12.5/configuration.html), [атрибуты](https://docs.phpunit.de/en/12.5/attributes.html).

## Современные PHP-атрибуты вместо аннотаций

Используй атрибуты из пространства имён `PHPUnit\Framework\Attributes`:

```php
<?php

declare(strict_types=1);

namespace App\Tests\Service;

use App\Service\PriceCalculator;
use PHPUnit\Framework\Attributes\CoversClass;
use PHPUnit\Framework\Attributes\DataProvider;
use PHPUnit\Framework\Attributes\Test;
use PHPUnit\Framework\TestCase;

#[CoversClass(PriceCalculator::class)]
final class PriceCalculatorTest extends TestCase
{
    #[Test]
    #[DataProvider('discountProvider')]
    public function calculatesFinalPrice(int $price, int $discountPercent, int $expected): void
    {
        $calculator = new PriceCalculator();

        self::assertSame($expected, $calculator->applyDiscount($price, $discountPercent));
    }

    /**
     * @return iterable<string, array{int, int, int}>
     */
    public static function discountProvider(): iterable
    {
        yield 'без скидки' => [1000, 0, 1000];
        yield 'скидка 15%' => [1000, 15, 850];
    }
}
```

Ключевые правила PHPUnit 11/12:
- метод-провайдер данных обязан быть `public static`;
- предпочитай `#[CoversClass(...)]` на классе теста вместо `@covers`;
- используй `#[Test]` или префикс `test*`, не смешивай с docblock `@test`.

## Строгий режим в `phpunit.xml.dist`

Включай строгие флаги, чтобы предупреждения и побочные эффекты не проходили незамеченными:
- `failOnWarning="true"` — проваливать прогон при PHP/PHPUnit-предупреждениях;
- `failOnRisky="true"` — проваливать тесты без утверждений или с неверными `@covers`;
- `failOnDeprecation="true"` — ловить устаревшие вызовы заранее;
- `beStrictAboutOutputDuringTests="true"` — запрещать неожиданный вывод (`echo`, `var_dump`).

## Покрытие кода (PCOV / Xdebug)

Для проверки покрытия строк выбери PCOV, для ветвей и путей — Xdebug. См. [PCOV и отчёты](coverage.md) и [отдельное руководство по Xdebug](xdebug.md).
