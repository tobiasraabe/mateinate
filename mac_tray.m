#import <AppKit/AppKit.h>
#include <errno.h>
#include <sys/file.h>
#include <unistd.h>
#include "tray.h"

extern uint64_t blood_ui_set_visible(uint64_t, uint64_t);
static uint64_t host;
static int lock_fd = -1;
static NSString *const reopenName = @"io.github.tobiasraabe.mateinate.show";
static NSStatusItem *item;
static NSWindow *window;
static NSMenuItem *statusRow, *screenRow, *stopRow;
static id observer;

static void show(void) {
    if (!host) return;
    blood_ui_set_visible(host, 1);
    if (window.miniaturized) [window deminiaturize:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [window makeKeyAndOrderFront:nil];
}

uint32_t mateinate_single_instance_claim(uint32_t testing) {
    if (testing) return 1;
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"mateinate.lock"];
    lock_fd = open(path.fileSystemRepresentation, O_CREAT|O_RDWR|O_CLOEXEC|O_NOFOLLOW, 0600);
    if (lock_fd < 0) return 1;
    NSDistributedNotificationCenter *center = NSDistributedNotificationCenter.defaultCenter;
    if (flock(lock_fd, LOCK_EX|LOCK_NB) < 0) {
        int busy = errno == EWOULDBLOCK;
        close(lock_fd);
        lock_fd = -1;
        if (busy) [center postNotificationName:reopenName object:nil userInfo:nil deliverImmediately:YES];
        return !busy;
    }
    observer = [center addObserverForName:reopenName object:nil queue:NSOperationQueue.mainQueue
                              usingBlock:^(NSNotification *note) { show(); }];
    return 1;
}

uint32_t mateinate_tray_hide_host(uint64_t h) {
    return h && item.visible && blood_ui_set_visible(h, 0);
}

// Forward resize, input and rendering callbacks to the original Blood delegate.
@interface MateForwarder : NSObject
@property(nonatomic,strong) id original;
@end
@implementation MateForwarder
- (BOOL)respondsToSelector:(SEL)sel {
    return [super respondsToSelector:sel] || [self.original respondsToSelector:sel];
}
- (id)forwardingTargetForSelector:(SEL)sel { return self.original; }
@end

// Finder and Dock relaunches are routed directly to the running application.
@interface MateReopen : MateForwarder <NSApplicationDelegate>
@end
@implementation MateReopen
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible {
    show();
    return NO;
}
@end
static MateReopen *dock;

@interface MateMenu : MateForwarder <NSWindowDelegate>
@end
@implementation MateMenu
- (BOOL)windowShouldClose:(NSWindow *)sender {
    if (mateinate_tray_hide_host(host)) return NO;
    return [self.original windowShouldClose:sender];
}
- (void)selectItem:(NSMenuItem *)sender {
    if (sender.tag == OPEN) show();
    else pending = sender.tag;
}
@end
static MateMenu *handler;

static NSMenuItem *row(NSMenu *menu, NSString *title, NSInteger tag) {
    NSMenuItem *entry = [menu addItemWithTitle:title action:tag ? @selector(selectItem:) : NULL keyEquivalent:@""];
    entry.target = handler;
    entry.tag = tag;
    return entry;
}

static NSImage *gourd(BOOL active) {
    NSImage *image = [NSImage imageWithSize:NSMakeSize(18,18) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [NSColor.blackColor set];
        NSBezierPath *cup = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(3,2,12,11)];
        cup.lineWidth = 1.6;
        if (active) [cup fill]; else [cup stroke];
        NSBezierPath *rim = [NSBezierPath bezierPath];
        rim.lineWidth = 2;
        [rim moveToPoint:NSMakePoint(3,13)];
        [rim lineToPoint:NSMakePoint(15,13)];
        [rim moveToPoint:NSMakePoint(11,12)];
        [rim lineToPoint:NSMakePoint(15,17)];
        [rim stroke];
        return YES;
    }];
    [image setTemplate:YES];
    return image;
}

uint32_t mateinate_tray_attach_host(uint64_t h) {
    host = h;
    for (NSWindow *w in NSApp.windows) if ([w.title isEqualToString:@"Mateinate"]) { window = w; break; }
    if (!window) return 0;
    dock = [MateReopen new];
    dock.original = NSApp.delegate;
    NSApp.delegate = dock;
    item = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    if (!item) return 0;
    handler = [MateMenu new];
    handler.original = window.delegate;
    window.delegate = handler;
    NSMenu *menu = [NSMenu new];
    menu.autoenablesItems = NO;
    statusRow = row(menu, @"Idle", 0);
    statusRow.enabled = NO;
    row(menu, @"Open Mateinate", OPEN);
    NSMenu *choices = [NSMenu new];
    row(menu, @"Keep awake for", 0).submenu = choices;
    for (int i = 0; i < 5; i++) row(choices, @(durations[i]), FIRST_DURATION+i);
    stopRow = row(menu, @"Stop session", STOP);
    screenRow = row(menu, @"Keep screen on", DISPLAY);
    [menu addItem:NSMenuItem.separatorItem];
    row(menu, @"Quit Mateinate", QUIT);
    item.menu = menu;
    item.button.image = gourd(NO);
    return 1;
}

uint64_t mateinate_tray_poll(uint64_t flags, uint64_t seconds) {
    BOOL changed = (flags ^ last_flags) & 1;
    if (item && update_status(flags, seconds)) {
        if (changed) item.button.image = gourd(flags & 1);
        statusRow.title = [NSString stringWithUTF8String:status_text];
        item.button.toolTip = statusRow.title;
        stopRow.enabled = (flags & 1) != 0;
        screenRow.state = (flags & 2) ? NSControlStateValueOn : NSControlStateValueOff;
    }
    return take_command();
}
uint32_t mateinate_tray_window_hidden(void) {
    return window && (!window.visible || window.miniaturized);
}
uint32_t mateinate_tray_destroy(void) {
    if (dock) NSApp.delegate = dock.original;
    dock = nil;
    if (handler) window.delegate = handler.original;
    if (item) [NSStatusBar.systemStatusBar removeStatusItem:item];
    if (observer) [NSDistributedNotificationCenter.defaultCenter removeObserver:observer];
    observer = nil;
    item = nil;
    window = nil;
    handler = nil;
    host = 0;
    if (lock_fd >= 0) close(lock_fd);
    lock_fd = -1;
    return 1;
}
