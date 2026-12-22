# Непрерывная интеграция Rust-проектов

Руководство по CI для Rust: проверки, матрица версий и платформ, кэширование, безопасность пайплайна и выпуск. В примерах показан GitHub Actions; для GitLab CI и других систем используй те же команды.

## Базовый пайплайн

```yaml
name: ci

on:
  push:
    branches: [main]
  pull_request:

permissions:
  contents: read

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: dtolnay/rust-toolchain@stable
        with:
          components: rustfmt, clippy

      - uses: Swatinem/rust-cache@v2

      - name: Format
        run: cargo fmt --all -- --check

      - name: Clippy
        run: cargo clippy --workspace --all-targets --all-features -- -D warnings

      - name: Test
        run: cargo test --workspace --all-features --locked

      - name: Doc tests
        run: cargo test --workspace --doc --locked

      - name: Docs
        run: RUSTDOCFLAGS="-D warnings" cargo doc --workspace --no-deps --locked
```

- Закрепляй действия по SHA, а не по тегу: `uses: actions/checkout@<полный-sha> # v4`. Теги могут быть переписаны.
- `permissions: contents: read` — минимальные права по умолчанию; расширяй только для публикации.
- `--locked` гарантирует, что CI использует закоммиченный `Cargo.lock` и падает при расхождении.
- `cargo fmt --all -- --check` проверяет форматирование без изменения файлов.
- `cargo clippy --workspace --all-targets --all-features -- -D warnings` проверяет все цели и функции.
- `cargo test --workspace --all-features` запускает модульные и интеграционные тесты; `cargo test --doc` — документационные примеры.
- `RUSTDOCFLAGS="-D warnings"` превращает предупреждения rustdoc в ошибки.

## Матрица версий и платформ

```yaml
strategy:
  fail-fast: false
  matrix:
    rust: [stable, beta, "1.85"]
    os: [ubuntu-latest, windows-latest, macos-latest]
```

- Обязательно проверяй `stable` и MSRV из `Cargo.toml`; `beta` и `nightly` — по желанию, но не блокируй ими релиз.
- Для библиотек проверяй минимальную версию (`rust-version`) отдельным заданием: `cargo +1.85 check --workspace --all-features`.
- Для платформенного кода добавляй матрицу ОС; для кросс-компиляции — цели и `cross`/`cargo-zigbuild`.
- Для функций используй `cargo hack --feature-powerset check` или явную матрицу, если комбинации влияют на поведение.
- Не используй `continue-on-error` для обязательных проверок: это скрывает поломки.

## Дополнительные проверки

```yaml
      - name: Install tools
        run: |
          cargo install --locked cargo-audit cargo-deny cargo-nextest

      - name: Audit
        run: cargo audit

      - name: Deny
        run: cargo deny check

      - name: Nextest
        run: cargo nextest run --workspace --all-features --locked
```

- `cargo audit` проверяет известные уязвимости по `Cargo.lock`; `cargo deny check` — лицензии, запреты, источники и advisories. Конфигурация `deny.toml` должна быть в репозитории.
- `cargo nextest` быстрее и информативнее стандартного раннера; документационные тесты он не запускает, поэтому `cargo test --doc` оставляй отдельно.
- `cargo semver-checks check-release` сравнивает публичный API с опубликованной версией; запускай для библиотек перед релизом.
- `cargo vet` и `cargo supply-chain` помогают организовать аудит зависимостей; фиксируй результаты в репозитории.
- `cargo llvm-cov --workspace --all-features --lcov --output-path lcov.info` даёт покрытие; не делай процент единственным критерием качества.
- `cargo machete` и `cargo udeps` ищут неиспользуемые зависимости; запускай периодически, а не только на релизе.

## Кэширование и ускорение

- `Swatinem/rust-cache@v2` кэширует `~/.cargo` и `target/` с учётом `Cargo.lock` и тулчейна; не кэшируй `target/` вручную между разными версиями Rust.
- `sccache` полезен в больших монорепозиториях; настрой `RUSTC_WRAPPER=sccache` и общий кэш для команды.
- Разделяй задания по назначению (format/clippy, test, docs, audit), чтобы быстрые проверки падали раньше долгих.
- Не устанавливай инструменты на каждом запуске без кэша: используй готовые образы или закреплённые версии с `cargo install --locked --version`.
- Для больших рабочих областей рассматривай `cargo nextest` и инкрементальную сборку, но не отключай проверки ради скорости.

## Безопасность пайплайна

- Закрепляй GitHub Actions по SHA и проверяй обновления вручную; не используй `@main` и `@latest`.
- Не передавай секреты в задачи, выполняемые на fork-пулл-реквестах; помни, что `pull_request_target` даёт доступ к секретам и коду из PR одновременно.
- Не выполняй `cargo install` и `cargo run` из недоверенных источников; `build.rs` и процедурные макросы выполняются при сборке.
- Ограничивай `permissions` и используй окружения с обязательным согласованием для публикации.
- Не выводи секреты в логи; маскируй значения и не передавай их через аргументы командной строки.
- Проверяй `Cargo.lock` и `deny.toml` в ревью: изменение зависимостей — часть проверки безопасности.

## Выпуск

- Для библиотек публикуй из чистого checkout после прохождения CI: `cargo publish --dry-run`, затем `cargo publish`.
- Для бинарников используй `cargo-dist` или `cargo-release`: они собирают архивы, контрольные суммы и установщики для платформ.
- Кросс-сборка: `cross build --release --target <target>` или `cargo zigbuild`; проверяй бинарники на целевых платформах.
- Прикладывай SBOM (`cargo cyclonedx`) и контрольные суммы; для релизов с provenance используй возможности платформы.
- Не публикуй артефакты с незакоммиченными изменениями и не перезаписывай существующие версии; для исправления выпускай новую версию.

## Пример `deny.toml`

```toml
[advisories]
yanked = "deny"

[licenses]
allow = ["MIT", "Apache-2.0", "BSD-3-Clause", "ISC"]

[bans]
multiple-versions = "warn"
wildcards = "deny"

[sources]
unknown-registry = "deny"
unknown-git = "deny"
```

- Список лицензий и запретов согласуй с политикой организации; не отключай проверки глобально.
- `multiple-versions = "warn"` помогает заметить дубли, но не ломает сборку; для критичных проектов можно ужесточить.
- `unknown-git = "deny"` запрещает зависимости из неизвестных git-источников; разрешённые указывай явно.

## Чек-лист

- [ ] CI использует `--locked`, проверяет формат, clippy, тесты, документацию и документационные примеры.
- [ ] Матрица покрывает `stable`, MSRV и целевые платформы; функции проверяются отдельно.
- [ ] `cargo audit`, `cargo deny` и `cargo semver-checks` настроены и проходят.
- [ ] Действия закреплены по SHA, права минимальны, секреты недоступны недоверенным PR.
- [ ] Кэш настроен по тулчейну и `Cargo.lock`; инструменты закреплены по версиям.
- [ ] Выпуск воспроизводим: чистый checkout, контрольные суммы, SBOM, без перезаписи версий.
