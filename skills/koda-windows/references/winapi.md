# WinAPI и системные вызовы

Руководство по работе с Win32 API: чтение документации, Unicode-версии функций, коды ошибок, основные группы функций, структуры и выравнивание, P/Invoke, COM и типичные ловушки. Официальный справочник — [Win32 API reference](https://learn.microsoft.com/windows/win32/api/), заголовки — в Windows SDK (`Windows.h`, `WinBase.h`, `WinError.h`, `NtStatus.h`). Нативные функции `Nt*`/`Zw*` и структуры ядра не входят в официальный контракт Win32: используй их только при явной необходимости и помечай в отчёте как неподдерживаемые.

## Шаг 1. Определи целевую ОС и архитектуру

От этого зависят доступность функций и разрядность типов:

```powershell
[System.Environment]::OSVersion.Version
[Environment]::Is64BitOperatingSystem
[Environment]::Is64BitProcess
$env:PROCESSOR_ARCHITECTURE
```

Сверяй требования к минимальной версии Windows в разделе `Requirements` на странице функции (например, `IsWow64Process2`, `SetProcessDpiAwarenessContext`, `CreateWaitableTimerExW` доступны не везде). Не вызывай функцию, которой нет в целевой ОС, и не полагайся на то, что «новая Windows везде».

## Unicode и ANSI

- У большинства строковых функций две версии: `W` (Unicode, UTF-16LE, `wchar_t`, 2 байта на символ) и `A` (ANSI, кодовая страница системы). В новом коде используй только `W`-версии: `CreateFileW`, `RegOpenKeyExW`, `CreateProcessW`, `FormatMessageW`, `MessageBoxW`, `FindFirstFileW`.
- В C/C++ определяй `UNICODE` и `_UNICODE` до включения заголовков, используй `L"строка"`, `TCHAR`, `TEXT("строка")`, `wmain`/`WinMain`. В макросах без суффикса (`CreateFile`) выбор зависит от `UNICODE` — не оставляй его случайным.
- В .NET указывай `CharSet = CharSet.Unicode` и явный `EntryPoint = "CreateFileW"`; при `ExactSpelling = true` маршаллер не будет подбирать суффикс `A`/`W` автоматически.
- Преобразование кодировок: `WideCharToMultiByte` и `MultiByteToWideChar` с `CP_UTF8` и `MB_ERR_INVALID_CHARS`. Обе функции используют шаблон из двух вызовов: первый возвращает требуемый размер, второй заполняет буфер. Нулевой результат — ошибка, проверяй `GetLastError`.
- Не используй `strcpy`, `strcat`, `sprintf`, `gets`: применяй `StringCchCopyW`, `StringCchCatW`, `StringCchPrintfW` (`strsafe.h`) или безопасные аналоги CRT (`wcsncpy_s`). Помни, что `lstrlenW` возвращает длину без завершающего нуля.
- Файлы и сеть: `W`-функции принимают UTF-16; при обмене с внешними системами обычно нужен UTF-8 (без BOM для JSON и HTTP, BOM — для некоторых текстовых форматов). `GetACP()` и `GetOEMCP()` возвращают системные кодовые страницы; `CP_UTF8` — 65001.

## Коды ошибок

- `GetLastError()` возвращает `DWORD` ошибки **текущего потока**. Значение валидно только сразу после вызова, который документирован как неуспешный; многие функции выставляют код ошибки и при успехе. Сначала проверяй возвращаемое значение, затем сохраняй `GetLastError()` в переменную — любой следующий вызов WinAPI может перезаписать код. Если нужно отличить «успех с кодом 0» от «успеха без изменения кода», вызывай `SetLastError(0)` перед функцией.
- Текст сообщения: `FormatMessageW` с флагами `FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS`; выделенный буфер освобождается через `LocalFree`. В .NET: `new Win32Exception(errorCode).Message`, `Marshal.GetLastWin32Error()`, `Marshal.GetPInvokeErrorMessage(errorCode)` (.NET 7+). В P/Invoke обязательно ставь `SetLastError = true`, иначе `Marshal.GetLastWin32Error()` вернёт 0.
- В PowerShell код ошибки можно расшифровать: `[ComponentModel.Win32Exception]::new(5).Message` или `net helpmsg 5`.
- `HRESULT` и `NTSTATUS`: успех `HRESULT` — `hr >= 0` (`SUCCEEDED(hr)`), ошибка — `hr < 0` (`FAILED(hr)`). `HRESULT_FROM_WIN32(err)` = `0x80070000 | err`. Для `NTSTATUS` успех — `status >= 0` (`NT_SUCCESS`). В .NET: `Marshal.ThrowExceptionForHR(hr)`.
- Частые коды: `ERROR_SUCCESS` (0), `ERROR_FILE_NOT_FOUND` (2), `ERROR_PATH_NOT_FOUND` (3), `ERROR_ACCESS_DENIED` (5), `ERROR_INVALID_HANDLE` (6), `ERROR_NOT_ENOUGH_MEMORY` (8), `ERROR_NO_MORE_FILES` (18), `ERROR_SHARING_VIOLATION` (32), `ERROR_HANDLE_EOF` (38), `ERROR_INSUFFICIENT_BUFFER` (122), `ERROR_ALREADY_EXISTS` (183), `ERROR_MORE_DATA` (234), `ERROR_NO_MORE_ITEMS` (259), `ERROR_NOT_FOUND` (1168), `ERROR_CANCELLED` (1223), `WAIT_TIMEOUT` (258), `WAIT_OBJECT_0` (0), `WAIT_ABANDONED` (0x80), `WAIT_FAILED` (0xFFFFFFFF). Полный список — `WinError.h` и [системные коды ошибок](https://learn.microsoft.com/windows/win32/debug/system-error-codes).
- При работе со службами: `ERROR_SERVICE_ALREADY_RUNNING` (1056), `ERROR_SERVICE_DOES_NOT_EXIST` (1060), `ERROR_SERVICE_NOT_ACTIVE` (1062), `ERROR_FAILED_SERVICE_CONTROLLER_CONNECT` (1063), `ERROR_SERVICE_MARKED_FOR_DELETE` (1072), `ERROR_SERVICE_EXISTS` (1073).

## Основные группы функций

| Группа | Ключевые функции и замечания |
|--------|------------------------------|
| Файлы и ввод-вывод | `CreateFileW`, `ReadFile`, `WriteFile`, `CloseHandle`, `SetFilePointerEx`, `GetFileSizeEx`, `GetFileInformationByHandleEx`, `FindFirstFileW`/`FindNextFileW`/`FindClose`, `GetFileAttributesW`, `SetFileAttributesW`, `CreateDirectoryW`, `RemoveDirectoryW`, `DeleteFileW`, `CopyFileExW`, `MoveFileExW`, `ReplaceFileW`, `CreateHardLinkW`, `CreateSymbolicLinkW`, `GetFinalPathNameByHandleW`, `GetFullPathNameW`, `GetTempPathW`, `DeviceIoControl`, `CreateFileMappingW`/`MapViewOfFile`/`UnmapViewOfFile`, `FindFirstStreamW`/`FindNextStreamW`, `LockFileEx`, `GetOverlappedResult`, `CancelIoEx`, `ReadDirectoryChangesW` |
| Процессы и потоки | `CreateProcessW`, `STARTUPINFOEX`, `OpenProcess`, `TerminateProcess`, `GetExitCodeProcess`, `WaitForSingleObject`, `WaitForMultipleObjects`, `CreateThread`, `GetCurrentProcess`, `GetCurrentProcessId`, `DuplicateHandle`, `CreateJobObjectW`/`AssignProcessToJobObject`, `CreateRemoteThread` (внедрение), `QueueUserAPC`, `GetThreadContext`/`SetThreadContext`, `CreateThreadpoolWork`/`TrySubmitThreadpoolCallback`, `QueryFullProcessImageNameW`, `EnumProcesses` |
| Синхронизация | `CreateMutexW`/`OpenMutexW`/`ReleaseMutex`, `CreateEventW`/`CreateEventExW`/`SetEvent`/`ResetEvent`, `CreateSemaphoreW`/`ReleaseSemaphore`, `InitializeCriticalSectionEx`/`EnterCriticalSection`/`LeaveCriticalSection`/`TryEnterCriticalSection`, `SRWLOCK` (`AcquireSRWLockExclusive`, `AcquireSRWLockShared`), `CONDITION_VARIABLE` (`SleepConditionVariableCS`), `WaitForSingleObject`, `WaitForMultipleObjectsEx`, `SignalObjectAndWait`, `MsgWaitForMultipleObjectsEx`, `Interlocked*`, `WaitOnAddress`/`WakeByAddressSingle`, `CreateWaitableTimerExW`/`SetWaitableTimer` |
| Память | `VirtualAlloc`/`VirtualFree`/`VirtualProtect`/`VirtualQuery`, `VirtualAllocEx`/`VirtualProtectEx`, `ReadProcessMemory`/`WriteProcessMemory`, `HeapAlloc`/`HeapFree`/`GetProcessHeap`, `LocalAlloc`/`LocalFree`, `GlobalAlloc`/`GlobalLock`/`GlobalUnlock`, `CreateFileMappingW`/`MapViewOfFile`, `FlushInstructionCache` |
| Окна и сообщения | `RegisterClassExW`, `CreateWindowExW`, `DefWindowProcW`, `ShowWindow`, `UpdateWindow`, `GetMessageW`, `PeekMessageW`, `TranslateMessage`, `DispatchMessageW`, `PostMessageW`, `SendMessageW`, `SendMessageTimeoutW`, `PostQuitMessage`, `GetWindowLongPtrW`/`SetWindowLongPtrW`, `FindWindowW`/`FindWindowExW`, `EnumWindows`, `GetWindowTextW`, `GetClassNameW`, `GetWindowThreadProcessId`, `SetWindowsHookExW`/`UnhookWindowsHookEx`, `ChangeWindowMessageFilterEx`, `MessageBoxW`, `RegisterWindowMessageW`, `WM_COPYDATA`, `MonitorFromWindow`, `GetMonitorInfoW` |
| Реестр | `RegOpenKeyExW`, `RegCreateKeyExW`, `RegQueryValueExW`, `RegGetValueW`, `RegSetValueExW`, `RegDeleteValueW`, `RegDeleteKeyExW`, `RegEnumKeyExW`, `RegEnumValueW`, `RegCloseKey`, `RegNotifyChangeKeyValue`, флаги `KEY_WOW64_64KEY`/`KEY_WOW64_32KEY` |
| Службы | `OpenSCManagerW`, `CreateServiceW`, `OpenServiceW`, `StartServiceW`, `ControlService`, `DeleteService`, `QueryServiceStatusEx`, `ChangeServiceConfigW`, `ChangeServiceConfig2W`, `QueryServiceConfig2W`, `RegisterServiceCtrlHandlerExW`, `SetServiceStatus`, `StartServiceCtrlDispatcherW`, `CloseServiceHandle` |
| Безопасность и токены | `OpenProcessToken`, `GetTokenInformation`, `AdjustTokenPrivileges`, `LookupPrivilegeValueW`, `DuplicateTokenEx`, `ImpersonateLoggedOnUser`, `RevertToSelf`, `LogonUserW`, `CreateRestrictedToken`, `CheckTokenMembership`, `AllocateAndInitializeSid`, `ConvertSidToStringSidW`, `ConvertStringSidToSidW`, `LookupAccountSidW`, `GetNamedSecurityInfoW`, `SetNamedSecurityInfoW`, `SetEntriesInAclW`, `BuildExplicitAccessWithNameW`, `AccessCheck`, `ConvertStringSecurityDescriptorToSecurityDescriptorW`, `CryptProtectData`/`CryptUnprotectData`, `BCryptGenRandom` |
| Сеть | Winsock: `WSAStartup`, `socket`, `connect`, `bind`, `listen`, `accept`, `send`, `recv`, `closesocket`, `getaddrinfo`, `freeaddrinfo`, `getnameinfo`, `select`, `WSAPoll`, `WSAGetLastError`; WinHTTP: `WinHttpOpen`, `WinHttpConnect`, `WinHttpOpenRequest`, `WinHttpSendRequest`, `WinHttpReceiveResponse`, `WinHttpQueryHeaders`, `WinHttpReadData`; WinINet: `InternetOpenW`, `InternetConnectW`, `HttpOpenRequestW`, `InternetReadFile`, `InternetSetOptionW`; IP Helper: `GetAdaptersAddresses`, `GetExtendedTcpTable` |
| Консоль, время, система | `AllocConsole`/`AttachConsole`, `GetStdHandle`, `ReadConsoleW`/`WriteConsoleW`, `SetConsoleCtrlHandler`, `GetSystemInfo`/`GetNativeSystemInfo`, `GetTickCount64`, `QueryPerformanceCounter`/`QueryPerformanceFrequency`, `GetSystemTimeAsFileTime`, `GetSystemTimePreciseAsFileTime`, `FileTimeToSystemTime`, `ExpandEnvironmentStringsW`, `GetEnvironmentVariableW`, `GetCommandLineW`, `GetModuleFileNameW`, `LoadLibraryExW`/`GetProcAddress`/`FreeLibrary`, `MultiByteToWideChar`/`WideCharToMultiByte`, `CompareStringEx`, `LCMapStringEx` |

### Несколько практических замечаний по группам

- **Файлы:** `CreateFileW` возвращает `INVALID_HANDLE_VALUE` при ошибке (не `NULL`). `ReadFile`/`WriteFile` могут прочитать или записать меньше запрошенного — обрабатывай частичный ввод-вывод и цикл до конца. Для каталогов нужен `FILE_FLAG_BACKUP_SEMANTICS`. Файл с `FILE_FLAG_OVERLAPPED` требует `OVERLAPPED`-структуру, а не блокирующие вызовы. `MoveFileExW` с `MOVEFILE_REPLACE_EXISTING` не заменяет каталоги; для атомарной замены файла используй `ReplaceFileW`. `FindFirstFileW` возвращает `INVALID_HANDLE_VALUE` при ошибке; не забудь `FindClose`.
- **Процессы:** буфер `lpCommandLine` в `CreateProcessW` должен быть изменяемым (`StringBuilder` в P/Invoke, `wchar_t[]` в C++), потому что функция может его модифицировать. Если `lpApplicationName` задан, он не ищется в `PATH`; если нет — учитывай правила поиска и экранирование пробелов. `bInheritHandles = TRUE` наследует все наследуемые дескрипторы — ограничивай список через `STARTUPINFOEX`. `TerminateProcess` не даёт процессу завершиться штатно.
- **Синхронизация:** мьютекс принадлежит потоку и рекурсивен; освобождать его должен тот же поток (`ReleaseMutex`). `WAIT_ABANDONED` означает, что предыдущий владелец завершился, не освободив мьютекс: объект захвачен, но состояние данных может быть несогласованным. `CRITICAL_SECTION` работает только внутри процесса и не поддерживает время ожидания; `SRWLOCK` быстрее, не рекурсивен и не требует удаления. `PulseEvent` не гарантирует пробуждение — используй события с явным сбросом или условные переменные. `Sleep` — не примитив синхронизации; его гранулярность без изменения таймера грубая (порядка 15,6 мс). `GetTickCount64` монотонен, `GetSystemTimeAsFileTime` — настенные часы и может меняться при синхронизации времени.
- **Память:** `VirtualAlloc` резервирует и/или фиксирует страницы; гранулярность резервирования — 64 КБ, размер страницы — обычно 4 КБ. `VirtualProtect` меняет защиту страниц (`PAGE_READWRITE`, `PAGE_EXECUTE_READ`, `PAGE_READONLY`, `PAGE_NOACCESS`, `PAGE_GUARD`). Для освобождения зарезервированного диапазона `VirtualFree` с `MEM_RELEASE` требует размер 0. После записи исполняемого кода вызывай `FlushInstructionCache`. `ReadProcessMemory`/`WriteProcessMemory` требуют прав `PROCESS_VM_READ`/`PROCESS_VM_WRITE`/`PROCESS_VM_OPERATION` и не работают с защищёнными процессами.
- **Окна и сообщения:** `SendMessageW` между процессами может заблокировать вызывающий поток, если целевое окно зависло; используй `SendMessageTimeoutW` или `PostMessageW`. UIPI блокирует сообщения от процесса с низкой целостностью к окну с высокой; для разрешённых сообщений применяют `ChangeWindowMessageFilterEx`. Дескриптор окна может быть переиспользован — проверяй `IsWindow` и `GetWindowThreadProcessId`, не принимай решения безопасности по заголовку окна или имени класса. `GetMessageW` возвращает 0 при `WM_QUIT` и `-1` при ошибке.
- **Реестр:** `RegQueryValueExW` принимает размер буфера в **байтах** и возвращает фактический размер; для строк `REG_SZ`/`REG_EXPAND_SZ` учитывай завершающий нуль. Всегда проверяй тип значения (`REG_SZ`, `REG_EXPAND_SZ`, `REG_DWORD`, `REG_QWORD`, `REG_MULTI_SZ`, `REG_BINARY`): неверный тип — частая причина мусора и переполнений. `RegGetValueW` с `RRF_RT_REG_SZ | RRF_RT_REG_EXPAND_SZ` и `RRF_NOEXPAND` удобнее для чтения строк без ручного разбора. Подробности — в [реестре](registry.md).
- **Службы:** диспетчер `StartServiceCtrlDispatcherW` вызывается в `main`/`wmain` как можно раньше; `ServiceMain` должен быстро вызвать `RegisterServiceCtrlHandlerExW` и `SetServiceStatus`. Не работай с реестром служб напрямую вместо SCM. Команды и сценарии — в [службах и заданиях](services-tasks.md).
- **Безопасность:** токен процесса — основа проверки прав. Для проверки членства в Administrators с учётом UAC используй `CheckTokenMembership` с SID `S-1-5-32-544` или `WindowsPrincipal.IsInRole`. Для проверки повышения — `GetTokenInformation(TokenElevation)` / `TokenElevationType`. Не открывай процесс с `PROCESS_ALL_ACCESS`, если достаточно `PROCESS_QUERY_LIMITED_INFORMATION`. Подробности и аудит — в [безопасности](security.md).
- **Сеть:** `WSAStartup`/`WSACleanup` — на каждую пару вызовов; ошибки Winsock получают через `WSAGetLastError()`, а не `GetLastError()`. `getaddrinfo` предпочтительнее устаревшего `gethostbyname`. Для новых приложений выбирай WinHTTP (службы, прокси-настройки машины) или `HttpClient`; WinINet привязан к профилю пользователя и настройкам IE. Прокси и диагностика — в [сети и диагностике](network-diagnostics.md).
- **Консоль и строки:** `GetModuleFileNameW` возвращает длину без нуля и при нехватке буфера обрезает строку — проверяй `GetLastError()` и размер. `ExpandEnvironmentStringsW` также работает по схеме из двух вызовов. `CommandLineToArgvW` возвращает массив, освобождаемый через `LocalFree`; `SHGetKnownFolderPath` — через `CoTaskMemFree`.

## Структуры, типы и выравнивание

- Размеры типов Win32 фиксированы: `BYTE`/`UCHAR` — 1 байт, `WORD`/`USHORT` — 2, `DWORD`/`ULONG`/`LONG`/`INT` — 4, `BOOL` — 4 (это `int`, а не `bool`), `BOOLEAN` — 1, `LONGLONG`/`LARGE_INTEGER`/`ULARGE_INTEGER` — 8, `WCHAR` — 2. Указатели, `HANDLE`, `HWND`, `HINSTANCE`, `HMODULE`, `HKEY`, `SIZE_T`, `ULONG_PTR`, `LPARAM`, `WPARAM`, `LRESULT` имеют размер указателя: 8 байт на x64, 4 на x86.
- В .NET: `IntPtr`/`nint` для дескрипторов и указателей, `UIntPtr`/`nuint` для `SIZE_T`/`ULONG_PTR`, `uint` для `DWORD`, `int` для `LONG`/`BOOL`, `ushort` для `WORD`, `byte` для `BYTE`/`BOOLEAN`, `long` для `LARGE_INTEGER`, `Guid` для `GUID`, `FILETIME` (8 байт) и `SYSTEMTIME` (16 байт) — отдельными структурами.
- Выравнивание по умолчанию в MSVC — 8 байт (`#pragma pack(8)`): поле выравнивается по `min(размер поля, pack)`, структура дополняется до кратного максимальному выравниванию. Сетевые и некоторые файловые заголовки упакованы плотно (`Pack = 1`), встречаются `Pack = 4`. Всегда сверяйся с заголовком или документацией и проверяй размер: `Marshal.SizeOf<T>()` в .NET, `sizeof(T)` в C++ (не путай с `Marshal.SizeOf` для строк и массивов).
- В .NET используй `[StructLayout(LayoutKind.Sequential, Pack = ...)]` (по умолчанию `Pack = 0` — выравнивание платформы), `LayoutKind.Explicit` с `[FieldOffset]` для объединений (`union`). Строковые поля фиксированного размера — `[MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)]` или `unsafe fixed char Name[260]`; массивы — `ByValArray`; `bool` — явно `[MarshalAs(UnmanagedType.Bool)]` (4 байта) или `UnmanagedType.U1` (1 байт), не полагайся на значение по умолчанию.
- Для выходных буферов строк в P/Invoke используй `StringBuilder` с запасом ёмкости или `char[]`; для входных — `string` с `CharSet.Unicode`/`[MarshalAs(UnmanagedType.LPWStr)]`. Для указателей на структуры — `ref`/`out`/`in` и `IntPtr` для необязательных параметров.
- Дескрипторы в .NET оборачивай в `SafeHandle`: `SafeFileHandle`, `SafeWaitHandle`, `SafeProcessHandle`, `SafeRegistryHandle`, `SafeMemoryMappedViewHandle` или собственный класс-наследник `SafeHandleZeroOrMinusOneIsInvalid`. Это защищает от утечек и использования после освобождения.

## P/Invoke из C#

Базовый шаблон:

```csharp
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

internal static class NativeMethods
{
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true, ExactSpelling = true)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
    private static extern SafeFileHandle CreateFileW(
        string lpFileName,
        uint dwDesiredAccess,
        uint dwShareMode,
        IntPtr lpSecurityAttributes,
        uint dwCreationDisposition,
        uint dwFlagsAndAttributes,
        IntPtr hTemplateFile);

    public static SafeFileHandle OpenRead(string path)
    {
        const uint GENERIC_READ = 0x80000000;
        const uint FILE_SHARE_READ = 0x1;
        const uint OPEN_EXISTING = 3;
        const uint FILE_ATTRIBUTE_NORMAL = 0x80;

        SafeFileHandle handle = CreateFileW(
            path, GENERIC_READ, FILE_SHARE_READ, IntPtr.Zero,
            OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, IntPtr.Zero);

        if (handle.IsInvalid)
        {
            throw new Win32Exception(Marshal.GetLastWin32Error());
        }

        return handle;
    }
}
```

Правила:

- `SetLastError = true` — обязательно для функций, после которых читаешь `Marshal.GetLastWin32Error()`. Вызывай `GetLastWin32Error()` сразу после функции, до любых других вызовов.
- `CharSet = CharSet.Unicode` и `ExactSpelling = true` с явным `EntryPoint = "FunctionW"` избавляют от неявного подбора суффикса.
- `CallingConvention.Winapi` (значение по умолчанию) соответствует `__stdcall` на x86 и единому соглашению на x64; для функций CRT указывай `CallingConvention.Cdecl`. Ошибка соглашения вызова на x86 ломает стек.
- `[DefaultDllImportSearchPaths(DllImportSearchPath.System32)]` (или `NativeLibrary`/`LoadLibraryExW` с `LOAD_LIBRARY_SEARCH_SYSTEM32`) защищает от подмены DLL из текущего каталога или `PATH`. Не загружай библиотеки из непроверенных каталогов.
- Для `SetWindowLongPtrW`/`GetWindowLongPtrW` помни: на 32-битной Windows экспортируются только `SetWindowLongW`/`GetWindowLongW`, а `*Ptr` — макросы. В .NET выбирай имя функции по `IntPtr.Size` или используй обёртку.
- .NET 7+ позволяет генерировать P/Invoke на этапе компиляции через `[LibraryImport]` (`partial`-метод, `StringMarshalling = StringMarshalling.Utf16`, `SetLastError = true`, включённый `AllowUnsafeBlocks`). Это предпочтительнее для новых проектов: меньше накладных расходов и явная маршализация.
- Не смешивай `Marshal.GetLastError()` (устаревший) и `Marshal.GetLastWin32Error()`. Для проверки `HRESULT` используй `Marshal.ThrowExceptionForHR`.
- Готовые примеры (файл, `FormatMessageW`, мьютекс, дамп памяти) — в [assets/pinvoke-examples.cs](../assets/pinvoke-examples.cs).

## Вызовы из других языков

- **C/C++:** подключай `Windows.h`, компонуй `kernel32.lib`, `user32.lib`, `advapi32.lib`, `shell32.lib`, `ole32.lib`, `ws2_32.lib`, `winhttp.lib`, `bcrypt.lib`, `dbghelp.lib` (в зависимости от групп). Определяй `UNICODE`. Для C++ предпочитай RAII-обёртки для дескрипторов и `std::unique_ptr` с `LocalFree`/`CoTaskMemFree`.
- **Python:** `ctypes.WinDLL("kernel32", use_last_error=True)` (а не `windll`, если нужен корректный `get_last_error()`), задавай `argtypes`/`restype`, для Unicode используй `W`-функции и `ctypes.c_wchar_p`, строки — `ctypes.create_unicode_buffer`. Ошибки — `ctypes.get_last_error()`.
- **Rust:** крейт `windows` (`windows::Win32::...`, `PCWSTR`, `BOOL`, `w!`); проверяй `as_bool()` и `GetLastError()`. Крейт `windows-sys` — минимальные привязки без обёрток.
- **Go:** `golang.org/x/sys/windows` (`windows.NewLazySystemDLL`, `NewProc`, `Call`, `UTF16PtrFromString`); помни, что `syscall` устарел и не покрывает новые API.
- **PowerShell:** `Add-Type` с C#-кодом (`DllImport`) компилирует обёртку под текущий процесс; в PowerShell 7 используется Roslyn, в 5.1 — CodeDom. Для разовых вызовов подходит `Add-Type -MemberDefinition`, но в долгоживущем скрипте это медленно и оставляет загруженную сборку.
- **Node.js:** модули `koffi` или `ffi-napi` (нативный вызов); следи за разрядностью процесса и освобождением памяти.
- **Java:** JNA (`com.sun.jna.Native`/`Library`) или JNI; проверяй разрядность JVM.

## COM

- Инициализация: `CoInitializeEx(NULL, COINIT_APARTMENTTHREADED)` для UI-потока (STA) или `COINIT_MULTITHREADED` для рабочих потоков (MTA). `CoUninitialize()` вызывай на том же потоке. `S_FALSE` означает, что COM уже инициализирован — `CoUninitialize` всё равно нужен; `RPC_E_CHANGED_MODE` — поток уже инициализирован с другим типом апартамента, не переинициализируй его.
- Создание объекта: `CoCreateInstance(CLSID, NULL, CLSCTX_INPROC_SERVER | CLSCTX_LOCAL_SERVER, IID_PPV_ARGS(&p))`; `CLSIDFromProgID`/`CLSIDFromString` для получения CLSID. Проверяй `HRESULT` через `FAILED(hr)`/`SUCCEEDED(hr)`.
- Интерфейсы: `IUnknown` (`QueryInterface`, `AddRef`, `Release`), `IDispatch` (`GetIDsOfNames`, `Invoke`), `BSTR` (`SysAllocString`, `SysFreeString`, `SysStringLen`), `VARIANT` (`VariantInit`, `VariantClear`). Освобождай `BSTR` и `VARIANT`, иначе получишь утечки.
- Апартаменты: объекты STA нельзя напрямую передавать в другой поток без маршалинга (через прокси/стаб или `GIT`). Не блокируй STA-поток ожиданием MTA-вызова — получишь взаимную блокировку. Для фоновых задач создавай MTA-поток и инициализируй COM в нём.
- Память: `CoTaskMemAlloc`/`CoTaskMemFree` — для буферов, выделенных COM и shell-функциями (`SHGetKnownFolderPath`, `CoTaskMemAlloc`); не освобождай их через `free`/`LocalFree`.
- Аутентификация и прокси: `CoInitializeSecurity`, `CoSetProxyBlanket` (уровень аутентификации, имперсонация, маска возможностей). Не ослабляй их без необходимости.
- В .NET: `[ComImport]`, `[Guid("...")]`, `[InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]`, `[PreserveSig]`; создание — `Type.GetTypeFromProgID("ProgId")` + `Activator.CreateInstance`, `dynamic` или `Marshal.GetActiveObject` (только .NET Framework; в .NET Core используйте ROT через `oleaut32!GetActiveObject`). Освобождение — `Marshal.ReleaseComObject`/`Marshal.FinalReleaseComObject`; проверяй `Marshal.IsComObject`. Атрибут `[STAThread]` на точке входа для UI-приложений.
- PowerShell: `New-Object -ComObject ProgId` или `[Activator]::CreateInstance([Type]::GetTypeFromProgID('ProgId'))`; после работы освобождай объект `[Runtime.InteropServices.Marshal]::ReleaseComObject($obj)`. Для WinRT — `RoInitialize`/`RoUninitialize` (или WinRT-проекции).

## Частые ловушки

- **Утечки дескрипторов:** не закрыты `HANDLE`, `HKEY`, `SC_HANDLE`, результаты `FindFirstFileW`, загруженные `HMODULE`, `LocalFree`, `CoTaskMemFree`, `FreeSid`. Симптом — растущий счётчик `Handles` в `Get-Process` и отказ в обслуживании. Лечение — `SafeHandle`, `using`, RAII, `finally`.
- **Гонки и взаимоблокировки:** проверка «существует ли файл» с последующим созданием (TOCTOU) — используй атомарные операции (`CREATE_NEW`, `MoveFileExW`, мьютекс/событие). Не используй `Sleep` как синхронизацию. `SendMessageW` из UI-потока в другой процесс может заблокироваться; для ожидания с ограничением времени — `WaitForSingleObject`/`SendMessageTimeoutW`. `WAIT_ABANDONED` обрабатывай явно.
- **Размер буфера и строки:** шаблон из двух вызовов, `ERROR_INSUFFICIENT_BUFFER`/`ERROR_MORE_DATA`, целочисленные переполнения при вычислении размера (`checked`, `MulDiv`), отсутствие завершающего нуля, неверная единица размера (байты против символов), `StringBuilder` без достаточной ёмкости.
- **`MAX_PATH` и длинные пути:** 260 символов включая нуль; префикс `\\?\` снимает ограничение (до ~32 767 символов), но отключает нормализацию (нельзя `/`, `.` и `..`, только абсолютный путь); для UNC — `\\?\UNC\server\share`. Поддержка длинных путей без префикса требует `LongPathsEnabled = 1` в реестре и манифеста `longPathAware`. Подробности — в [файлах и правах](files-acl.md).
- **32/64-битные различия:** `SysWOW64` вместо `System32`, `WOW6432Node` в реестре, разрядность `HANDLE` и структур, `SetWindowLongPtrW` на x86, отсутствие 32-битной версии некоторых API. Тестируй обе разрядности, если приложение должно работать в WoW64.
- **Соглашения вызова и типы:** `BOOL` — 4 байта, `bool` в C# по умолчанию маршалится как `BOOL`, но в структурах это надо задавать явно; `long` в C# — 8 байт, а `LONG` в Win32 — 4 (используй `int`); `char` в C# — 2 байта, но не путай с `byte`; `HANDLE` — указатель, а не `int`.
- **`GetLastError`:** потеря кода из-за последующего вызова, отсутствие `SetLastError = true`, проверка кода без проверки возвращаемого значения, использование `Marshal.GetLastError()` вместо `Marshal.GetLastWin32Error()`.
- **Ошибки в `CreateProcessW`:** изменяемая командная строка, неверное экранирование, наследование лишних дескрипторов, поиск исполняемого файла не в том каталоге, игнорирование `CREATE_UNICODE_ENVIRONMENT` при передаче окружения.
- **Реестр:** неверный тип значения, размер в байтах против символов, отсутствие проверки `ERROR_MORE_DATA`, запись в `WOW6432Node` напрямую, чтение из 32-битного представления вместо 64-битного.
- **Окна:** `SendMessageW` через границу процессов, UIPI, переиспользование `HWND`, проверка безопасности по заголовку окна, глобальные хуки без учёта разрядности, утечка `HMENU`/`HICON`/`HDC` (`DestroyIcon`, `DeleteObject`, `ReleaseDC`).
- **Безопасность:** загрузка DLL из текущего каталога (DLL preloading), `PROCESS_ALL_ACCESS` без нужды, доверие данным из `GetWindowTextW`, отключение проверок сертификатов, `LoadLibraryW` по непроверенному пути, `CreateRemoteThread` в чужие процессы.
- **Версии Windows:** `GetVersion`/`GetVersionExW` без манифеста возвращают неверную версию; используй `RtlGetVersion` (недокументирована), `VerifyVersionInfoW` или `GetSystemInfo`/`IsWow64Process2` в зависимости от задачи. Не используй устаревшие API (`GetWindowLongW` для указателей, `lstrcpy`, `winexec`, `RegOpenKeyW`) без причины.

## Проверка и отладка

- Для проверки P/Invoke и маршалинга смотри [P/Invoke source generator](https://learn.microsoft.com/dotnet/standard/native-interop/pinvoke-source-generation) и анализаторы (`CA1401`, `SYSLIB1054`), проверяй размеры структур через `Marshal.SizeOf` и сравнивай с `sizeof` в C.
- Для просмотра импортов и экспортов DLL используй `dumpbin /imports`/`/exports` из Windows SDK или утилиту Dependencies (современная замена Dependency Walker). Для трассировки вызовов API — API Monitor, ETW, WinDbg.
- Для проверки кодов ошибок — `net helpmsg`, `FormatMessageW`, [System Error Codes](https://learn.microsoft.com/windows/win32/debug/system-error-codes), [HRESULT](https://learn.microsoft.com/windows/win32/com/error-handling-in-com). Не выдумывай флаги и сигнатуры: сверяйся с [learn.microsoft.com/windows/win32/api](https://learn.microsoft.com/windows/win32/api/).
- Отладка нативных ошибок: WinDbg, `!analyze -v`, `!handle`, `!object`, `!token`, `lm`; для управляемых — `dotnet-dump` и навык `koda-dotnet`.
