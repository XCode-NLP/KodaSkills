# Сеть и диагностика

Руководство по сетевой диагностике Windows: адресация и маршруты, DNS, проверка доступности и портов, соединения и процессы, брандмауэр, прокси, захват трафика, журналы событий и счётчики производительности. Документация: [NetTCPIP](https://learn.microsoft.com/powershell/module/nettcpip/), [NetSecurity](https://learn.microsoft.com/powershell/module/netsecurity/), [ipconfig](https://learn.microsoft.com/windows-server/administration/windows-commands/ipconfig), [netsh advfirewall](https://learn.microsoft.com/windows-server/networking/technologies/netsh/netsh-advfirewall), [Pktmon](https://learn.microsoft.com/windows-server/networking/technologies/pktmon/pktmon).

## Шаг 1. Собери базовую картину

```powershell
ipconfig /all
Get-NetAdapter | Select-Object Name, InterfaceDescription, Status, LinkSpeed, MacAddress
Get-NetIPConfiguration -Detailed
Get-NetIPAddress -AddressFamily IPv4 | Select-Object InterfaceAlias, IPAddress, PrefixLength, PrefixOrigin
Get-NetIPAddress -AddressFamily IPv6 | Select-Object InterfaceAlias, IPAddress, PrefixLength
Get-NetRoute -DestinationPrefix '0.0.0.0/0'
Get-DnsClientServerAddress | Where-Object ServerAddresses
Get-NetConnectionProfile
route print -4
arp -a
```

- `ipconfig /all` — адреса, шлюз, DNS, DHCP, MAC, суффиксы. Полезные ключи: `/flushdns` (сброс кэша DNS), `/displaydns` (показать кэш), `/release` и `/renew` (DHCP), `/registerdns`.
- `Get-NetAdapter` — физические и виртуальные адаптеры (`Status`, `LinkSpeed`, `MacAddress`); `Get-NetAdapterStatistics` — объём и ошибки. Не отключай и не перезапускай адаптеры удалённо без плана восстановления доступа.
- `Get-NetIPConfiguration` объединяет адреса, шлюз, DNS и профиль сети; `Get-NetIPAddress` и `Get-NetRoute` дают детализацию.
- `Get-NetConnectionProfile` показывает категорию сети (`DomainAuthenticated`, `Private`, `Public`) и имя профиля. Категория влияет на применяемый профиль брандмауэра; менять её (`Set-NetConnectionProfile -NetworkCategory Private`) можно только осознанно и с правами администратора.
- `route print` (или `Get-NetRoute`), `arp -a` (`Get-NetNeighbor`) — таблицы маршрутов и соседей. Несколько шлюзов по умолчанию с одинаковой метрикой — частая причина нестабильной маршрутизации; проверяй `Get-NetRoute -DestinationPrefix 0.0.0.0/0 | Sort-Object RouteMetric`.
- Виртуальные адаптеры (Hyper-V, WSL, Docker, VPN) добавляют маршруты и DNS-серверы; учитывай их при диагностике.

## Шаг 2. Проверь DNS

```powershell
Resolve-DnsName -Name example.com -Type A -DnsOnly
Resolve-DnsName -Name example.com -Type AAAA -Server 1.1.1.1
Resolve-DnsName -Name example.com -Type MX
Resolve-DnsName -Name example.com -Type TXT
Resolve-DnsName -Name example.com -Type CNAME
Resolve-DnsName -Name example.com -Type PTR
Get-DnsClientCache
Clear-DnsClientCache
Get-Content -LiteralPath 'C:\Windows\System32\drivers\etc\hosts'
Get-DnsClientGlobalSetting
```

```bat
nslookup example.com
nslookup example.com 1.1.1.1
nslookup -type=MX example.com
ipconfig /displaydns
ipconfig /flushdns
```

- `Resolve-DnsName -DnsOnly` ограничивает разрешение DNS (без NetBIOS/LLMNR и локальных механизмов), `-NoHostsFile` игнорирует файл `hosts`, `-CacheOnly` берёт ответ только из кэша, `-Server` задаёт DNS-сервер.
- `nslookup` удобен для проверки конкретного сервера и типа записи; помни, что `nslookup` может использовать собственные настройки и не всегда отражает кэш Windows.
- Файл `C:\Windows\System32\drivers\etc\hosts` — частая причина «локально работает, у других нет» и наоборот. Проверяй его и при аудите безопасности (подмена доменов).
- `Clear-DnsClientCache` / `ipconfig /flushdns` сбрасывают кэш клиента. Если проблема только на одной машине, сравни `Get-DnsClientServerAddress` и ответы с других узлов.
- DNS over HTTPS настраивается в Windows 11 (`Get-DnsClientDohServerAddress`, `Set-DnsClientDohServerAddress`; проверь доступность командлетов в своей версии). Корпоративные прокси и DNS-фильтры могут перехватывать запросы.
- Для проверки имени с другой стороны используй `Resolve-DnsName -Server <dns-сервер>` и сверяй с публичными резолверами; расхождение указывает на кэш, split-horizon DNS или подмену.

## Шаг 3. Проверь доступность и порты

```powershell
ping -n 4 example.com
ping -4 example.com
ping -6 example.com
Test-Connection -ComputerName example.com -Count 4 -Quiet

# TCP-порт (основной способ)
Test-NetConnection -ComputerName example.com -Port 443
Test-NetConnection -ComputerName fileserver -Port 445 -InformationLevel Quiet
Test-NetConnection -ComputerName server01 -CommonTCPPort RDP

# Трассировка маршрута
Test-NetConnection -ComputerName example.com -TraceRoute
tracert -d example.com
pathping -n example.com
```

- `Test-NetConnection` (алиас `TNC`) без `-Port` проверяет ICMP-доступность; для проверки службы всегда указывай `-Port` или `-CommonTCPPort` (`HTTP`, `HTTPS`, `RDP`, `SMB`, `WINRM`). `-InformationLevel Quiet` возвращает `$true`/`$false`, удобно для скриптов.
- ICMP часто заблокирован брандмауэром, даже если TCP-служба доступна; и наоборот, успешный ping не гарантирует работу приложения. Проверяй именно нужный порт и протокол (TCP/UDP).
- Быстрая проверка порта с ограничением времени из скрипта:

```powershell
function Test-TcpPort {
    param([string]$ComputerName, [int]$Port, [int]$TimeoutMs = 3000)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $task = $client.ConnectAsync($ComputerName, $Port)
        return $task.Wait($TimeoutMs) -and $client.Connected
    }
    catch {
        return $false
    }
    finally {
        $client.Dispose()
    }
}
```

- `tracert -d` (без обратного разрешения имён) и `Test-NetConnection -TraceRoute` показывают маршрут; `pathping` дольше (собирает статистику по хопам), но полезен при потерях на промежуточных узлах. Звёздочки `*` в трассировке могут означать фильтрацию ICMP, а не обязательно обрыв.
- Если недоступна только одна служба, проверь на сервере, слушает ли процесс порт (`Get-NetTCPConnection -State Listen`), разрешён ли порт в брандмауэре и нет ли ограничений на промежуточном оборудовании.
- IPv6: если имя резолвится и в AAAA, и в A, а служба слушает только IPv4, проверь `ping -6`/`ping -4` и порядок адресов; при необходимости используй явный адрес или настройку префиксов.

## Шаг 4. Найди соединения и процессы

```powershell
netstat -ano
netstat -abno
netstat -r
netstat -s

Get-NetTCPConnection -State Listen |
    Select-Object LocalAddress, LocalPort, OwningProcess |
    Sort-Object LocalPort

Get-NetTCPConnection -LocalPort 443 -State Listen |
    Select-Object LocalAddress, LocalPort, OwningProcess |
    ForEach-Object { Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue }

Get-NetTCPConnection -RemotePort 443 |
    Select-Object LocalAddress, LocalPort, RemoteAddress, RemotePort, State, OwningProcess

Get-NetUDPEndpoint | Select-Object LocalAddress, LocalPort, OwningProcess
```

- `netstat -ano` — адреса, порты, состояние и PID; `-b` добавляет имена исполняемых файлов (требуются права администратора), `-r` — маршруты, `-s` — статистику протоколов, `-p TCP` — фильтр по протоколу.
- `Get-NetTCPConnection` даёт объекты с `LocalAddress`, `LocalPort`, `RemoteAddress`, `RemotePort`, `State`, `OwningProcess`, `CreationTime`; фильтры `-State`, `-LocalPort`, `-RemotePort`, `-LocalAddress`, `-OwningProcess`.
- Связка с процессом: `Get-Process -Id <pid>`. Если процесс защищён или недоступен, `Get-Process` может не показать путь — используй `Get-CimInstance Win32_Process -Filter "ProcessId=<pid>" | Select-Object Name, ExecutablePath, CommandLine` и `Invoke-CimMethod -InputObject $p -MethodName GetOwner` (может требовать прав).
- Слушающий порт на `0.0.0.0` или `::` доступен со всех интерфейсов; на `127.0.0.1`/`::1` — только локально. Слушающий порт на нестандартном адресе или неожиданный процесс — повод проверить безопасность (см. [безопасность](security.md)).
- `Get-NetUDPEndpoint` — UDP-порты (UDP не имеет состояний соединения). Для сопоставления с процессами используй `OwningProcess`.
- Для удалённых узлов проверь, не блокирует ли брандмауэр входящие/исходящие соединения и не перехватывает ли трафик прокси/EDR.

## Шаг 5. Настрой и проверь брандмауэр

```powershell
Get-NetFirewallProfile | Select-Object Name, Enabled, DefaultInboundAction, DefaultOutboundAction, LogBlocked, LogFileName
Get-NetFirewallProfile -Profile Domain, Private, Public

Set-NetFirewallProfile -Profile Domain, Private, Public `
    -Enabled True -DefaultInboundAction Block -DefaultOutboundAction Allow `
    -LogBlocked True -LogMaxSizeKilobytes 4096

# Правила
Get-NetFirewallRule | Where-Object DisplayName -like '*Vendor*' |
    Select-Object DisplayName, Direction, Action, Enabled, Profile

Get-NetFirewallRule -DisplayName 'Vendor App 443' | Get-NetFirewallPortFilter
Get-NetFirewallRule -DisplayName 'Vendor App 443' | Get-NetFirewallApplicationFilter

New-NetFirewallRule -DisplayName 'Vendor App 443' -Direction Inbound -Action Allow `
    -Protocol TCP -LocalPort 443 -Program 'C:\Program Files\Vendor\app.exe' `
    -Profile Domain, Private -RemoteAddress '10.0.0.0/24' -Enabled True `
    -Description 'Входящий HTTPS для Vendor App'

Enable-NetFirewallRule -DisplayName 'Vendor App 443'
Disable-NetFirewallRule -DisplayName 'Vendor App 443'
Remove-NetFirewallRule -DisplayName 'Vendor App 443'
```

```bat
netsh advfirewall show allprofiles
netsh advfirewall firewall show rule name=all
netsh advfirewall firewall add rule name="Vendor App 443" dir=in action=allow protocol=TCP localport=443 program="C:\Program Files\Vendor\app.exe" profile=domain,private
netsh advfirewall firewall delete rule name="Vendor App 443"
netsh advfirewall set allprofiles state on
```

- Профили: `Domain` (компьютер в домене и видит контроллер домена), `Private` (доверенная сеть), `Public` (недоверенная сеть). Активный профиль определяется `Get-NetConnectionProfile`; один адаптер может попадать под разные профили.
- `New-NetFirewallRule` создаёт правило и связанные фильтры (порты/программа/адреса); читай их через `Get-NetFirewallPortFilter` и `Get-NetFirewallApplicationFilter`. Правила в `ActiveStore` — действующие, в `PersistentStore` — сохранённые.
- Не отключай брандмауэр целиком (`netsh advfirewall set allprofiles state off`) и не открывай порты для всех адресов без необходимости. Сужай правило: программа, порт, протокол, удалённые адреса, профиль.
- Брандмауэр Windows может быть дополнен сторонним продуктом; проверь установленные продукты: `Get-CimInstance -Namespace root\SecurityCenter2 -ClassName FirewallProduct` (на клиентских Windows; в Server этого пространства имён может не быть). Сторонний брандмауэр может игнорировать правила Windows Firewall.
- Журналы брандмауэра: `Set-NetFirewallProfile -LogBlocked True -LogFileName '%SystemRoot%\System32\LogFiles\Firewall\pfirewall.log'`; файл содержит дату, время, действие, протокол, адреса, порты, путь к процессу. Графический интерфейс — `wf.msc`.
- Изменение категории сети: `Get-NetConnectionProfile | Set-NetConnectionProfile -NetworkCategory Private` (требует прав администратора; меняет применяемый профиль и может открыть/закрыть доступ — делай осознанно).

## Шаг 6. Разберись с прокси

```powershell
# WinHTTP (службы, Windows Update, BITS и другие компоненты WinHTTP)
netsh winhttp show proxy
netsh winhttp set proxy proxy-server="http=proxy.corp:8080;https=proxy.corp:8080" bypass-list="*.corp.local;<local>"
netsh winhttp import proxy source=ie
netsh winhttp reset proxy

# WinINET (текущий пользователь, настройки IE)
Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' |
    Select-Object ProxyEnable, ProxyServer, ProxyOverride, AutoConfigURL, AutoDetect

# Проверка, какой прокси выберет .NET для URL
[System.Net.WebRequest]::GetSystemWebProxy().GetProxy('https://example.com')
```

- **WinHTTP** хранит настройки на уровне машины; его используют службы и компоненты (Windows Update, BITS, часть системных клиентов). `netsh winhttp import proxy source=ie` копирует настройки IE/пользователя в WinHTTP.
- **WinINET** хранит настройки в `HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings` (`ProxyEnable` = 1, `ProxyServer` в виде `host:port` или `http=...;https=...`, `ProxyOverride` — список исключений, `AutoConfigURL` — PAC-файл, `AutoDetect`). Эти настройки используют интерактивные приложения и `Invoke-WebRequest` в Windows PowerShell. После правки реестра приложениям может понадобиться уведомление `InternetSetOptionW` с `INTERNET_OPTION_SETTINGS_CHANGED` (39) и `INTERNET_OPTION_REFRESH` (37) или перезапуск.
- `Invoke-WebRequest`/`Invoke-RestMethod` в PowerShell 7.0+ учитывают переменные окружения прокси; в Windows PowerShell 5.1 — системные настройки пользователя. Явно переопределяй `-Proxy`/`-NoProxy` (PowerShell 6+), если нужно.
- `curl.exe` **не читает** настройки WinINET/WinHTTP: он использует переменные `http_proxy`, `https_proxy`, `all_proxy`, `no_proxy` и параметры `--proxy`, `--noproxy`. Не путай поведение `curl.exe` и `Invoke-WebRequest`.
- Переменные окружения прокси видны всем процессам пользователя (и попадают в журналы/окружение); не передавай в них пароли без необходимости. Для аутентификации на прокси используй `-ProxyCredential`/`--proxy-user` с защищённым вводом.
- Если прокси менялся, проверь все три слоя: WinHTTP (`netsh winhttp show proxy`), WinINET (реестр), переменные окружения (`Get-ChildItem Env: | Where-Object Name -match 'proxy'`), а также настройки конкретного приложения (браузер, .NET, Java, Python, Git).

## Шаг 7. Захвати трафик

```bat
rem Pktmon (встроен в Windows 10 1809+ и Windows Server 2019+)
pktmon list
pktmon filter add -i 10.0.0.10 -t icmp
pktmon filter add -p 443
pktmon filter add -i 10.0.0.10 -t tcp syn
pktmon filter list
pktmon start -c
pktmon counters
pktmon stop
pktmon etl2txt PktMon.etl
pktmon etl2pcap PktMon.etl --out capture.pcapng

rem Netsh trace (ETW-трассировка сети)
netsh trace start capture=yes tracefile=C:\Temp\net.etl maxsize=512 overwrite=yes
netsh trace stop
netsh trace convert input=C:\Temp\net.etl output=C:\Temp\net.txt
```

- **Pktmon** (`pktmon.exe`) — встроенный монитор пакетов: фильтры по IP, MAC, портам, протоколу, VLAN, TCP-флагам (до 32 фильтров), счётчики по компонентам стека, захват только сброшенных пакетов (`--type drop`), ограничение компонентами (`--comp nics`). Захват требует прав администратора; по умолчанию пишет в `PktMon.etl` в текущем каталоге.
- `pktmon start -c` включает захват и журналирование пакетов; `pktmon start -c --comp nics` — только адаптеры; `pktmon counters` показывает счётчики и причины сброса; `pktmon stop` останавливает захват; `pktmon filter remove` очищает фильтры.
- Конвертация: `pktmon etl2txt <файл.etl>` в текст, `pktmon etl2pcap <файл.etl> --out <файл.pcapng>` в pcapng для анализа в Wireshark. В pcapng теряются сведения о компонентах и сбросах: для анализа сбросов делай отдельный файл с `--drop-only` или указывай `--component-id`.
- **`netsh trace`** собирает ETW-трассировку сетевого стека (захват пакетов, события WFP, TCP/IP); `netsh trace stop` останавливает трассировку и сохраняет файл `.etl`. Указывай `tracefile` и `maxsize`; конвертация — `netsh trace convert input=... output=...`. Трассировка объёмная, включай на короткое время.
- Для анализа pcapng используй Wireshark или `tshark` (есть навык `koda-tshark`). Учитывай, что трафик может быть зашифрован TLS; метаданные (IP, порты, SNI в TLS без ECH) остаются полезны.
- Захват трафика на рабочих машинах согласуй с политикой безопасности и приватностью: пакеты могут содержать персональные данные.

## Шаг 8. Работай с журналами событий

```powershell
# Последние события журнала
Get-WinEvent -LogName System -MaxEvents 50
Get-WinEvent -LogName Application -MaxEvents 50

# Фильтр по уровню, времени и источнику
Get-WinEvent -FilterHashtable @{
    LogName   = 'System'
    Level     = 1, 2
    StartTime = (Get-Date).AddHours(-24)
} | Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message

Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Service Control Manager' } -MaxEvents 20
Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4624, 4625 } -MaxEvents 50

# Список журналов и провайдеров
Get-WinEvent -ListLog * | Where-Object IsEnabled | Select-Object LogName, RecordCount, LogMode
Get-WinEvent -ListProvider * | Select-Object -First 20 Name

# XPath и выгрузка
Get-WinEvent -FilterXPath "*[System[Provider[@Name='Service Control Manager'] and Level=2]]" -LogName System
Get-WinEvent -FilterHashtable @{ LogName = 'Application'; ProviderName = 'Application Error' } -MaxEvents 10 |
    ForEach-Object { $_.ToXml() }
```

```bat
wevtutil el
wevtutil gl System
wevtutil qe System /c:20 /rd:true /f:text
wevtutil qe System /q:"*[System[(Level=2)]]" /f:text
wevtutil epl System C:\Temp\System.evtx
wevtutil sl Microsoft-Windows-TaskScheduler/Operational /e:true
```

- Журналы: `System`, `Application`, `Security` (нужны права администратора), а также каналы `Microsoft-Windows-*/Operational` и `*/Admin` (Defender, TaskScheduler, Diagnostics-Performance, WindowsUpdateClient, PowerShell, Service Control Manager и др.). Уровни: 1 — критический, 2 — ошибка, 3 — предупреждение, 4 — информация, 5 — подробный.
- `Get-WinEvent -FilterHashtable` быстрее фильтрации через `Where-Object` и поддерживает `LogName`, `ProviderName`, `Id`, `Level`, `StartTime`, `EndTime`, `Keywords`, `UserID`, `ProcessID` и др. `-Oldest` меняет порядок на прямой.
- `wevtutil` — низкоуровневая утилита: `el` (список журналов), `gl` (конфигурация журнала), `sl` (включить/изменить журнал), `qe` (запрос событий), `epl` (экспорт `.evtx`), `cl` (очистка — **опасно**, событие 1102 в Security). Для чтения и фильтрации в PowerShell обычно удобнее `Get-WinEvent`.
- `Get-EventLog` — устаревший командлет Windows PowerShell, недоступный в PowerShell 7; используй `Get-WinEvent`.
- Графический интерфейс — `eventvwr.msc`. Просмотр удалённых журналов — `Get-WinEvent -ComputerName` (требует WinRM/прав) или `wevtutil /r:<компьютер>`.
- При диагностике смотри не только ошибки, но и события вокруг по времени: установку обновлений, перезагрузки (System: 6005/6006/6008, Kernel-Power 41, BugCheck 1001), запуск служб и задач.

## Шаг 9. Процессы, счётчики и производительность

```powershell
# Процессы
Get-Process | Sort-Object CPU -Descending | Select-Object -First 10 Name, Id, CPU, WorkingSet64, Handles
Get-Process -Name w3wp -ErrorAction SilentlyContinue | Select-Object Name, Id, CPU, WorkingSet64, PrivateMemorySize64, Handles, StartTime, Path
Get-Process -Id 1234 -IncludeUserName

# CIM (замена wmic)
Get-CimInstance Win32_Process | Select-Object ProcessId, Name, CommandLine, ExecutablePath, ParentProcessId
Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Select-Object ProcessId, CommandLine, CreationDate

# Счётчики производительности
Get-Counter -ListSet * | Where-Object CounterSetName -like '*Processor*'
Get-Counter '\Processor(_Total)\% Processor Time' -SampleInterval 2 -MaxSamples 5
Get-Counter '\Memory\Available MBytes', '\PhysicalDisk(_Total)\% Disk Time' -SampleInterval 2 -MaxSamples 5
Get-CimInstance Win32_PerfFormattedData_PerfProc_Process |
    Where-Object Name -notmatch '_Total|Idle' |
    Sort-Object PercentProcessorTime -Descending |
    Select-Object -First 10 Name, IDProcess, PercentProcessorTime, WorkingSetPrivate, HandleCount
```

```bat
tasklist /v
tasklist /svc /fi "IMAGENAME eq svchost.exe"
taskkill /PID 1234 /F /T
taskkill /IM notepad.exe /F

typeperf "\Processor(_Total)\% Processor Time" -si 1 -sc 10 -f csv -o C:\Temp\perf.csv
```

- `Get-Process` возвращает объекты с `Id`, `ProcessName`, `CPU` (суммарные секунды процессорного времени, а не проценты), `WorkingSet64`, `PrivateMemorySize64`, `PagedMemorySize64`, `Handles`, `Threads`, `StartTime`, `Path`, `Company`, `ProductVersion`, `Responding`, `SessionId`. Для мгновенного процента CPU снимай два замера `CPU` с интервалом или используй `Get-Counter`/CIM-счётчики.
- `Get-Process -Path` может вызвать ошибку доступа для чужих/защищённых процессов — используй `-ErrorAction SilentlyContinue` и `Get-CimInstance Win32_Process`. `-IncludeUserName` требует прав администратора.
- `Get-Counter` работает с локализованными именами счётчиков: на русской Windows английские пути могут не найтись. Найди нужное имя через `Get-Counter -ListSet *` или используй CIM-классы `Win32_PerfFormattedData_*` (имена свойств на английском). `-Continuous` и `-SampleInterval`/`-MaxSamples` управляют опросом.
- `typeperf` пишет счётчики в CSV/TSV для последующего анализа; `perfmon.exe` — графический монитор производительности с наборами данных (Data Collector Sets), `resmon.exe` — монитор ресурсов (процессы, ЦП, память, диск, сеть, связанные дескрипторы).
- `tasklist /v` — процессы, пользователь, окно, память; `/svc` — службы в процессе; `/fi` — фильтр. `taskkill /PID <pid> /F /T` завершает процесс и дочерние; `/IM <имя>` — по имени. Принудительное завершение не даёт приложению сохранить данные — предпочитай штатное закрытие (`CloseMainWindow()` у `Get-Process`, `Stop-Process` без `-Force`).
- `wmic` устарел и удалён в актуальных Windows 11 (24H2/25H2): заменяй на `Get-CimInstance`/`Invoke-CimMethod` (см. [PowerShell и командную строку](powershell-cli.md)). Избегай `Win32_Product` — обращение к нему запускает проверку MSI-пакетов.
- Для поиска службы по процессу: `Get-CimInstance Win32_Service | Where-Object ProcessId -eq <pid>`; для дерева процессов: `Get-CimInstance Win32_Process | Where-Object ParentProcessId -eq <pid>`.
- Подробная диагностика производительности, дампы и зависания — в [диагностике и производительности](diagnostics-performance.md).

## Чек-лист

- [ ] Собрана база: адаптеры, адреса, маршруты, DNS, категория сети, активный профиль брандмауэра.
- [ ] Проверены DNS (кэш, `hosts`, ответы конкретного сервера) и доступность нужного TCP/UDP-порта, а не только ICMP.
- [ ] Найдены слушающие порты и процессы-владельцы (`netstat -ano`, `Get-NetTCPConnection`).
- [ ] Проверены правила брандмауэра для нужного профиля и программы, журналы блокировок.
- [ ] Проверены все слои прокси: WinHTTP, WinINET, переменные окружения, настройки приложения.
- [ ] При необходимости снят захват трафика (`pktmon`, `netsh trace`) с фильтрами и ограничением по времени.
- [ ] Просмотрены журналы `System`, `Application`, `Security` и профильные каналы за нужный период.
- [ ] Проанализированы процессы и счётчики; выводы подтверждены данными, а не догадками.
