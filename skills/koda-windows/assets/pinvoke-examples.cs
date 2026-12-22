// Примеры P/Invoke для Windows: чтение файла, FormatMessageW, мьютекс, дамп памяти.
// Целевая платформа: .NET 6+ или .NET Framework 4.8 (C# 8+).
#nullable enable

using System;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

internal static class NativeMethods
{
    private const uint GenericRead = 0x80000000;
    private const uint FileShareRead = 0x00000001;
    private const uint OpenExisting = 3;
    private const uint FileAttributeNormal = 0x00000080;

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

    [DllImport("kernel32.dll", SetLastError = true, ExactSpelling = true)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool ReadFile(
        SafeFileHandle hFile,
        [Out] byte[] lpBuffer,
        uint nNumberOfBytesToRead,
        out uint lpNumberOfBytesRead,
        IntPtr lpOverlapped);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = false, ExactSpelling = true)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
    private static extern uint FormatMessageW(
        uint dwFlags,
        IntPtr lpSource,
        uint dwMessageId,
        uint dwLanguageId,
        out IntPtr lpBuffer,
        uint nSize,
        IntPtr arguments);

    [DllImport("kernel32.dll", SetLastError = true, ExactSpelling = true)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
    private static extern IntPtr LocalFree(IntPtr hMem);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true, ExactSpelling = true)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
    private static extern IntPtr CreateMutexW(
        IntPtr lpMutexAttributes,
        [MarshalAs(UnmanagedType.Bool)] bool bInitialOwner,
        string lpName);

    [DllImport("kernel32.dll", SetLastError = true, ExactSpelling = true)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool ReleaseMutex(IntPtr hMutex);

    [DllImport("kernel32.dll", SetLastError = true, ExactSpelling = true)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool CloseHandle(IntPtr hObject);

    [DllImport("dbghelp.dll", SetLastError = true, ExactSpelling = true)]
    [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool MiniDumpWriteDump(
        IntPtr hProcess,
        uint processId,
        SafeFileHandle hFile,
        uint dumpType,
        IntPtr exceptionParam,
        IntPtr userStreamParam,
        IntPtr callbackParam);

    public static string GetErrorMessage(int errorCode)
    {
        const uint FormatMessageAllocateBuffer = 0x00000100;
        const uint FormatMessageFromSystem = 0x00001000;
        const uint FormatMessageIgnoreInserts = 0x00000200;
        const uint LanguageNeutralDefault = 0x0400; // MAKELANGID(LANG_NEUTRAL, SUBLANG_DEFAULT)

        IntPtr buffer = IntPtr.Zero;
        try
        {
            uint length = FormatMessageW(
                FormatMessageAllocateBuffer | FormatMessageFromSystem | FormatMessageIgnoreInserts,
                IntPtr.Zero,
                unchecked((uint)errorCode),
                LanguageNeutralDefault,
                out buffer,
                0,
                IntPtr.Zero);

            if (length == 0 || buffer == IntPtr.Zero)
            {
                return "Неизвестная ошибка Win32: " + errorCode;
            }

            return Marshal.PtrToStringUni(buffer)?.TrimEnd() ?? string.Empty;
        }
        finally
        {
            if (buffer != IntPtr.Zero)
            {
                LocalFree(buffer);
            }
        }
    }

    public static byte[] ReadFirstBytes(string path, int count)
    {
        using SafeFileHandle handle = CreateFileW(
            path,
            GenericRead,
            FileShareRead,
            IntPtr.Zero,
            OpenExisting,
            FileAttributeNormal,
            IntPtr.Zero);

        if (handle.IsInvalid)
        {
            int error = Marshal.GetLastWin32Error();
            throw new Win32Exception(error, GetErrorMessage(error));
        }

        byte[] buffer = new byte[count];
        if (!ReadFile(handle, buffer, (uint)buffer.Length, out uint read, IntPtr.Zero))
        {
            int error = Marshal.GetLastWin32Error();
            throw new Win32Exception(error, GetErrorMessage(error));
        }

        if (read == buffer.Length)
        {
            return buffer;
        }

        byte[] result = new byte[read];
        Buffer.BlockCopy(buffer, 0, result, 0, (int)read);
        return result;
    }

    public static bool TryAcquireSingleInstanceMutex(string name, out IDisposable? lease)
    {
        const int ErrorAlreadyExists = 183;

        // bInitialOwner = true: при создании нового мьютекса текущий поток сразу получает владение.
        IntPtr handle = CreateMutexW(IntPtr.Zero, true, name);
        if (handle == IntPtr.Zero)
        {
            int error = Marshal.GetLastWin32Error();
            throw new Win32Exception(error, GetErrorMessage(error));
        }

        if (Marshal.GetLastWin32Error() == ErrorAlreadyExists)
        {
            // Мьютекс уже создан другим экземпляром; владение не получено.
            CloseHandle(handle);
            lease = null;
            return false;
        }

        lease = new MutexLease(handle);
        return true;
    }

    public static void WriteFullDump(string filePath)
    {
        const uint MiniDumpWithFullMemory = 2;

        using Process process = Process.GetCurrentProcess();
        using FileStream stream = new FileStream(filePath, FileMode.Create, FileAccess.Write, FileShare.None);

        if (!MiniDumpWriteDump(
            process.Handle,
            (uint)process.Id,
            stream.SafeFileHandle,
            MiniDumpWithFullMemory,
            IntPtr.Zero,
            IntPtr.Zero,
            IntPtr.Zero))
        {
            int error = Marshal.GetLastWin32Error();
            throw new Win32Exception(error, GetErrorMessage(error));
        }
    }

    private sealed class MutexLease : IDisposable
    {
        private IntPtr _handle;

        public MutexLease(IntPtr handle)
        {
            _handle = handle;
        }

        public void Dispose()
        {
            if (_handle == IntPtr.Zero)
            {
                return;
            }

            ReleaseMutex(_handle);
            CloseHandle(_handle);
            _handle = IntPtr.Zero;
        }
    }
}
