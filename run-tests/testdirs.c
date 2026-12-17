/*
 * TESTDIRS folder script
 *
 * Writes (to stdout) the batch lines that TESTEXE.BAT then runs: for <folder> and every folder
 * below it that holds programs, a heading for the log and one
 *     call <script> _run <program> <output file>
 * per .exe. Windows 95's COMMAND.COM cannot loop over folders. Output goes to the current
 * directory, not next to the program, which may be on a CD; each program gets a name not in use, a
 * DirectX program's stays locked. kernel32 and user32 only, no C runtime: runs on an unpatched Windows 95.
 */
#include <windows.h>

static char script[MAX_PATH];
static int number;

static void out(const char *s)
{
    DWORD n;
    WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), s, lstrlenA(s), &n, NULL);
}

/* The next TTnnnnn.OUT in the current directory that does not exist yet. */
static void next_output(char *buf)
{
    do
        wsprintfA(buf, "TT%05d.OUT", ++number);
    while (GetFileAttributesA(buf) != 0xFFFFFFFF);
}

/* COMMAND.COM cuts lines at 127 characters, takes long folder names badly and splits at spaces,
   so programs are passed by 8.3 path. The long path is only for the log heading. */
static void short_path(const char *path, char *buf)
{
    if (!GetShortPathNameA(path, buf, MAX_PATH))
        lstrcpyA(buf, path);
}

static void programs(char *path, int len)
{
    WIN32_FIND_DATAA f;
    HANDLE h;
    int first = 1;

    lstrcpyA(path + len, "\\*.exe");
    h = FindFirstFileA(path, &f);
    path[len] = 0;
    if (h == INVALID_HANDLE_VALUE)
        return;
    do {
        char full[MAX_PATH], shortp[MAX_PATH], tmp[32];
        if (f.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)
            continue;
        if (len + 1 + lstrlenA(f.cFileName) >= MAX_PATH)
            continue;
        if (first) {
            short_path(path, shortp);
            out("echo. >> %TLOG%\r\necho ======== folder ");
            out(lstrlenA(path) < 90 ? path : shortp);
            out(" >> %TLOG%\r\n");
            first = 0;
        }
        lstrcpyA(full, path);
        lstrcatA(full, "\\");
        lstrcatA(full, f.cFileName);
        short_path(full, shortp);
        next_output(tmp);
        out("call ");
        out(script);
        out(" _run ");
        out(shortp);
        out(" ");
        out(tmp);
        out("\r\n");
    } while (FindNextFileA(h, &f));
    FindClose(h);
}

static void walk(char *path)          /* path: buffer of MAX_PATH, no trailing backslash */
{
    WIN32_FIND_DATAA f;
    HANDLE h;
    int len = lstrlenA(path);

    if (len + 8 >= MAX_PATH)
        return;
    programs(path, len);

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
