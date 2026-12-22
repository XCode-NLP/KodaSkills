# Java-интероперабельность Kotlin

Руководство описывает, как Kotlin-код выглядит для Java и Java-код для Kotlin: аннотации `@Jvm*`, платформенные типы, nullability, checked-исключения, генерируемые имена и вызовы между языками. Проверь версию Kotlin и `jvmTarget` в проекте: часть возможностей зависит от версии языка и целевой JVM.

## Что генерирует Kotlin для Java

- Свойство `val foo: String` превращается в `getFoo()`, `var` — в `getFoo()`/`setFoo()`. Свойство с именем `isActive` даёт `isActive()` (без `get`).
- `object` доступен в Java как `INSTANCE`; `companion object` — как статическое поле `Companion`.
- Функции верхнего уровня попадают в класс `<ИмяФайла>Kt` (например, `UtilsKt`). Переименовать класс можно через `@file:JvmName("Utils")`.
- `internal`-объявления в байткоде публичные, но с искажёнными именами. Это не защита от Java.
- Функции с параметрами по умолчанию в Java требуют всех аргументов, если не применён `@JvmOverloads`.
- Параметры-функции и лямбды превращаются в функциональные интерфейсы; для Kotlin-интерфейсов с одним методом используй `fun interface`.
- `List`/`Set`/`Map` в Kotlin отображаются на `java.util.List`/`Set`/`Map`; `MutableList` — на тот же `java.util.List`, но Kotlin-тип разрешает изменение.

## Аннотации `@Jvm*`

| Аннотация | Назначение | Ограничения и нюансы |
|---|---|---|
| `@JvmStatic` | статический метод для функции или свойства в `companion object`/`object` | только для функций/свойств объекта, не для обычных членов класса |
| `@JvmField` | открывает свойство как публичное поле без геттера/сеттера | нужен backing field; не для `private`, `open`, `override`, `const` и делегированных свойств; `lateinit`-свойства и так видны как поля |
| `@JvmOverloads` | генерирует перегрузки для параметров со значениями по умолчанию | не действует на абстрактные методы и методы интерфейсов; следи за разбуханием API |
| `@Throws` | объявляет checked-исключения для Java | указывай на функции/конструкторы; для свойств — `@get:Throws`/`@set:Throws` |
| `@JvmName` | переименовывает метод, файл или геттер | помогает при конфликте сигнатур после стирания типов |
| `@JvmSynthetic` | скрывает объявление от Java | не защита, а удобство API |
| `@JvmWildcard` / `@JvmSuppressWildcards` | управляет wildcard-типами в сигнатурах для Java | нужно при несовместимости с Java-дженериками |
| `@JvmInline` | обязательна для `value class` | методы value-класса искажаются в байткоде (`-impl`), Java-интероп неудобен |
| `@JvmRecord` | делает класс Java-record (JVM 16+) | только для `data class`-подобных объявлений с `val`-свойствами |

Пример для Java-вызывающего кода:

```kotlin
class Config private constructor(
    val host: String,
    val port: Int,
) {
    companion object {
        const val DEFAULT_PORT = 8080

        @JvmField
        val DEFAULT_HOST: String = "localhost"

        @JvmStatic
        @JvmOverloads
        fun create(host: String = DEFAULT_HOST, port: Int = DEFAULT_PORT): Config =
            Config(host, port)
    }
}

@Throws(IOException::class)
fun readConfig(path: String): Config { /* ... */ }
```

- `const val` в `companion object` уже доступен в Java как статическое поле.
- `@JvmOverloads` ставь на функции и конструкторы с параметрами по умолчанию, которые вызываются из Java. Для эволюции опубликованного API с новыми необязательными параметрами есть `@IntroducedAt` — он генерирует скрытые перегрузки по версиям (сверься с документацией своей версии Kotlin и не смешивай его с `@JvmOverloads`).
- `@Throws` обязателен, если Java-код ожидает поймать checked-исключение (например, `IOException`): в Kotlin checked-исключений нет, и без аннотации Java увидит метод без `throws`.
- `@JvmField` на изменяемом свойстве ломает инкапсуляцию: применяй для констант и DTO, которые читает Java.
- Для переименования аксессоров свойства используй `@get:JvmName`/`@set:JvmName`, а не `@JvmName` на самом свойстве.

## Nullability и платформенные типы

- Kotlin-типы `String` и `String?` в байткоде помечаются `@NotNull`/`@Nullable`; Java-вызывающий код видит эти аннотации, но компилятор Java их не проверяет.
- Java-типы без аннотаций в Kotlin — платформенные (`String!`): компилятор разрешает и `String`, и `String?`. Не подавляй предупреждения `!!`: сразу проверяй значение или аннотируй Java-API.
- Для Java-библиотек, использующих JSR-305 (`@Nonnull`, `@Nullable`), добавь компилятору `-Xjsr305=strict`, чтобы аннотации учитывались строго: `freeCompilerArgs.add("-Xjsr305=strict")`.
- На Kotlin-API, вызываемом из Java, ставь `@Nullable`/`@NonNull` (JetBrains или JSR-305), если Java-код должен видеть nullability явно; Kotlin-аннотации в байткоде уже есть, но сторонние инструменты читают стандартные.
- Не передавай `null` в Java-методы, которые его не ожидают: в Kotlin это может привести к `NullPointerException` уже внутри Java-кода.

## Вызовы Java из Kotlin

- Используй `use` для `Closeable`/`AutoCloseable`; не оставляй ручные `try/finally` без причины.
- SAM-преобразование работает для Java-интерфейсов: `executor.execute { ... }`, `Runnable { ... }`.
- Для Java-коллекций учитывай платформенные типы и мутабельность: `Collections.unmodifiableList(...)` в Kotlin остаётся `MutableList`, поэтому не полагайся на тип для защиты.
- `@JvmWildcard`/`@JvmSuppressWildcards` нужны, когда Kotlin-дженерики не совпадают с ожиданиями Java-API.
- Для фреймворков, которым нужны конструктор без аргументов, открытые классы или геттеры/сеттеры, используй плагины `kotlin("plugin.noarg")`, `kotlin("plugin.allopen")` или явные модификаторы; это касается JPA, Spring и подобных слоёв — не смешивай их настройки с общим кодом.

## Default-методы интерфейсов

- Методы интерфейса с реализацией по умолчанию в Kotlin компилируются в зависимости от режима `jvmDefault`. Управляй им через `compilerOptions { jvmDefault.set(JvmDefaultMode.NO_COMPATIBILITY) }` (аналог `-Xjvm-default=all`) или `JvmDefaultMode.ENABLE` (аналог `all-compatibility`).
- Не используй устаревший флаг `-Xjvm-default` напрямую — переведи на `jvmDefault` в `compilerOptions`.
- Если интерфейс реализуется в Java, проверь поведение default-методов на целевой версии JVM и с учётом режима.

## Проверка интеропа

- Добавь небольшой Java-тест (в `src/test/java`) на ключевые точки входа Kotlin-API: статические фабрики, перегрузки, checked-исключения, nullability.
- Компилируй Java и Kotlin вместе: `jvmTarget` Kotlin и `sourceCompatibility`/`targetCompatibility` Java должны совпадать.
- Для публичных библиотек проверяй `.api`-файлы (binary-compatibility-validator) и не меняй сигнатуры, на которые завязан Java-код.
- `value class` по умолчанию компилируется в невидимое для Java представление: конструктор и методы искажаются. Для Java-ориентированного API используй `@JvmExposeBoxed` или флаг `-Xjvm-expose-boxed` (сверься с документацией своей версии Kotlin) либо обычный класс-обёртку.

## Контрольный список

- [ ] Для Java-вызовов добавлены нужные `@JvmStatic`, `@JvmOverloads`, `@JvmField`, `@Throws`.
- [ ] Нет `!!` на платформенных типах из Java; nullability проверена или аннотирована.
- [ ] `internal` не используется как средство защиты от Java.
- [ ] `jvmTarget` Kotlin и Java совпадают, default-методы интерфейсов настроены через `jvmDefault`.
- [ ] Ключевые точки входа покрыты тестами из Java.
