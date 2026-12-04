// Windows launcher for one mritools command. Windows has no symbolic links that
// work without privileges, and a copy of mritools.exe per command would repeat
// the whole program, so each command is this small program instead: it runs
// mritools.exe from its own folder with its own name as the first argument,
// passes the rest of its command line through unchanged and returns the exit
// code.
#include <windows.h>
#include <stdio.h>
#include <wchar.h>

// Ctrl-C reaches both processes; the launcher ignores it and waits for mritools.
static BOOL WINAPI ignore(DWORD type) { (void)type; return TRUE; }

static int fail(const wchar_t *what) {
    fwprintf(stderr, L"mritools launcher: %ls (error %lu)\n", what, GetLastError());
    return 127;
}

static wchar_t *alloc(size_t n) { return HeapAlloc(GetProcessHeap(), 0, n * sizeof(wchar_t)); }

int wmain(void) {
    // the full path of this program, however long
    DWORD size = 1024, n;
    wchar_t *self;
    for (;;) {
        if (!(self = alloc(size))) return fail(L"out of memory");
        n = GetModuleFileNameW(NULL, self, size);
        if (n == 0) return fail(L"cannot find its own path");
        if (n < size) break;
        HeapFree(GetProcessHeap(), 0, self);
        size *= 2;
    }

    // folder and command name: the file name without .exe, in lower case, since
    // cmd.exe passes the name as typed (ROMEO.EXE is romeo)
    wchar_t *name = wcsrchr(self, L'\\') + 1;
    size_t len = wcslen(self) + 32;
    wchar_t *command = alloc(len), *exe = alloc(len);
    if (!command || !exe) return fail(L"out of memory");
    wcscpy(command, name);
    wchar_t *dot = wcsrchr(command, L'.');
    if (dot) *dot = 0;
    CharLowerW(command);
    *name = 0;
    swprintf(exe, len, L"%lsmritools.exe", self);

    // the arguments after the program name, as typed
    const wchar_t *args = GetCommandLineW();
    if (*args == L'"') {
        args = wcschr(args + 1, L'"');
        args = args ? args + 1 : L"";
    } else {
        while (*args && *args != L' ' && *args != L'\t') args++;
    }
    len = wcslen(exe) + wcslen(command) + wcslen(args) + 8;
    wchar_t *line = alloc(len);
    if (!line) return fail(L"out of memory");
    swprintf(line, len, L"\"%ls\" %ls%ls", exe, command, args);

    // mritools runs in a job that ends with the launcher, so that killing the
    // launcher (a timeout, End task) does not leave mritools running
    HANDLE job = CreateJobObjectW(NULL, NULL);
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits = {0};
    limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    if (job) SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits, sizeof(limits));

    STARTUPINFOW si = {sizeof(si)};
    PROCESS_INFORMATION pi;
    if (!CreateProcessW(exe, line, NULL, NULL, TRUE, CREATE_SUSPENDED, NULL, NULL, &si, &pi))
        return fail(L"cannot start mritools.exe beside it");
    if (job) AssignProcessToJobObject(job, pi.hProcess);
    ResumeThread(pi.hThread);
    SetConsoleCtrlHandler(ignore, TRUE);
    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD code = 1;
    GetExitCodeProcess(pi.hProcess, &code);
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return (int)code;
}
