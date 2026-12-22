# CLI-приложения на Rust

Руководство по быстрому созданию консольных приложений: выбор библиотеки, структура команд и флагов, конфигурация, сигналы, коды выхода, автодополнение, тестирование и сборка. API библиотек сверяй с версией в `Cargo.toml` и их документацией.

## Выбор подхода

| Задача | Инструмент |
|---|---|
| Утилита с одним-двумя флагами | ручной разбор `std::env::args` или `lexopt` |
| Несколько команд, флаги, справка, версия, автодополнение | `clap` с `derive` |
| Минимальный парсер аргументов с Derive | `argh` |
| Сложная конфигурация и вложенные команды | `clap` или `bpaf` |

Не подключай `clap` ради одного флага: ручной разбор проще и не требует зависимостей. Для большинства CLI `clap` — распространённый выбор: он даёт подкоманды, `--help`, `--version`, проверку значений и генерацию дополнений.

Версии зависимостей фиксируй через `cargo add <crate>@<версия>` и коммить `Cargo.lock`. В CI не используй плавающие версии и `cargo install ...@latest`.

## Структура проекта

```
.
├── src/
│   ├── main.rs          # тонкая точка входа
│   ├── cli.rs           # Cli, Commands, Args
│   └── commands/
│       ├── mod.rs
│       ├── serve.rs
│       └── check.rs
├── tests/
│   └── cli.rs           # тесты через assert_cmd
├── Cargo.toml
└── Cargo.lock
```

Держи `main` тонким: разбор аргументов, настройка логирования, вызов команды, вывод ошибки и код выхода. Команды возвращают `Result` и не вызывают `std::process::exit` внутри логики — так их проще тестировать.

## `clap` с derive

```rust
use clap::{Parser, Subcommand, ValueEnum};

#[derive(Parser, Debug)]
#[command(name = "app", version, about = "Краткое описание приложения")]
#[command(propagate_version = true)]
struct Cli {
    /// Уровень подробности логирования
    #[arg(short, long, global = true, action = clap::ArgAction::Count)]
    verbose: u8,

    #[command(subcommand)]
    command: Commands,
}

#[derive(Subcommand, Debug)]
enum Commands {
    /// Запустить сервер
    Serve(ServeArgs),
    /// Проверить конфигурацию
    Check {
        /// Путь к файлу конфигурации
        #[arg(short, long)]
        config: std::path::PathBuf,
    },
}

#[derive(clap::Args, Debug)]
struct ServeArgs {
    /// Адрес прослушивания
    #[arg(long, default_value = "127.0.0.1:8080")]
    addr: String,

    /// Формат вывода
    #[arg(long, value_enum, default_value_t = OutputFormat::Text)]
    format: OutputFormat,

    /// Токен доступа (не передавайте секреты в аргументах!)
    #[arg(long, env = "APP_TOKEN", hide_env_values = true)]
    token: Option<String>,
}

#[derive(Clone, Copy, Debug, ValueEnum)]
enum OutputFormat {
    Text,
    Json,
}
```

- `#[command(version, about)]` включает `--version` и `--help`; версию можно переопределить через `#[command(version = env!("CARGO_PKG_VERSION"))]`.
- `global = true` делает флаг доступным во всех подкомандах (например, `--verbose`).
- `#[arg(env = "...")]` читает значение из окружения; `hide_env_values = true` не показывает его в справке. Для секретов лучше не использовать аргументы вовсе: они видны в `ps` и истории оболочки.
- `value_enum` и `value_parser` проверяют значения на этапе разбора; для чисел используй `clap::value_parser!(u16).range(1..)`.
- `#[arg(long, value_name = "FILE")]` делает справку понятнее.
- Для повторяемых флагов используй `Vec<T>`, для счётчика — `ArgAction::Count`, для булевых — `ArgAction::SetTrue`/`SetFalse`.
- `#[command(subcommand)]` и `#[derive(Subcommand)]` дают вложенные команды; для аргументов подкоманды используй `#[derive(Args)]`.

Точка входа:

```rust
use clap::Parser;
use std::process::ExitCode;

use crate::cli::{Cli, Commands};
use crate::commands;

fn main() -> ExitCode {
    let cli = Cli::parse();

    let level = match cli.verbose {
        0 => tracing::Level::INFO,
        1 => tracing::Level::DEBUG,
        _ => tracing::Level::TRACE,
    };
    tracing_subscriber::fmt()
        .with_max_level(level)
        .with_writer(std::io::stderr)
        .init();

    match run(cli) {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("ошибка: {err:#}");
            ExitCode::FAILURE
        }
    }
}

fn run(cli: Cli) -> anyhow::Result<()> {
    match cli.command {
        Commands::Serve(args) => commands::serve::run(args),
        Commands::Check { config } => commands::check::run(&config),
    }
}
```

- `Cli::parse()` при ошибке разбора сам печатает сообщение в `stderr` и завершает процесс с кодом `2`. Для тестируемости используй `Cli::try_parse_from`.
- Ошибки выполнения печатай в `stderr` и возвращай `ExitCode::FAILURE` (`1`); не используй `panic!` как способ выйти с ошибкой.
- Для асинхронного CLI используй `#[tokio::main] async fn main() -> ExitCode` и обрабатывай ошибку так же.
- Логи направляй в `stderr`, данные — в `stdout`; это позволяет использовать вывод в конвейерах.

## Автодополнение и документация

```rust
use clap::CommandFactory;
use clap_complete::{generate, Shell};

fn print_completions<G: clap_complete::Generator>(gen: G, cmd: &mut clap::Command) {
    let mut out = std::io::stdout();
    generate(gen, cmd, cmd.get_name().to_string(), &mut out);
}

// В подкоманде completion:
let mut cmd = Cli::command();
print_completions(Shell::Bash, &mut cmd);
```

- `clap_complete` генерирует дополнения для bash, zsh, fish, PowerShell и Elvish; добавь подкоманду `completion`.
- `clap_mangen` генерирует man-страницы; подключай, если проект их распространяет.
- Справка должна быть понятной без чтения исходников: описывай назначение команды, аргументов и примеры в `after_help`.

## Конфигурация

- Порядок источников: аргументы командной строки → переменные окружения → файл конфигурации → значения по умолчанию. Отражай это в справке.
- Для файлов используй `figment` или `config`; для путей — `directories` или `dirs` (каталог конфигурации пользователя), не хардкодь домашний каталог.
- Не загружай `.env` автоматически в продакшене: это может подменить переменные окружения неожиданным образом. Если `.env` нужен для разработки, подключай его явно и только в dev-режиме.
- Проверяй конфигурацию при старте и сообщай, какой именно параметр некорректен.

## Сигналы и завершение

- Для синхронного CLI используй `signal-hook` или `ctrlc`; для асинхронного — `tokio::signal::ctrl_c()` и `tokio::signal::unix::signal(SignalKind::terminate())`.
- По `SIGINT`/`SIGTERM` завершай работу корректно: закрывай файлы, отменяй задачи, возвращай ненулевой код, если операция прервана.
- Не игнорируй сигналы и не оставляй временные файлы; удаляй их в `Drop` или по завершении.
- Для долгих операций показывай прогресс через `indicatif`, но не засоряй `stdout` при перенаправлении вывода: проверяй `IsTerminal`.

## Цвета и интерактивность

- Проверяй, является ли поток терминалом (`std::io::IsTerminal`), и отключай цвета и прогресс-бары при перенаправлении.
- Уважай переменные `NO_COLOR`, `CLICOLOR`, `TERM=dumb`; для цветов используй `owo-colors` или `anstream`.
- Для интерактивных вопросов используй `dialoguer` или `inquire`, но предусмотри неинтерактивный режим с флагами для автоматизации.
- Не требуй интерактивного ввода в CI и скриптах; при отсутствии TTY возвращай ошибку с понятным сообщением.

## Тестирование

```rust
use assert_cmd::Command;
use predicates::prelude::*;

#[test]
fn check_reports_missing_config() {
    let mut cmd = Command::cargo_bin("app").unwrap();
    cmd.args(["check", "--config", "missing.toml"])
        .assert()
        .failure()
        .code(1)
        .stderr(predicate::str::contains("не удалось прочитать"));
}
```

- `assert_cmd` и `predicates` проверяют код выхода, `stdout` и `stderr`; для снимков справки и вывода используй `trycmd`.
- `Cli::try_parse_from` позволяет тестировать разбор аргументов без запуска процесса.
- Временные файлы и каталоги создавай через `tempfile`.
- Проверяй `--help` и `--version`: они должны работать без сети, конфигурации и побочных эффектов.

## Сборка и распространение

```sh
cargo build --release --locked
cargo install --path . --locked
```

- Для установки пользователям используй `cargo install --locked` или готовые бинарники из релизов; версия должна быть зафиксирована.
- `cargo-dist` помогает собрать бинарники для нескольких платформ, архивы и установщики; `cargo-release` — управлять версиями и тегами.
- Кросс-компиляция: `cross` или `cargo-zigbuild`; проверяй бинарники на целевых платформах.
- Не коммить собранные бинарники; каталог `target/` и `bin/` добавь в `.gitignore`.

## Чек-лист

- [ ] Библиотека выбрана по задаче; для простой утилиты нет лишней зависимости.
- [ ] Версии зависимостей зафиксированы в `Cargo.toml` и `Cargo.lock`.
- [ ] `main` тонкий, команды возвращают `Result`, коды выхода корректны.
- [ ] `--help` и `--version` работают без побочных эффектов; версия берётся из пакета.
- [ ] Секреты не передаются аргументами и не попадают в логи и справку.
- [ ] Сигналы обработаны, временные файлы удаляются, цвета и прогресс учитывают TTY.
- [ ] Есть тесты разбора аргументов, ошибок и кодов выхода; `cargo test` и `cargo clippy` проходят.
