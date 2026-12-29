#include "linux_tray.c"
#include <unistd.h>
uint64_t blood_ui_set_visible(uint64_t h,uint64_t v) { puts(v?"shown":"hidden"); fflush(stdout); return 1; }
int main(void) {
    if (!mateinate_single_instance_claim(0)) return 0;
    if (!mateinate_tray_attach_host(1)) return 2;
    if (mateinate_tray_hide_host(1)) return 3;
    puts("ready"); fflush(stdout);
    int seen=0;
    for (int i=0;i<1000;i++) {
        int cmd = mateinate_tray_poll(3,120);
        if (cmd==10) mateinate_tray_hide_host(1);
        if (cmd==QUIT) break;
        if (available && !seen++) mateinate_tray_hide_host(1);
        usleep(10000);
    }
    mateinate_tray_destroy();
    return 0;
}
