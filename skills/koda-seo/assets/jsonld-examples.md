# Примеры JSON-LD

Примеры иллюстрируют структуру разметки. Обязательные и рекомендуемые свойства меняются, поэтому перед внедрением сверяй их в [документации Google](https://developers.google.com/search/docs/appearance/structured-data/search-gallery?hl=ru), на [schema.org](https://schema.org/) и в [справке Яндекса по валидатору микроразметки](https://yandex.ru/support/webmaster/ru/yandex-indexing/validator). Размечай только видимое на странице содержимое.

## Товар (Product)

```json
{
    "@context": "https://schema.org",
    "@type": "Product",
    "name": "Куртка зимняя",
    "image": [
        "https://example.com/images/jacket-1.jpg",
        "https://example.com/images/jacket-2.jpg"
    ],
    "description": "Тёплая зимняя куртка с водоотталкивающей пропиткой.",
    "sku": "JK-001",
    "brand": {
        "@type": "Brand",
        "name": "Example"
    },
    "offers": {
        "@type": "Offer",
        "url": "https://example.com/products/jacket/",
        "priceCurrency": "RUB",
        "price": "7990",
        "availability": "https://schema.org/InStock",
        "itemCondition": "https://schema.org/NewCondition"
    }
}
```

## Статья (Article)

```json
{
    "@context": "https://schema.org",
    "@type": "Article",
    "headline": "Как выбрать зимнюю куртку",
    "image": [
        "https://example.com/images/winter-jacket-cover.jpg"
    ],
    "datePublished": "2026-01-15",
    "dateModified": "2026-02-01",
    "author": {
        "@type": "Person",
        "name": "Иван Иванов",
        "url": "https://example.com/authors/ivan/"
    },
    "publisher": {
        "@type": "Organization",
        "name": "Example",
        "logo": {
            "@type": "ImageObject",
            "url": "https://example.com/logo.png"
        }
    },
    "mainEntityOfPage": {
        "@type": "WebPage",
        "@id": "https://example.com/blog/winter-jacket/"
    }
}
```

## Организация (Organization)

```json
{
    "@context": "https://schema.org",
    "@type": "Organization",
    "name": "ООО «Пример»",
    "url": "https://example.com/",
    "logo": "https://example.com/logo.png",
    "sameAs": [
        "https://vk.com/example",
        "https://t.me/example"
    ],
    "contactPoint": {
        "@type": "ContactPoint",
        "telephone": "+7-800-000-00-00",
        "contactType": "customer service",
        "areaServed": "RU",
        "availableLanguage": "Russian"
    }
}
```

## Местная компания (LocalBusiness)

```json
{
    "@context": "https://schema.org",
    "@type": "LocalBusiness",
    "name": "Салон «Пример»",
    "image": "https://example.com/images/salon.jpg",
    "url": "https://example.com/",
    "telephone": "+7-495-000-00-00",
    "priceRange": "1000–5000 RUB",
    "address": {
        "@type": "PostalAddress",
        "streetAddress": "ул. Примерная, д. 1",
        "addressLocality": "Москва",
        "postalCode": "101000",
        "addressCountry": "RU"
    },
    "geo": {
        "@type": "GeoCoordinates",
        "latitude": 55.7558,
        "longitude": 37.6173
    },
    "openingHoursSpecification": [
        {
            "@type": "OpeningHoursSpecification",
            "dayOfWeek": [
                "Monday",
                "Tuesday",
                "Wednesday",
                "Thursday",
                "Friday"
            ],
            "opens": "09:00",
            "closes": "20:00"
        }
    ]
}
```

## Вопросы и ответы (FAQPage)

Google ограничивает показ FAQ-расширенных результатов авторитетными государственными и медицинскими сайтами, а состав поддерживаемых типов меняется. Разметка при этом может оставаться валидной для schema.org и Яндекса; проверяй актуальные правила перед внедрением.

```json
{
    "@context": "https://schema.org",
    "@type": "FAQPage",
    "mainEntity": [
        {
            "@type": "Question",
            "name": "Сколько стоит доставка?",
            "acceptedAnswer": {
                "@type": "Answer",
                "text": "Доставка по Москве стоит 300 рублей, при заказе от 5000 рублей — бесплатно."
            }
        },
        {
            "@type": "Question",
            "name": "Можно ли вернуть товар?",
            "acceptedAnswer": {
                "@type": "Answer",
                "text": "Да, в течение 14 дней при сохранении товарного вида и упаковки."
            }
        }
    ]
}
```

## Хлебные крошки (BreadcrumbList)

```json
{
    "@context": "https://schema.org",
    "@type": "BreadcrumbList",
    "itemListElement": [
        {
            "@type": "ListItem",
            "position": 1,
            "name": "Главная",
            "item": "https://example.com/"
        },
        {
            "@type": "ListItem",
            "position": 2,
            "name": "Каталог",
            "item": "https://example.com/catalog/"
        },
        {
            "@type": "ListItem",
            "position": 3,
            "name": "Куртки",
            "item": "https://example.com/catalog/jackets/"
        }
    ]
}
```

## Сайт с поиском (WebSite)

```json
{
    "@context": "https://schema.org",
    "@type": "WebSite",
    "name": "Example",
    "url": "https://example.com/",
    "potentialAction": {
        "@type": "SearchAction",
        "target": {
            "@type": "EntryPoint",
            "urlTemplate": "https://example.com/search/?q={search_term_string}"
        },
        "query-input": "required name=search_term_string"
    }
}
```
