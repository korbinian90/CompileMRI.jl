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

int wmain(void) {
    wchar_t self[MAX_PATH];
    DWORD n = GetModuleFileNameW(NULL, self, MAX_PATH);
    if (n == 0 || n == MAX_PATH) return 127;

    // folder and command name (file name without .exe)
    wchar_t *name = wcsrchr(self, L'\\') + 1;
    wchar_t command[MAX_PATH];
    wcscpy(command, name);
    wchar_t *dot = wcsrchr(command, L'.');
    if (dot) *dot = 0;
    *name = 0;

    // the arguments after the program name, as typed
    const wchar_t *args = GetCommandLineW();
    if (*args == L'"') {
        args = wcschr(args + 1, L'"');
        args = args ? args + 1 : L"";
    } else {
        while (*args && *args != L' ' && *args != L'\t') args++;
    }

    size_t len = wcslen(self) + wcslen(command) + wcslen(args) + 32;
    wchar_t *line = HeapAlloc(GetProcessHeap(), 0, len * sizeof(wchar_t));
    if (!line) return 127;
    swprintf(line, len, L"\"%lsmritools.exe\" %ls%ls", self, command, args);

    wchar_t exe[MAX_PATH + 16];
    swprintf(exe, MAX_PATH + 16, L"%lsmritools.exe", self);

    STARTUPINFOW si = {sizeof(si)};
    PROCESS_INFORMATION pi;
    if (!CreateProcessW(exe, line, NULL, NULL, TRUE, 0, NULL, NULL, &si, &pi)) {
        fwprintf(stderr, L"%ls: cannot start %ls (error %lu)\n", command, exe, GetLastError());
        return 127;
    }
    SetConsoleCtrlHandler(ignore, TRUE);
    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD code = 1;
    GetExitCodeProcess(pi.hProcess, &code);
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return (int)code;
}
