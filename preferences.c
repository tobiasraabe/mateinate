#include <stdint.h>
#ifdef _WIN32
#include <windows.h>
static const wchar_t key[] = L"Software\\Mateinate";
uint64_t mateinate_load(void) {
    uint64_t value = 0;
    DWORD size = sizeof value;
    return RegGetValueW(HKEY_CURRENT_USER, key, L"Preferences", RRF_RT_REG_QWORD,
                        NULL, &value, &size) == ERROR_SUCCESS ? value : 0;
}
uint32_t mateinate_save(uint64_t value) {
    return RegSetKeyValueW(HKEY_CURRENT_USER, key, L"Preferences", REG_QWORD,
                           &value, sizeof value) == ERROR_SUCCESS;
}
#else
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/stat.h>
#include <limits.h>
#include <fcntl.h>
static int path(char *buf) {
    const char *home = getenv("HOME");
#ifdef __APPLE__
    const char *suffix = "/Library/Preferences";
#else
    const char *suffix = "/.config";
    const char *xdg = getenv("XDG_CONFIG_HOME");
    if (xdg && *xdg == '/') { home = xdg; suffix = ""; }
#endif
    if (!home || *home != '/') return 0;
    int n = snprintf(buf, PATH_MAX, "%s%s", home, suffix);
    if (n <= 0 || n >= PATH_MAX) return 0;
    mkdir(buf, 0700);
    return snprintf(buf+n, PATH_MAX-n, "/mateinate-v1") < PATH_MAX-n;
}
uint64_t mateinate_load(void) {
    char name[PATH_MAX];
    uint64_t value;
    if (!path(name)) return 0;
    int fd = open(name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) return 0;
    int ok = read(fd, &value, sizeof value) == sizeof value;
    close(fd);
    return ok ? value : 0;
}
uint32_t mateinate_save(uint64_t value) {
    char name[PATH_MAX], tmp[PATH_MAX];
    if (!path(name) || snprintf(tmp, sizeof tmp, "%s.XXXXXX", name) >= PATH_MAX) return 0;
    int fd = mkstemp(tmp);
    if (fd < 0) return 0;
    int ok = write(fd, &value, sizeof value) == sizeof value;
    if (close(fd) == 0 && ok && rename(tmp, name) == 0) return 1;
    unlink(tmp);
    return 0;
}
#endif
