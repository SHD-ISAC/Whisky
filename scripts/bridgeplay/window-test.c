// SPDX-License-Identifier: GPL-3.0-or-later
// A Windows launcher remains alive while a second process changes the child's setting.
#include <windows.h>
#include <stdio.h>

int main(int argc, char **argv)
{
    (void)argv;
    HWND window = CreateWindowExA(0, "STATIC", "Whisky test", WS_OVERLAPPED,
                                  0, 0, 200, 100, NULL, NULL, NULL, NULL);
    if (!window) return 1;
    DestroyWindow(window);
    if (argc == 1) {
        puts("Child window OK");
        return 0;
    }
    FILE *ready = fopen("C:\\ready", "w");
    if (!ready) return 2;
    fclose(ready);
    for (int i = 0; GetFileAttributesA("C:\\go") == INVALID_FILE_ATTRIBUTES; ++i) {
        if (i > 300) return 3;
        Sleep(100);
    }
    STARTUPINFOA startup = {0};
    PROCESS_INFORMATION child;
    startup.cb = sizeof(startup);
    if (!CreateProcessA("C:\\child.exe", NULL, NULL, NULL, TRUE, 0, NULL, NULL,
                        &startup, &child)) return 4;
    DWORD code = 1;
    if (WaitForSingleObject(child.hProcess, 60000) == WAIT_OBJECT_0)
        GetExitCodeProcess(child.hProcess, &code);
    CloseHandle(child.hThread);
    CloseHandle(child.hProcess);
    return (int)code;
}
