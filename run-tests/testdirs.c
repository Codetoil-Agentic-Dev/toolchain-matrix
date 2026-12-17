/*
 * TESTDIRS folder script
 *
 * Prints "call <script> _dir <short path> <path>" for <folder> and every folder below it that holds at
 * least one .exe. TESTEXE.BAT needs this because Windows 95's COMMAND.COM can only loop over
 * files, not folders. kernel32 only, no C runtime: it runs on an unpatched Windows 95.
 */
#include <windows.h>

static char script[MAX_PATH];

static void out(const char *s)
{
    DWORD n;
    WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), s, lstrlenA(s), &n, NULL);
}

static void walk(char *path)          /* path: buffer of MAX_PATH, no trailing backslash */
{
    WIN32_FIND_DATAA f;
    HANDLE h;
    int len = lstrlenA(path);

    if (len + 8 >= MAX_PATH)
        return;

    lstrcpyA(path + len, "\\*.exe");
    h = FindFirstFileA(path, &f);
    path[len] = 0;
    if (h != INVALID_HANDLE_VALUE) {
        /* COMMAND.COM's "for" finds nothing under a long folder name such as gcc16-14.0.0, and
           splits arguments at spaces, so pass the 8.3 path. The long one is for the log. */
        char shortp[MAX_PATH];
        if (!GetShortPathNameA(path, shortp, MAX_PATH))
            lstrcpyA(shortp, path);
        FindClose(h);
        out("call ");
        out(script);
        out(" _dir ");
        out(shortp);
        out(" ");
        out(path);
        out("\r\n");
    }

    lstrcpyA(path + len, "\\*");
    h = FindFirstFileA(path, &f);
    path[len] = 0;
    if (h == INVALID_HANDLE_VALUE)
        return;
    do {
        if (!(f.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) || f.cFileName[0] == '.')
            continue;
        if (len + 1 + lstrlenA(f.cFileName) < MAX_PATH) {
            path[len] = '\\';
            lstrcpyA(path + len + 1, f.cFileName);
            walk(path);
            path[len] = 0;
        }
    } while (FindNextFileA(h, &f));
    FindClose(h);
}

/* Copy the next command-line argument into buf; returns what follows it. */
static const char *arg(const char *s, char *buf)
{
    int n = 0, quoted = 0;
    while (*s == ' ' || *s == '\t')
        s++;
    for (; *s && (quoted || (*s != ' ' && *s != '\t')); s++) {
        if (*s == '"')
            quoted = !quoted;
        else if (n < MAX_PATH - 1)
            buf[n++] = *s;
    }
    buf[n] = 0;
    return s;
}

void start(void)
{
    static char path[MAX_PATH];
    const char *s = GetCommandLineA();
    int n;

    s = arg(s, path);                 /* program name */
    s = arg(s, path);
    arg(s, script);
    if (!path[0] || !script[0])
        ExitProcess(1);
    n = lstrlenA(path);
    while (n && path[n - 1] == '\\')
        path[--n] = 0;
    walk(path);
    ExitProcess(0);
}
