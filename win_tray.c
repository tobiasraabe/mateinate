// Windows notification-area (system tray) integration for Mateinate.
//
// The UI package creates the real window and runs the event loop. This file subclasses that
// window to add the idiomatic background-app behavior:
//   * an icon in the taskbar notification area (loaded from the executable's embedded icon group)
//   * close (X) and Alt+F4 hide the window to the tray instead of exiting
//   * left click opens the window; right click shows "Open Mateinate" / "Exit"
//   * "Exit" lets WM_CLOSE through so the normal UI close path can finish cleanly
//
// All functions are called from the UI thread; commands such as Open/Exit run inside the window's
// own message pump, so no extra threads or synchronization are needed.

#define _WIN32_WINNT 0x0601
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#define UNICODE
#define _UNICODE

#include <windows.h>
#include <shellapi.h>
#include <stdint.h>
#include <string.h>

// Exported by pkg/ui's Windows shell (shell_win.c) and declared here rather than including an
// internal UI header, so this file only needs the Windows SDK.
extern void *blood_win_hwnd_for_host(uint64_t host);
extern uint64_t blood_ui_set_visible(uint64_t host, uint64_t visible);

#define MATEINATE_TRAY_ID 1u
#define MATEINATE_CMD_OPEN 1u
#define MATEINATE_CMD_EXIT 2u
#define UI_WAKE_MESSAGE (WM_APP + 1u)
// Private window messages shared with the installer (packaging/windows/mateinate.iss) and with a
// second launch. Both are posted cross-process with no pointer payloads, so raw WM_APP ids are safe.
#define MATEINATE_MSG_SHOW (WM_APP + 0x51u)
#define MATEINATE_MSG_QUIT_FOR_UPDATE (WM_APP + 0x52u)
#define MATEINATE_SINGLE_INSTANCE_MUTEX L"Local\\Mateinate.SingleInstance.v1"

// Notification-area callback codes. Version 4 delivers NIN_SELECT/NIN_KEYSELECT/WM_CONTEXTMENU;
// without NIM_SETVERSION the low word carries the classic mouse message instead. Handle both.
#ifndef NIN_SELECT
#define NIN_SELECT (WM_USER + 0)
#endif
#ifndef NIN_KEYSELECT
#define NIN_KEYSELECT (WM_USER + 1)
#endif

#include "tray.h"

static HWND g_hwnd = NULL;
static uint64_t g_host = 0u;
static HANDLE g_instance_mutex = NULL;
static WNDPROC g_orig_wndproc = NULL;
static HICON g_icon = NULL;
static HICON active_icon;

// Overlay an opaque, outlined green dot on the existing alpha icon.
static HICON with_badge(HICON icon) {
    ICONINFO info;
    if (!GetIconInfo(icon, &info)) return NULL;
    BITMAP bm;
    HICON result = NULL;
    if (info.hbmColor && GetObjectW(info.hbmColor, sizeof bm, &bm) && bm.bmBitsPixel == 32) {
        int w = bm.bmWidth, h = bm.bmHeight;
        LONG size = bm.bmWidthBytes * h;
        DWORD *pixels = HeapAlloc(GetProcessHeap(), 0, size);
        if (pixels && GetBitmapBits(info.hbmColor, size, pixels) == size) {
            int r = w / 4;
            for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
                int dx = x - (w-r-1), dy = y - r;
                int d = dx*dx + dy*dy;
                if (d <= r*r) pixels[y*w+x] = d <= (r-1)*(r-1) ? 0xff67ee88 : 0xff17372c;
            }
            if (SetBitmapBits(info.hbmColor, size, pixels)) result = CreateIconIndirect(&info);
        }
        if (pixels) HeapFree(GetProcessHeap(), 0, pixels);
    }
    DeleteObject(info.hbmColor);
    DeleteObject(info.hbmMask);
    return result;
}
static BOOL g_icon_owned = FALSE;
static BOOL g_icon_added = FALSE;
static BOOL g_quitting = FALSE;
static UINT g_callback_message = 0u;
static UINT g_taskbar_created_message = 0u;
static NOTIFYICONDATAW g_nid;

static LRESULT CALLBACK tray_wndproc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp);

// Shows or hides the window through the UI shell when possible so its own hidden/cloaked/foreground
// bookkeeping stays in sync; falls back to plain ShowWindow if the shell handle is unusable.
static void tray_set_visible(uint64_t host, HWND hwnd, BOOL visible) {
    if (host != 0u && blood_ui_set_visible(host, visible ? 1u : 0u) == 1u) return;
    if (!hwnd || !IsWindow(hwnd)) return;
    (void)ShowWindow(hwnd, visible ? SW_SHOW : SW_HIDE);
    if (visible) (void)SetForegroundWindow(hwnd);
}

static int tray_add_icon(void) {
    if (!g_hwnd || !g_icon) return 0;
    last_flags = UINT64_MAX;
    memset(&g_nid, 0, sizeof(g_nid));
    g_nid.cbSize = sizeof(g_nid);
    g_nid.hWnd = g_hwnd;
    g_nid.uID = MATEINATE_TRAY_ID;
    g_nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP;
    g_nid.uCallbackMessage = g_callback_message;
    g_nid.hIcon = g_icon;
    lstrcpynW(g_nid.szTip, L"Mateinate", (int)(sizeof(g_nid.szTip) / sizeof(g_nid.szTip[0])));
    if (!Shell_NotifyIconW(NIM_ADD, &g_nid) && !Shell_NotifyIconW(NIM_MODIFY, &g_nid)) {
        g_icon_added = FALSE;
        return 0;
    }
    g_icon_added = TRUE;
    // Prefer the modern (version 4) callback protocol for consistent click/context-menu events.
    NOTIFYICONDATAW versioned = g_nid;
    versioned.uVersion = NOTIFYICON_VERSION_4;
    (void)Shell_NotifyIconW(NIM_SETVERSION, &versioned);
    return 1;
}

static void tray_remove_icon(void) {
    if (g_icon_added) {
        (void)Shell_NotifyIconW(NIM_DELETE, &g_nid);
        g_icon_added = FALSE;
    }
}

// Brings the window to the foreground from inside its own UI thread. Attaching to the foreground
// thread's input queue lets a tray/background app take focus when the user explicitly asked for
// it (tray click, menu Open, or launching Mateinate again).
static void tray_force_foreground(HWND hwnd) {
    if (!hwnd || !IsWindow(hwnd)) return;
    if (IsIconic(hwnd)) (void)ShowWindow(hwnd, SW_RESTORE);
    HWND fg = GetForegroundWindow();
    DWORD fg_thread = fg ? GetWindowThreadProcessId(fg, NULL) : 0u;
    DWORD cur_thread = GetCurrentThreadId();
    BOOL attached = (fg_thread != 0u && fg_thread != cur_thread)
        ? AttachThreadInput(cur_thread, fg_thread, TRUE)
        : FALSE;
    (void)BringWindowToTop(hwnd);
    (void)SetForegroundWindow(hwnd);
    if (attached) (void)AttachThreadInput(cur_thread, fg_thread, FALSE);
}

static void tray_show_window(HWND hwnd) {
    if (!hwnd || !IsWindow(hwnd)) return;
    tray_set_visible(g_host, hwnd, TRUE);
    tray_force_foreground(hwnd);
    // Wake the UI shell's message wait and ask it to paint the current scene promptly.
    (void)PostMessageW(hwnd, UI_WAKE_MESSAGE, 0u, 0u);
    (void)InvalidateRect(hwnd, NULL, FALSE);
}

// Asks the existing instance to surface its window and waits for it to become visible and
// foreground. Returns 1 when it did, 0 when the window is still hidden/unresponsive or disappeared.
static int tray_request_show(HWND existing) {
    if (!existing || !IsWindow(existing)) return 0;
    for (int attempt = 0; attempt < 10; attempt++) {
        if (!IsWindow(existing)) return 0;
        // Repost until the existing window is visible in the foreground. Repeating covers the
        // short startup window where the window exists but the tray subclass is not installed yet.
        (void)PostMessageW(existing, MATEINATE_MSG_SHOW, 0u, 0u);
        Sleep(25);
        if (IsWindowVisible(existing) && GetForegroundWindow() == existing) return 1;
    }
    // Fail-open/tray-unavailable fallback: the window is already visible but does not run our
    // tray subclass, so it ignores the private message. Activate it directly.
    if (IsWindow(existing) && IsWindowVisible(existing)) {
        if (IsIconic(existing)) (void)ShowWindow(existing, SW_RESTORE);
        (void)SetForegroundWindow(existing);
        return 1;
    }
    return 0;
}

/// Claims the per-session single-instance lock. Returns 1 when this process is the first instance
/// (or if the lock cannot be created, in which case the app runs normally). Returns 0 when another
/// instance is already running; that instance is asked to show and foreground its window (or the
/// already-visible window is activated). Must be called on the UI thread before opening the window.
uint32_t mateinate_single_instance_claim(uint32_t testing) {
    if (g_instance_mutex) return 1u;
    for (int round = 0; round < 8; round++) {
        HANDLE mutex = CreateMutexW(NULL, TRUE, testing ? NULL : MATEINATE_SINGLE_INSTANCE_MUTEX);
        if (!mutex) return 1u;
        if (GetLastError() != ERROR_ALREADY_EXISTS) {
            g_instance_mutex = mutex;
            return 1u;
        }
        CloseHandle(mutex);
        HWND existing = FindWindowW(L"BloodUiWindowClass", L"Mateinate");
        if (existing && IsWindow(existing)) {
            if (tray_request_show(existing)) return 0u;
            // Still alive but unresponsive: leave it alone and let this second launch exit rather
            // than start a second tray icon.
            if (IsWindow(existing)) return 0u;
            // The window vanished while we asked (the first instance is exiting); retry the mutex.
        }
        // Either the first instance is still creating its hidden window, or it has just exited and
        // released the lock. Sleep briefly, then re-check the lock so a launch during shutdown can
        // become the new first instance instead of exiting into an empty desktop.
        Sleep(50);
    }
    return 0u;
}

static void tray_quit(HWND hwnd) {
    if (!hwnd || !IsWindow(hwnd)) return;
    g_quitting = TRUE;
    tray_remove_icon();
    // Let the original UI window procedure handle WM_CLOSE, which ends its run loop.
    (void)PostMessageW(hwnd, WM_CLOSE, 0u, 0u);
}

uint64_t mateinate_tray_poll(uint64_t flags, uint64_t seconds) {
    if (g_icon_added && update_status(flags, seconds)) {
        if ((flags & 1) && !active_icon) active_icon = with_badge(g_icon);
        g_nid.hIcon = (flags & 1) && active_icon ? active_icon : g_icon;
        swprintf(g_nid.szTip, 128, L"Mateinate - %hs", status_text);
        Shell_NotifyIconW(NIM_MODIFY, &g_nid);
    }
    return take_command();
}

static void tray_show_menu(HWND hwnd) {
    HMENU menu = CreatePopupMenu();
    if (!menu) return;
    AppendMenuA(menu, MF_GRAYED, 0, status_text);
    HMENU choices = CreatePopupMenu();
    if (choices) {
        for (int i = 0; i < 5; i++) AppendMenuA(choices, MF_STRING, FIRST_DURATION+i, durations[i]);
        AppendMenuW(menu, MF_POPUP, (UINT_PTR)choices, L"Keep awake for");
    }
    AppendMenuW(menu, last_flags & 1 ? MF_STRING : MF_GRAYED, STOP, L"Stop session");
    AppendMenuW(menu, last_flags & 2 ? MF_CHECKED : MF_STRING, DISPLAY, L"Keep screen on");
    (void)AppendMenuW(menu, MF_STRING, MATEINATE_CMD_OPEN, L"Open Mateinate");
    (void)AppendMenuW(menu, MF_SEPARATOR, 0u, NULL);
    (void)AppendMenuW(menu, MF_STRING, MATEINATE_CMD_EXIT, L"Quit Mateinate");
    (void)SetMenuDefaultItem(menu, MATEINATE_CMD_OPEN, FALSE);
    POINT pt;
    if (!GetCursorPos(&pt)) {
        pt.x = 0;
        pt.y = 0;
    }
    // Required Win32 dance so the menu closes properly when the user clicks elsewhere.
    (void)SetForegroundWindow(hwnd);
    UINT cmd = (UINT)TrackPopupMenu(
        menu,
        TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_BOTTOMALIGN,
        pt.x,
        pt.y,
        0,
        hwnd,
        NULL
    );
    (void)PostMessageW(hwnd, WM_NULL, 0u, 0u);
    (void)DestroyMenu(menu);
    if (cmd == MATEINATE_CMD_OPEN) {
        tray_show_window(hwnd);
    } else if (cmd == MATEINATE_CMD_EXIT) {
        tray_quit(hwnd);
    } else if (cmd) {
        pending = cmd;
    }
}

static LRESULT CALLBACK tray_wndproc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    // A second launch found this instance and asked it to come forward.
    if (msg == MATEINATE_MSG_SHOW) {
        if (!g_quitting) tray_show_window(hwnd);
        return 0;
    }
    // The installer (upgrade/uninstall) asked the app to quit cleanly so it can replace files.
    if (msg == MATEINATE_MSG_QUIT_FOR_UPDATE) {
        if (!g_quitting) tray_quit(hwnd);
        return 0;
    }
    // Explorer restarted or the taskbar was recreated: put our icon back.
    if (g_taskbar_created_message != 0u && msg == g_taskbar_created_message) {
        if (!g_quitting && !tray_add_icon()) tray_show_window(hwnd);
        return 0;
    }
    // Notification-area mouse events.
    if (g_callback_message != 0u && msg == g_callback_message) {
        UINT event = (UINT)LOWORD(lp);
        if (event == NIN_SELECT || event == NIN_KEYSELECT || event == WM_LBUTTONUP || event == WM_LBUTTONDBLCLK) {
            tray_show_window(hwnd);
        } else if (event == WM_CONTEXTMENU || event == WM_RBUTTONUP) {
            tray_show_menu(hwnd);
        }
        return 0;
    }
    if (msg == WM_CLOSE) {
        if (g_quitting || !g_icon_added) {
            WNDPROC orig = g_orig_wndproc;
            if (orig) return CallWindowProcW(orig, hwnd, msg, wp, lp);
            return DefWindowProcW(hwnd, msg, wp, lp);
        }
        // X / Alt+F4: keep running in the notification area instead of exiting.
        tray_set_visible(g_host, hwnd, FALSE);
        return 0;
    }
    if (msg == WM_NCDESTROY && g_hwnd == hwnd) {
        tray_remove_icon();
        WNDPROC orig = g_orig_wndproc;
        g_hwnd = NULL;
        g_host = 0u;
        g_orig_wndproc = NULL;
        LRESULT result = orig ? CallWindowProcW(orig, hwnd, msg, wp, lp) : DefWindowProcW(hwnd, msg, wp, lp);
        if (g_icon && g_icon_owned) (void)DestroyIcon(g_icon);
        g_icon = NULL;
        g_icon_owned = FALSE;
        return result;
    }
    WNDPROC orig = g_orig_wndproc;
    if (orig) return CallWindowProcW(orig, hwnd, msg, wp, lp);
    return DefWindowProcW(hwnd, msg, wp, lp);
}

static void tray_release_globals(void) {
    if (g_hwnd && IsWindow(g_hwnd) && g_orig_wndproc) {
        WNDPROC cur = (WNDPROC)GetWindowLongPtrW(g_hwnd, GWLP_WNDPROC);
        if (cur == tray_wndproc) {
            (void)SetWindowLongPtrW(g_hwnd, GWLP_WNDPROC, (LONG_PTR)g_orig_wndproc);
        }
    }
    if (g_icon && g_icon_owned) (void)DestroyIcon(g_icon);
    g_icon = NULL;
    g_icon_owned = FALSE;
    g_hwnd = NULL;
    g_host = 0u;
    g_orig_wndproc = NULL;
    g_quitting = FALSE;
}

static uint64_t tray_attach_failed(uint64_t host, HWND hwnd) {
    if (g_icon && g_icon_owned) (void)DestroyIcon(g_icon);
    g_icon = NULL;
    g_icon_owned = FALSE;
    g_hwnd = NULL;
    g_host = 0u;
    g_orig_wndproc = NULL;
    g_quitting = FALSE;
    // Fail open: the caller opens the window hidden on Windows expecting a tray icon, so show the
    // ordinary window again instead of leaving the app with no visible surface.
    if (blood_ui_set_visible(host, 1u) != 1u && hwnd && IsWindow(hwnd)) {
        (void)ShowWindow(hwnd, SW_SHOW);
        (void)SetForegroundWindow(hwnd);
    }
    return 0u;
}

/// Attaches the tray icon + close-to-tray subclass to the UI window for `host`, hides the window
/// (no-op when the caller already opened it hidden), and returns 1 on success. Returns 0 if the
/// window could not be found or the icon could not be added; the window is then shown and keeps
/// its normal close behavior.
uint32_t mateinate_tray_attach_host(uint64_t host) {
    HWND hwnd = (HWND)blood_win_hwnd_for_host(host);
    if (!hwnd || !IsWindow(hwnd)) return 0u;
    if (g_hwnd == hwnd && g_icon_added) {
        tray_set_visible(host, hwnd, FALSE);
        return 1u;
    }
    if (g_hwnd) {
        // Re-attaching to a different window: clean up the previous state first.
        tray_remove_icon();
        tray_release_globals();
    }
    g_callback_message = RegisterWindowMessageW(L"Mateinate.TrayCallback.v1");
    g_taskbar_created_message = RegisterWindowMessageW(L"TaskbarCreated");
    if (!g_callback_message || !g_taskbar_created_message) return tray_attach_failed(host, hwnd);

    HINSTANCE exe = GetModuleHandleW(NULL);
    int cx = GetSystemMetrics(SM_CXSMICON);
    int cy = GetSystemMetrics(SM_CYSMICON);
    g_icon = (HICON)LoadImageW(exe, MAKEINTRESOURCEW(1), IMAGE_ICON, cx, cy, LR_DEFAULTCOLOR);
    g_icon_owned = g_icon != NULL;
    if (!g_icon) {
        g_icon = LoadIconW(NULL, IDI_APPLICATION);
        g_icon_owned = FALSE;
    }
    if (!g_icon) return tray_attach_failed(host, hwnd);

    g_host = host;
    g_hwnd = hwnd;
    g_quitting = FALSE;
    WNDPROC prev = (WNDPROC)SetWindowLongPtrW(hwnd, GWLP_WNDPROC, (LONG_PTR)tray_wndproc);
    if (!prev) return tray_attach_failed(host, hwnd);
    g_orig_wndproc = prev;
    if (!tray_add_icon()) {
        (void)SetWindowLongPtrW(hwnd, GWLP_WNDPROC, (LONG_PTR)prev);
        return tray_attach_failed(host, hwnd);
    }
    // Normally the caller already opened the window with start_hidden; this also covers a caller
    // that opened it visible.
    tray_set_visible(host, hwnd, FALSE);
    return 1u;
}

/// Hides the app window to the notification area (Esc while the window is open).
uint32_t mateinate_tray_hide_host(uint64_t host) {
    if (!g_hwnd || !g_icon_added) return 0u;
    HWND hwnd = (HWND)blood_win_hwnd_for_host(host);
    if (!hwnd || hwnd != g_hwnd || !IsWindow(hwnd)) return 0u;
    tray_set_visible(host, hwnd, FALSE);
    return 1u;
}

/// Whether the tray-owned window is currently hidden (in the notification area or before the
/// first show). The UI loop uses this to skip rendering while hidden while keeping timers alive.
uint32_t mateinate_tray_window_hidden(void) {
    if (!g_hwnd || !IsWindow(g_hwnd)) return 0u;
    return IsWindowVisible(g_hwnd) && !IsIconic(g_hwnd) ? 0u : 1u;
}

/// Removes the tray icon, restores the original window procedure if the window still exists,
/// releases the loaded icon and the single-instance lock. Safe to call when nothing was attached.
uint32_t mateinate_tray_destroy(void) {
    if (active_icon) { DestroyIcon(active_icon); active_icon = NULL; }
    tray_remove_icon();
    tray_release_globals();
    if (g_instance_mutex) {
        (void)CloseHandle(g_instance_mutex);
        g_instance_mutex = NULL;
    }
    return 1u;
}
