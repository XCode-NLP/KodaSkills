# Конфигурация пакетных менеджеров

Примеры ниже — отправные точки. Применяй только подходящую экосистему, сверяй с установленной версией и проверяй сборку. Не копируй выдуманные версии и hash: lockfile и контрольные суммы должны быть созданы реальным инструментом.

## Общие правила

- фиксируй точные версии там, где нужна воспроизводимость;
- коммить lockfile для приложений;
- в CI используй frozen/locked-режим;
- установку по сети выполняй только в режиме усиления защиты;
- разделяй установку зависимостей и выполнение тестов;
- не включай lifecycle-скрипты целиком, если можно разрешить отдельные доверенные пакеты;
- cooldown и проверка свежего релиза дополняют, но не заменяют ревью.

## npm

`.npmrc`:

```ini
ignore-scripts=true
save-exact=true
package-lock=true
audit=true
```

Для scoped private registry добавь настройку:

```ini
@yourorg:registry=https://npm.pkg.github.com
```

`package.json`:

```json
{
  "dependencies": {
    "express": "4.21.2",
    "lodash": "4.17.21"
  }
}
```

После `ignore-scripts=true` определи пакеты, которым действительно нужна установка native-компонентов. Способ разрешения зависит от пакетного менеджера и его версии. Не отменяй глобальный запрет ради одного пакета.

В CI:

```bash
npm ci --ignore-scripts
npm audit --audit-level=high
```

`npm ci` требует синхронного lockfile. Если сборке нужны скрипты конкретного пакета, восстанови только их безопасным поддерживаемым способом.

## pnpm

`.npmrc`:

```ini
ignore-scripts=true
save-exact=true
frozen-lockfile=true
strict-peer-dependencies=true
```

В pnpm-workspace.yaml для поддерживаемых версий можно разрешить сборку отдельных зависимостей:

```yaml
onlyBuiltDependencies:
  - esbuild
  - sharp
  - bcrypt
```

В CI:

```bash
pnpm install --frozen-lockfile
pnpm audit --audit-level=high
```

Проверяй фактические настройки против документации установленной мажорной версии pnpm.

## Yarn 4 / Berry

`.yarnrc.yml`:

```yaml
defaultSemverRangePrefix: ""
enableStrictSettings: true
enableScripts: false
checksumBehavior: throw
```

Используй immutable install в CI, если это соответствует принятой в проекте команде. Проверь, какие зависимости требуют postinstall, и разрешай их через поддерживаемый механизм Yarn, а не отключением защиты целиком.

## Python: pip

`pip.conf`:

```ini
[global]
require-hashes = true
index-url = https://pypi.org/simple
no-cache-dir = true

[install]
no-build-isolation = false
```

`requirements.txt`:

```text
# Создаётся pip-compile --generate-hashes из requirements.in
flask==3.1.0 \
    --hash=sha256:<реальный-hash> \
    --hash=sha256:<реальный-hash>
requests==2.32.3 \
    --hash=sha256:<реальный-hash>
```

С `require-hashes` нельзя оставлять фиктивные примеры вместо настоящих hash. Создавай файл инструментом:

```bash
pip install pip-tools
pip-compile --generate-hashes \
  --output-file=requirements.txt requirements.in
pip install --require-hashes -r requirements.txt
```

## Python: uv

```bash
uv lock
uv sync --frozen
uv pip audit
```

Проверь, что `uv.lock` попадает в систему контроля версий. Команду аудита используй только если она поддерживается установленной версией.

## Go

`go.sum` уже фиксирует криптографические суммы модулей. Для приватных модулей:

```bash
export GOPRIVATE="yourorg.com/*"
export GOPROXY="https://proxy.yourorg.com,https://proxy.golang.org,direct"
```

Проверка и vendor:

```bash
go mod verify
go mod tidy
go mod verify
go mod vendor
```

Режим vendor делает сборку более герметичной, но увеличивает репозиторий. Примени его только после проверки требований проекта. Не отключай проверку checksum database.

## Ruby / Bundler

`.bundle/config`:

```yaml
BUNDLE_FROZEN: "1"
BUNDLE_DISABLE_EXEC_LOAD: "1"
```

Gemfile:

```ruby
gem 'rails', '= 7.2.2'
gem 'puma', '= 6.5.0'
```

Коммить `Gemfile.lock`, в CI используй frozen/deployment-режим. Проверяй, что точные версии существуют и совместимы.

## Rust / Cargo

Для приложений коммить `Cargo.lock`. Для библиотек решение зависит от политики проекта.

```bash
cargo install cargo-audit
cargo audit
cargo audit --deny warnings
```

## Java / Maven

Запрети плагины без версий и snapshot-зависимости:

```xml
<plugin>
  <groupId>org.apache.maven.plugins</groupId>
  <artifactId>maven-enforcer-plugin</artifactId>
  <version>3.5.0</version>
  <executions>
    <execution>
      <id>enforce-versions</id>
      <goals>
        <goal>enforce</goal>
      </goals>
      <configuration>
        <rules>
          <requirePluginVersions/>
          <bannedDependencies>
            <excludes>
              <exclude>*:*:*-SNAPSHOT</exclude>
            </excludes>
          </bannedDependencies>
        </rules>
      </configuration>
    </execution>
  </executions>
</plugin>
```

## Gradle

Создай метаданные проверки:

```bash
gradle --write-verification-metadata sha256
```

Проверь `gradle/verification-metadata.xml` и коммить его. Не удаляй записи только потому, что сборка не прошла: сначала выясни происхождение артефакта.

## Общие CI-проверки

### Изменение lockfile без изменения манифеста

```yaml
- name: Check lockfile provenance
  run: |
    if git diff --name-only origin/main | grep -q "package-lock.json"; then
      if ! git diff --name-only origin/main | grep -q "package.json"; then
        echo "::error::Lockfile changed without package.json change"
        exit 1
      fi
    fi
```

Это эвристика, а не универсальное правило: обновления lockfile могут быть намеренными. В таком случае требуется явное объяснение и ревью.

### Cooldown

Renovate:

```json
{
  "extends": ["config:recommended"],
  "minimumReleaseAge": "3 days"
}
```

Socket Firewall, Aikido SafeChain или собственный контроль возраста пакета могут использоваться для поддерживаемых экосистем. Не передавай установщик из сети напрямую в shell без проверки.

## Проверка после настройки

- lockfile обновлён штатно и просмотрен;
- чистая установка воспроизводится;
- тесты и сборка проходят;
- install-скрипты действительно ограничены;
- private scope не разрешается из публичного реестра;
- cooldown не мешает срочным security-обновлениям без контролируемого исключения;
- SBOM и отчёты сканеров сохранены как артефакты CI.
