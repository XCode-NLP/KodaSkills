# Сеть, firewall и диагностика соединений

Руководство описывает осмотр сетевых интерфейсов, настройку DNS и прокси, firewall и `pf`, диагностику Wi-Fi, VPN, просмотр соединений и портов.

## Шаг 1. Осмотри интерфейсы и маршруты

```sh
ifconfig -a
ifconfig en0
networksetup -listallnetworkservices
networksetup -listallhardwareports
networksetup -getinfo "Wi-Fi"
ipconfig getifaddr en0
scutil --nwi
netstat -rn
route -n get default
```

- `networksetup -listallhardwareports` сопоставляет имя сервиса (`Wi-Fi`, `Ethernet`) и устройство (`en0`, `en1`). Не угадывай интерфейс: на разных Mac он может отличаться.
- `ifconfig` показывает адреса, маску, статус `active`/`inactive`, MTU и счётчики ошибок. `ipconfig getifaddr en0` печатает текущий IPv4-адрес, `ipconfig getsummary en0` — сводку DHCP.
- `scutil --nwi` показывает сетевую достижимость и активные интерфейсы, `route -n get default` — маршрут по умолчанию и интерфейс, через который идёт трафик.
- Изменение маршрутов (`route add`, `route delete`) требует root и может разорвать сеть; применяй только осознанно и не сохраняй такие команды в автозагрузке без необходимости.

## Шаг 2. Настрой DNS

```sh
scutil --dns
networksetup -getdnsservers "Wi-Fi"
sudo networksetup -setdnsservers "Wi-Fi" 1.1.1.1 9.9.9.9
sudo networksetup -setdnsservers "Wi-Fi" Empty
dscacheutil -q host -a name example.com
dig example.com
nslookup example.com
```

- `scutil --dns` показывает резолверы по порядку, домены поиска и scoped-резолверы для отдельных доменов. Смотри, какой резолвер реально используется, а не только настройки интерфейса.
- `networksetup -setdnsservers` меняет DNS для сервиса; `Empty` возвращает автоматические DNS от DHCP. Команда требует прав администратора и влияет на систему.
- `/etc/hosts` и каталог `/etc/resolver/` (файлы с описанием DNS для отдельных доменов) требуют `sudo` для изменения. После правки проверь синтаксис и сбрось кэш.
- Сброс кэша DNS:

```sh
sudo dscacheutil -flushcache
sudo killall -HUP mDNSResponder
```

- `dig`, `nslookup` и `host` проверяют DNS напрямую, минуя системный кэш; если `dig` работает, а приложение нет — проверь `scutil --dns` и кэш.

## Шаг 3. Проверь прокси

```sh
scutil --proxy
networksetup -getwebproxy "Wi-Fi"
networksetup -getsecurewebproxy "Wi-Fi"
networksetup -getsocksfirewallproxy "Wi-Fi"
networksetup -getproxyautodiscovery
```

- `scutil --proxy` показывает итоговую конфигурацию прокси, включая PAC-файл и исключения. GUI-приложения используют системные настройки, а CLI-утилиты — переменные окружения `http_proxy`, `https_proxy`, `all_proxy`, `no_proxy`; это разные источники.
- Настройка прокси для сервиса: `sudo networksetup -setwebproxy "Wi-Fi" host port`, `sudo networksetup -setsecurewebproxy "Wi-Fi" host port`, `sudo networksetup -setsocksfirewallproxy "Wi-Fi" host port`; выключение — `-setwebproxystate "Wi-Fi" off` и аналогичные.
- Не передавай логин и пароль прокси в командной строке без необходимости: они попадают в историю и список процессов. Для аутентификации используй интерактивный ввод или менеджер секретов.
- Для проверки обхода прокси используй `curl --noproxy '*'` и сравнивай с обычным запросом.

## Шаг 4. Посмотри соединения и порты

```sh
lsof -nP -iTCP -sTCP:LISTEN
lsof -nP -iTCP:8080
sudo lsof -i :443
netstat -an
nettop -P -L 1
nettop -m tcp -p Safari
```

- `lsof -nP -iTCP -sTCP:LISTEN` показывает слушающие TCP-порты и процессы; `-n` отключает преобразование адресов в имена, `-P` — портов в имена сервисов. Для портов ниже 1024 и чужих процессов может понадобиться `sudo`.
- `netstat -an` выводит сокеты и состояния; `netstat -anv` добавляет подробности. Для поиска конкретного порта удобнее `lsof`.
- `nettop` показывает сетевую активность по процессам и соединениям: `-P` оставляет только сводку по процессам, `-L <число>` выводит CSV с указанным числом сэмплов, `-p <pid|имя>` фильтрует процесс, `-m tcp|udp|route` выбирает режим. `nettop` может требовать прав для чужих процессов.
- Не убивай процесс, занявший порт, без понимания, что это за служба: сначала `ps -p <pid> -o pid,ppid,user,command` и `lsof -p <pid>`.

## Шаг 5. Проверь firewall

```sh
/usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate
/usr/libexec/ApplicationFirewall/socketfilterfw --getstealthmode
/usr/libexec/ApplicationFirewall/socketfilterfw --listapps
/usr/libexec/ApplicationFirewall/socketfilterfw --getallowsigned
sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate on
sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setstealthmode on
```

- Встроенный Application Firewall управляет входящими соединениями для приложений. `--getglobalstate` показывает, включён ли он; `--listapps` — список добавленных приложений; `--getallowsigned` — автоматическое разрешение подписанным приложениям.
- `--setstealthmode on` запрещает отвечать на непрошеные запросы (например, на ping и probe). Это полезно на ноутбуках, но может мешать диагностике.
- Включай firewall на всех рабочих машинах. Не отключай его для «чтобы работало»: добавь нужное приложение через `--add <путь>` или разреши соединение в настройках.

Пакетный фильтр `pf`:

```sh
sudo pfctl -s info
sudo pfctl -sr
sudo pfctl -sa
sudo pfctl -f /etc/pf.conf
sudo pfctl -e
```

- Правила `pf` хранятся в `/etc/pf.conf` и подключаемых файлах/якорях. Перед изменением скопируй конфигурацию и проверь синтаксис; ошибка в `pf.conf` может отрезать доступ к сети или заблокировать удалённое управление.
- `pfctl -s info` показывает состояние, `pfctl -sr` — активные правила, `pfctl -sa` — всё состояние, включая таблицы и счётчики.
- Не отключай `pf` и не сбрасывай правила на продакшене без плана возврата. Для временных правил используй отдельный якорь и не правь основной файл без резервной копии.
- Изменения `pf` не сохраняются между перезагрузками автоматически: для постоянного применения нужен LaunchDaemon или профиль конфигурации, а не ручной запуск `pfctl`.

## Шаг 6. Диагностируй Wi-Fi

```sh
sudo wdutil info
sudo wdutil diagnose -f /tmp/wifi-diag
system_profiler SPAirPortDataType
networksetup -getairportpower en0
```

- `wdutil` — основной инструмент диагностики Wi-Fi в современных версиях macOS. `sudo wdutil info` показывает состояние интерфейса, канал, скорость, шум, безопасность и события роуминга; `sudo wdutil diagnose -f <каталог>` собирает расширенный отчёт.
- Утилита `airport` устарела в macOS 14.4 и удалена в новых версиях; не используй её в новых сценариях. Если она ещё есть в системе, не полагайся на её вывод.
- В новых версиях macOS имя сети (SSID) и BSSID могут скрываться (`<redacted>`) без разрешения «Службы геолокации» для приложения или терминала. Это ожидаемое поведение, а не ошибка Wi-Fi.
- `networksetup -getairportpower en0` показывает состояние Wi-Fi; включение и выключение — `sudo networksetup -setairportpower en0 on|off`. Имя интерфейса уточни через `networksetup -listallhardwareports`.
- Для проблем с подключением проверь: активен ли интерфейс, получен ли IP (`ipconfig getifaddr en0`), есть ли DNS (`scutil --dns`), проходит ли ping шлюза (`route -n get default`).

## Шаг 7. Проверяй доступность и трафик

```sh
ping -c 4 1.1.1.1
traceroute example.com
curl -vI https://example.com
curl --noproxy '*' -vI https://example.com
nc -vz example.com 443
sudo tcpdump -ni en0 -c 20 port 443
sudo tcpdump -ni any -c 20 host 192.0.2.10
```

- `ping` проверяет ICMP; если ICMP заблокирован, это не значит, что TCP недоступен. Используй `nc -vz` и `curl` для проверки портов и HTTP.
- `curl -vI` показывает DNS, TCP, TLS и заголовки ответа; `--noproxy '*'` исключает системный прокси из проверки (переменные окружения прокси при этом тоже стоит сбросить).
- `nc -vz host port` проверяет TCP-соединение; для UDP используй `nc -vzu host port` с осторожностью, так как UDP не гарантирует ответ.
- `tcpdump` требует `sudo` и прав на интерфейс. Не запускай длительную запись без фильтра и ограничения `-c`/`-G`: она быстро занимает диск и может содержать персональные данные. Для разбора сохраняй в файл через `-w` и читай через `tcpdump -r`.
- На Apple Silicon и в новых версиях macOS доступ к некоторым интерфейсам и трафику ограничен; если `tcpdump` не видит пакеты, проверь интерфейс (`ifconfig -a`) и права.

## Шаг 8. Учитывай VPN

```sh
scutil --nc list
scutil --nc status "VPN Name"
scutil --nc start "VPN Name"
scutil --nc stop "VPN Name"
ifconfig -a | grep -A4 utun
scutil --nwi
```

- `scutil --nc list` показывает системные VPN-сервисы; `start`/`stop` управляют ими. Для передачи пароля используй интерактивный ввод или Keychain, а не аргументы командной строки, которые видны в `ps`.
- Сторонние клиенты (OpenVPN, WireGuard, Tunnelblick и другие) создают интерфейсы `utun*` и собственные процессы; проверяй `ifconfig utun*`, `netstat -rn`, `scutil --nwi` и журналы клиента.
- При включённом VPN маршрут по умолчанию может измениться; проверь `route -n get default` и `scutil --dns`, чтобы понять, куда идут трафик и DNS-запросы.
- Конфигурации VPN и профили можно распространять через MDM; не храни ключи и пароли в открытых файлах репозитория.

## Проверка результата

- [ ] Интерфейс, IP, шлюз и DNS определены командами; `scutil --dns` соответствует ожиданиям.
- [ ] Firewall включён, лишние правила `pf` не добавлены, изменения `pf` проверены и обратимы.
- [ ] Прокси проверен и в системных настройках, и в переменных окружения CLI.
- [ ] Диагностика Wi-Fi выполнена через `wdutil`, а не через удалённый `airport`.
- [ ] Записи `tcpdump` ограничены по времени и объёму и не содержат лишних персональных данных.
