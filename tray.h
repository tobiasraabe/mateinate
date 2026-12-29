#pragma once
#include <stdint.h>
#include <stdio.h>

// Commands shared with tray_command in main.blood. Open is handled locally.
enum { OPEN = 1, QUIT, STOP, DISPLAY, FIRST_DURATION = 10, FOREVER = 14 };
static const char *durations[] = {"15 minutes", "30 minutes", "1 hour", "2 hours", "Indefinitely"};
static char status_text[64];
static uint64_t pending, last_flags = UINT64_MAX, last_seconds;
static int update_status(uint64_t flags, uint64_t seconds) {
    if (flags == last_flags && seconds == last_seconds) return 0;
    last_flags = flags;
    last_seconds = seconds;
    if (!(flags & 1)) snprintf(status_text, sizeof status_text, "Idle");
    else if (flags & 4) snprintf(status_text, sizeof status_text, "Awake indefinitely");
    else snprintf(status_text, sizeof status_text, "Awake - %llu:%02llu remaining",
                  (unsigned long long)(seconds / 60), (unsigned long long)(seconds % 60));
    return 1;
}
static uint64_t take_command(void) {
    uint64_t cmd = pending;
    pending = 0;
    return cmd;
}
