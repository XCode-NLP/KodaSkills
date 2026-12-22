# JVM и производительность

Руководство по настройке памяти, выбору сборщика мусора, профилированию (JFR, async-profiler) и микробенчмаркам JMH.

Правило: сначала измеряй, потом меняй. Любая настройка JVM или оптимизация кода подтверждается профилем и повторными замерами в условиях, близких к нагрузочным.

## Память и контейнеры

- `-Xms` и `-Xmx` — начальный и максимальный размер heap. Для сервисов в контейнере задавай лимиты памяти и используй `-XX:MaxRAMPercentage` (например, 60–75%) вместо жёсткого `-Xmx`, если образ поддерживает осведомлённость о контейнере (включена по умолчанию в современных JDK).
- `-XX:MaxMetaspaceSize` — ограничение метапространства; следи за загрузкой классов.
- `-XX:+HeapDumpOnOutOfMemoryError` и `-XX:HeapDumpPath=/path` — дамп heap при `OutOfMemoryError` для разбора.
- Проверяй фактические параметры: `java -XX:+PrintFlagsFinal -version | grep -E 'MaxHeapSize|UseG1GC|UseZGC'`.
- Не задавай `-Xmx` больше лимита контейнера: процесс будет убит OOM-killer.
- `-XX:NativeMemoryTracking=summary` помогает разобрать потребление памяти вне heap (при небольшом замедлении); снимай `jcmd <pid> VM.native_memory summary`.

## Сборщики мусора

- G1 — сборщик по умолчанию в современных JDK и хороший выбор для большинства сервисов. Настраивай `-XX:MaxGCPauseMillis` осторожно: это цель, а не гарантия.
- ZGC и Shenandoah — для очень больших heap и требований к коротким паузам; проверь доступность и параметры в документации установленного JDK (названия флагов и режимы менялись между версиями).
- Parallel GC — для пакетных задач, где важна пропускная способность, а не паузы.
- Serial GC — для небольших утилит и ограниченных сред.
- Для диагностики включи логи GC:

```bash
java -Xlog:gc*:file=gc.log:time,uptime,level,tags -jar app.jar
```

- Не копируй флаги из старых руководств без проверки: часть флагов удалена или изменена.

## JFR (Java Flight Recorder)

JFR встроен в JDK и подходит для профилирования в продакшене с минимальными накладными расходами.

```bash
# Запись при старте приложения
java -XX:StartFlightRecording=filename=recording.jfr,settings=profile,duration=60s -jar app.jar

# Подключение к работающему процессу
jcmd <pid> JFR.start name=app settings=profile duration=60s filename=recording.jfr
jcmd <pid> JFR.dump name=app filename=recording.jfr

# Разбор записи
jfr summary recording.jfr
jfr print --events jdk.GarbageCollection,jdk.CPULoad recording.jfr
```

- Используй профили `default` (меньше нагрузка) и `profile` (подробнее).
- Смотри события GC, потребление CPU, аллокации, блокировки, долгие запросы.
- `jcmd <pid> help` и `jcmd <pid> <command>` дают доступ к диагностическим командам (`Thread.print`, `GC.heap_info`, `VM.info`).

## async-profiler

async-profiler строит профили CPU, аллокаций и блокировок с малой нагрузкой и график пламени (flame graph).

```bash
# Скачай и распакуй async-profiler под вашу платформу, затем:
asprof -d 30 -f profile.html <pid>
asprof -e alloc -d 30 -f alloc.html <pid>
asprof -e lock -d 30 -f lock.html <pid>
```

Или через агент при старте:

```bash
java -agentpath:/opt/async-profiler/lib/libasyncProfiler.so=start,event=cpu,file=profile.html -jar app.jar
```

- Проверь синтаксис и путь к библиотеке в документации установленной версии: интерфейс `asprof` и имена событий менялись.
- График пламени показывает, где тратится время; читай сверху вниз от корня к листьям, ищи широкие плато.
- Не используй профилирование как единственный источник истины без нагрузки, похожей на реальную.

## JMH

JMH — инструмент для корректных микробенчмарков на JVM. Обычный замер `System.nanoTime()` в цикле даёт неверные результаты из-за JIT-компиляции, удаления мёртвого кода и прогрева.

- Подключай `org.openjdk.jmh:jmh-core` и процессор аннотаций `org.openjdk.jmh:jmh-generator-annprocess`.
- Минимальный пример:

```java
import java.util.concurrent.TimeUnit;
import org.openjdk.jmh.annotations.Benchmark;
import org.openjdk.jmh.annotations.BenchmarkMode;
import org.openjdk.jmh.annotations.Fork;
import org.openjdk.jmh.annotations.Measurement;
import org.openjdk.jmh.annotations.Mode;
import org.openjdk.jmh.annotations.OutputTimeUnit;
import org.openjdk.jmh.annotations.Scope;
import org.openjdk.jmh.annotations.Setup;
import org.openjdk.jmh.annotations.State;
import org.openjdk.jmh.annotations.Warmup;

@BenchmarkMode(Mode.AverageTime)
@OutputTimeUnit(TimeUnit.NANOSECONDS)
@State(Scope.Thread)
@Warmup(iterations = 5, time = 1)
@Measurement(iterations = 10, time = 1)
@Fork(2)
public class JoinBenchmark {

    private String[] values;

    @Setup
    public void setUp() {
        values = new String[1000];
        for (int i = 0; i < values.length; i++) {
            values[i] = "value-" + i;
        }
    }

    @Benchmark
    public String join() {
        return String.join(",", values);
    }
}
```

- Используй `@State` (`Scope.Thread`/`Scope.Benchmark`/`Scope.Group`), `@Setup`/`@TearDown` с нужным `Level`.
- Для предотвращения удаления результата возвращай значение или используй `Blackhole`.
- Запускай через `mvn clean verify` с `jmh-generator-annprocess` или плагин JMH для Gradle; не запускай бенчмарки в IDE без изоляции.
- Сравнивай только замеры с одинаковой конфигурацией: JDK, флаги JVM, число потоков, `@Fork`.

## Типичные ошибки

- Оптимизация без профиля и без контрольного замера.
- Настройка `-Xmx` и GC «на глаз», без логов и метрик.
- Микробенчмарк без прогрева и с константными выражениями.
- Измерение в одном процессе с другими нагрузками; для честных замеров используй `@Fork`.
- Ожидание, что увеличение heap ускорит приложение, при проблемах с аллокациями или блокировками.

## Проверка результата

- [ ] До и после изменений есть замеры (время ответа, пропускная способность, паузы GC, аллокации).
- [ ] Профиль (JFR/async-profiler) указывает на реальную причину, а не на гипотезу.
- [ ] Параметры JVM согласованы с лимитами контейнера и проверены `PrintFlagsFinal`.
- [ ] Микробенчмарки оформлены на JMH с прогревом и форками.
