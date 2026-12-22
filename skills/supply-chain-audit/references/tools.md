# Инструменты проверки цепочки поставки

Выбирай инструменты по экосистеме, режиму работы и политике. Не ставь весь список. В режиме аудита используй уже доступные инструменты; установка и настройка относятся к режиму усиления защиты.

## Пакеты

| Инструмент | Тип | Назначение |
| --- | --- | --- |
| [Aikido SafeChain](https://github.com/AikidoSec/safe-chain) | OSS | обёртка над пакетными менеджерами, блокировка вредоносных пакетов |
| [GuardDog](https://github.com/DataDog/guarddog) | OSS | поиск вредоносных пакетов PyPI и npm |
| [Socket.dev](https://socket.dev/) | freemium | анализ пакетов и поведения зависимостей |
| [Semgrep Supply Chain](https://semgrep.dev/products/semgrep-supply-chain/) | freemium | SCA с учётом достижимости уязвимого кода |
| [Snyk Open Source](https://snyk.io/product/open-source-security-management/) | freemium | уязвимости зависимостей и предложения исправлений |
| [OWASP Dependency-Check](https://owasp.org/www-project-dependency-check/) | OSS | поиск известных уязвимостей в зависимостях |
| `npm audit`, `pnpm audit`, `pip-audit`, `uv pip audit`, `cargo audit` | встроенные или экосистемные | быстрая первичная проверка без внедрения новой платформы |

### Реестры и прокси

| Инструмент | Тип | Назначение |
| --- | --- | --- |
| [Artifactory](https://jfrog.com/artifactory/) | paid/OSS edition | универсальный репозиторий, proxy и контроль доступа |
| [Nexus Repository](https://www.sonatype.com/products/sonatype-nexus-repository) | paid/community | управление артефактами и проксирование |
| [Cloudsmith](https://cloudsmith.com/) | freemium | облачное управление артефактами |
| [Verdaccio](https://github.com/verdaccio/verdaccio) | OSS | лёгкий частный npm-реестр |
| [GitHub Packages](https://docs.github.com/en/packages) | freemium | реестр рядом с репозиториями GitHub |
| [Socket Firewall](https://docs.socket.dev/docs/socket-firewall-overview) | freemium | блокировка подозрительных пакетов на пути установки |
| [Sonatype Repository Firewall](https://www.sonatype.com/products/sonatype-repository-firewall) | paid | карантин подозрительных компонентов |

### SBOM

| Инструмент | Назначение |
| --- | --- |
| [Syft](https://github.com/anchore/syft) | SBOM для образов и файловых систем |
| [cdxgen](https://github.com/CycloneDX/cdxgen) | полиглотный генератор CycloneDX |
| [Trivy](https://github.com/aquasecurity/trivy) | уязвимости, конфигурация и SBOM |
| [Microsoft SBOM Tool](https://github.com/microsoft/sbom-tool) | общий генератор SBOM |

### Provenance

| Инструмент | Назначение |
| --- | --- |
| [Sigstore](https://docs.sigstore.dev/) | ключевая подпись и проверка артефактов |
| [npm provenance](https://docs.npmjs.com/generating-provenance-statements/) | SLSA provenance для npm через CI |
| [in-toto](https://in-toto.io/) | проверка целостности этапов поставки |

## Контейнеры

| Инструмент | Тип | Назначение |
| --- | --- | --- |
| [Grype](https://github.com/anchore/grype) | OSS | сканирование образов и SBOM |
| [Trivy](https://github.com/aquasecurity/trivy) | OSS | уязвимости, misconfiguration, секреты и SBOM |
| [Clair](https://github.com/quay/clair) | OSS | послойный анализ образов |
| [Docker Scout](https://docs.docker.com/scout/) | freemium | встроенный анализ Docker |
| [Snyk Container](https://docs.snyk.io/scan-with-snyk/snyk-container) | freemium | сканирование и рекомендации по базовому образу |

Подпись и политики:

| Инструмент | Назначение |
| --- | --- |
| [Cosign](https://github.com/sigstore/cosign) | подпись и проверка OCI-образов |
| [Notation](https://github.com/notaryproject/notation) | OCI-native подпись |
| [Kyverno](https://kyverno.io/) | Kubernetes admission-политики на YAML |
| [OPA Gatekeeper](https://github.com/open-policy-agent/gatekeeper) | политики Kubernetes на Rego |
| [Kubewarden](https://github.com/kubewarden/kubewarden) | политики на WebAssembly |

Реестры и базовые образы:

| Инструмент | Назначение |
| --- | --- |
| [Harbor](https://goharbor.io/) | частный реестр со сканированием и RBAC |
| [Alpine](https://hub.docker.com/_/alpine) | минимальный образ на musl |
| [Distroless](https://github.com/GoogleContainerTools/distroless) | минимальный образ без shell |
| [Wolfi](https://github.com/wolfi-dev) | glibc-oriented undistro |
| [Chainguard Images](https://images.chainguard.dev/) | усиленные образы и SBOM |
| [Hadolint](https://github.com/hadolint/hadolint) | линтер Dockerfile |
| [Dockle](https://github.com/goodwithtech/dockle) | проверка образа по рекомендациям CIS |

## GitHub Actions

| Инструмент | Назначение |
| --- | --- |
| [Zizmor](https://github.com/zizmorcore/zizmor) | статический анализ security-ошибок workflows |
| [actionlint](https://github.com/rhysd/actionlint) | синтаксис и типы workflows |
| [Harden Runner](https://github.com/step-security/harden-runner) | контроль сети и активности runner |
| [pin-github-action](https://app.stepsecurity.io/secureworkflow) | автоматический pinning actions |
| [OpenSSF Scorecard](https://scorecard.dev/) | оценка практик открытого проекта |
| [Dependabot](https://docs.github.com/en/code-security/dependabot) | обновления зависимостей и actions |
| [Renovate](https://github.com/renovatebot/renovate) | гибкие обновления, включая cooldown |

## IaC

| Инструмент | Назначение |
| --- | --- |
| [Checkov](https://github.com/bridgecrewio/checkov) | Terraform, CloudFormation, Kubernetes и другие конфигурации |
| [tflint](https://github.com/terraform-linters/tflint) | линтинг Terraform |
| [Trivy](https://github.com/aquasecurity/trivy) | misconfiguration IaC вместе с другими проверками |
| [KICS](https://github.com/Checkmarx/kics) | широкий набор IaC-запросов |
| [Terrascan](https://github.com/tenable/terrascan) | IaC-анализ на OPA |
| [OPA](https://www.openpolicyagent.org/) | общий движок политик на Rego |
| [Sentinel](https://developer.hashicorp.com/sentinel) | политики в экосистеме HashiCorp |
| [Atlantis](https://github.com/runatlantis/atlantis) | PR-процесс plan/apply |
| [OpenTofu](https://opentofu.org/) | открытая ветка Terraform-совместимого инструмента |
| [Crossplane](https://github.com/crossplane/crossplane) | управление инфраструктурой через Kubernetes |
| [Spacelift](https://spacelift.io/), [env0](https://www.env0.com/), [Firefly](https://www.firefly.ai/) | оркестрация, политики и drift |

## AI/ML

| Инструмент | Назначение |
| --- | --- |
| [Picklescan](https://github.com/mmaitre314/picklescan) | подозрительные операции в pickle |
| [ModelScan](https://github.com/protectai/modelscan) | сканирование сериализованных моделей |
| [Fickling](https://github.com/trailofbits/fickling) | статический анализ и декомпиляция pickle |
| [SafeTensors](https://github.com/huggingface/safetensors) | формат тензоров без произвольного кода |
| [ONNX](https://onnx.ai/) | переносимый формат моделей |
| [HiddenLayer](https://www.hiddenlayer.com/) | платформенный анализ и защита моделей |
| [Prisma AIRS](https://www.paloaltonetworks.com/prisma/prisma-ai-runtime-security) | защита AI-приложений и моделей |

## Расширения IDE

| Инструмент | Назначение |
| --- | --- |
| [osquery](https://github.com/osquery/osquery) | инвентаризация расширений и процессов на конечных устройствах |
| [Santa](https://santa.dev/) | контроль запуска бинарников на macOS |
| [VS Code Profiles](https://code.visualstudio.com/docs/configure/profiles) | стандартизированные наборы расширений |
| [Dev Containers](https://containers.dev/) | изолированное окружение разработки |
| [GitHub Codespaces](https://github.com/features/codespaces) | облачные рабочие среды |
| [Gitpod](https://gitpod.io/) | облачные среды разработки |
| [DevPod](https://devpod.sh/) | открытая альтернатива Codespaces |
| [Coder](https://coder.com/) | собственные удалённые среды разработки |

## Секреты и подпись

| Инструмент | Назначение |
| --- | --- |
| [GitHub Secret Scanning](https://docs.github.com/en/code-security/secret-scanning/introduction/about-secret-scanning) | поиск секретов и push protection |
| [Betterleaks](https://github.com/betterleaks/betterleaks) | локальное сканирование дерева, истории и staged-файлов |
| [pre-commit](https://pre-commit.com/) | запуск проверок перед коммитом |
| [Git SSH signing](https://docs.github.com/en/authentication/managing-commit-signature-verification/about-commit-signature-verification) | подпись существующим SSH-ключом |
| [GPG signing](https://docs.github.com/en/authentication/managing-commit-signature-verification/signing-commits) | классическая подпись |
| [gitsign](https://github.com/sigstore/gitsign) | keyless-подпись через Sigstore |
| [Vault](https://www.vaultproject.io/) | динамические секреты и управление доступом |
| [AWS Secrets Manager](https://aws.amazon.com/secrets-manager/) | секреты AWS и ротация поддерживаемых сервисов |
| [1Password Developer](https://developer.1password.com/) | секреты для разработчиков и CI |
| [Infisical](https://github.com/Infisical/infisical) | управление секретами с открытым ядром |

## Как выбрать минимальный набор

Для небольшого проекта начни с:

1. нативного аудита пакетного менеджера;
2. lockfile и frozen-режима в CI;
3. Hadolint и Grype, если есть контейнеры;
4. Zizmor и actionlint, если есть GitHub Actions;
5. Checkov или tflint, если есть IaC;
6. Picklescan/ModelScan, если загружаются модели;
7. сканирования секретов в дереве и истории.

Добавляй SBOM, подпись, admission control, runtime-мониторинг и централизованную платформу по мере роста рисков. Инструмент должен давать понятный сигнал и владельца исправления, иначе он только увеличивает шум.
