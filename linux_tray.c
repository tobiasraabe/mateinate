#include <gio/gio.h>
#include "tray.h"

#define WATCHER "org.kde.StatusNotifierWatcher"
#define ITEM "org.kde.StatusNotifierItem"
#define MENU "com.canonical.dbusmenu"
#define PATH "/StatusNotifierItem"
extern uint64_t blood_ui_set_visible(uint64_t, uint64_t);
static GApplication *app;
static GDBusConnection *bus;
static GDBusProxy *watcher;
static guint item_id, menu_id, revision, generation;
static uint64_t host;
static gboolean hidden, registered, available;

static void show(void) {
    if (host && blood_ui_set_visible(host, 1)) hidden = FALSE;
}

uint32_t mateinate_single_instance_claim(uint32_t testing) {
    if (testing) return 1;
    app = g_application_new("io.github.tobiasraabe.mateinate", 0);
    g_signal_connect_swapped(app, "activate", G_CALLBACK(show), NULL);
    if (!g_application_register(app, NULL, NULL)) return 1;
    if (!g_application_get_is_remote(app)) return 1;
    g_application_activate(app);
    g_dbus_connection_flush_sync(g_application_get_dbus_connection(app), NULL, NULL);
    g_object_unref(app);
    app = NULL;
    return 0;
}

static const char xml[] =
    "<node><interface name='" ITEM "'>"
    "<property name='Category' type='s' access='read'/>"
    "<property name='Id' type='s' access='read'/>"
    "<property name='Title' type='s' access='read'/>"
    "<property name='Status' type='s' access='read'/>"
    "<property name='IconName' type='s' access='read'/>"
    "<property name='ItemIsMenu' type='b' access='read'/>"
    "<property name='Menu' type='o' access='read'/>"
    "<method name='Activate'><arg type='i'/><arg type='i'/></method>"
    "<signal name='NewIcon'/><signal name='NewTitle'/>"
    "</interface><interface name='" MENU "'>"
    "<property name='Version' type='u' access='read'/>"
    "<method name='GetLayout'><arg type='i'/><arg type='i'/><arg type='as'/>"
    "<arg type='u' direction='out'/><arg type='(ia{sv}av)' direction='out'/></method>"
    "<method name='GetGroupProperties'><arg type='ai'/><arg type='as'/>"
    "<arg type='a(ia{sv})' direction='out'/></method>"
    "<method name='Event'><arg type='i'/><arg type='s'/><arg type='v'/><arg type='u'/></method>"
    "<method name='AboutToShow'><arg type='i'/><arg type='b' direction='out'/></method>"
    "<signal name='LayoutUpdated'><arg type='u'/><arg type='i'/></signal>"
    "</interface></node>";

static GVariant *property(GDBusConnection *c, const char *from, const char *path,
                          const char *iface, const char *name, GError **err, gpointer data) {
    if (!strcmp(name,"Version")) return g_variant_new_uint32(3);
    if (!strcmp(name,"Menu")) return g_variant_new_object_path("/Menu");
    if (!strcmp(name,"ItemIsMenu")) return g_variant_new_boolean(FALSE);
    if (!strcmp(name,"Category")) return g_variant_new_string("ApplicationStatus");
    if (!strcmp(name,"Status")) return g_variant_new_string("Active");
    if (!strcmp(name,"Id")) return g_variant_new_string("mateinate");
    if (!strcmp(name,"IconName")) return g_variant_new_string(last_flags & 1 ? "weather-clear" : "weather-clear-night");
    return g_variant_new_string("Mateinate");
}

enum { STATUS = 5, CHOICES = 6 };
static const int root[] = {STATUS, OPEN, CHOICES, STOP, DISPLAY, QUIT};
static const char *labels[] = {"", "Open Mateinate", "Quit Mateinate", "Stop session",
                               "Keep screen on", status_text, "Keep awake for"};
static GVariant *properties(int id) {
    GVariantBuilder b;
    g_variant_builder_init(&b, G_VARIANT_TYPE("a{sv}"));
    if (id == 0 || id == CHOICES)
        g_variant_builder_add(&b, "{sv}", "children-display", g_variant_new_string("submenu"));
    if (id == STOP || id == STATUS)
        g_variant_builder_add(&b, "{sv}", "enabled", g_variant_new_boolean(id == STOP && (last_flags & 1)));
    if (id == DISPLAY) {
        g_variant_builder_add(&b, "{sv}", "toggle-type", g_variant_new_string("checkmark"));
        g_variant_builder_add(&b, "{sv}", "toggle-state", g_variant_new_int32(!!(last_flags & 2)));
    }
    const char *label = id >= FIRST_DURATION && id <= FOREVER ? durations[id-FIRST_DURATION] :
                        id > 0 && id <= CHOICES ? labels[id] : "";
    if (*label) g_variant_builder_add(&b, "{sv}", "label", g_variant_new_string(label));
    return g_variant_builder_end(&b);
}
static GVariant *layout(int id) {
    GVariantBuilder b;
    g_variant_builder_init(&b, G_VARIANT_TYPE("av"));
    if (!id) for (unsigned i=0; i<G_N_ELEMENTS(root); ++i)
        g_variant_builder_add(&b,"v",layout(root[i]));
    if (id == CHOICES) for (int i=FIRST_DURATION; i<=FOREVER; ++i)
        g_variant_builder_add(&b,"v",layout(i));
    return g_variant_new("(i@a{sv}av)",id,properties(id),&b);
}

static void method(GDBusConnection *c, const char *from, const char *path, const char *iface,
                   const char *name, GVariant *args, GDBusMethodInvocation *call, gpointer data) {
    GVariant *reply = NULL;
    int id;
    if (!strcmp(name,"Activate")) show();
    else if (!strcmp(name,"GetLayout")) {
        g_variant_get_child(args,0,"i",&id);
        reply = g_variant_new("(u@(ia{sv}av))",revision,layout(id));
    } else if (!strcmp(name,"GetGroupProperties")) {
        GVariantBuilder b;
        g_variant_builder_init(&b,G_VARIANT_TYPE("a(ia{sv})"));
        GVariant *ids = g_variant_get_child_value(args,0);
        for (gsize i=0; i<g_variant_n_children(ids); ++i) {
            g_variant_get_child(ids,i,"i",&id);
            g_variant_builder_add(&b,"(i@a{sv})",id,properties(id));
        }
        g_variant_unref(ids);
        reply = g_variant_new("(a(ia{sv}))",&b);
    } else if (!strcmp(name,"AboutToShow")) reply = g_variant_new("(b)",FALSE);
    else if (!strcmp(name,"Event")) {
        const char *event;
        g_variant_get_child(args,0,"i",&id);
        g_variant_get_child(args,1,"&s",&event);
        if (!strcmp(event,"clicked")) {
            if (id == OPEN) show();
            else if ((id >= QUIT && id <= DISPLAY) || (id >= FIRST_DURATION && id <= FOREVER)) pending = id;
        }
    }
    g_dbus_method_invocation_return_value(call,reply);
}

static void refresh(void) {
    GVariant *v = g_dbus_proxy_get_cached_property(watcher,"IsStatusNotifierHostRegistered");
    available = registered && v && g_variant_is_of_type(v,G_VARIANT_TYPE_BOOLEAN) && g_variant_get_boolean(v);
    if (v) g_variant_unref(v);
    if (!available && hidden) show();
}
static void registration(GObject *proxy, GAsyncResult *r, gpointer token) {
    GVariant *reply = g_dbus_proxy_call_finish(G_DBUS_PROXY(proxy),r,NULL);
    if (watcher && GPOINTER_TO_UINT(token) == generation) {
        registered = reply != NULL;
        refresh();
    }
    if (reply) g_variant_unref(reply);
}
static void owner_changed(void) {
    ++generation;
    registered = FALSE;
    refresh();
    char *owner = g_dbus_proxy_get_name_owner(watcher);
    if (!owner) return;
    g_free(owner);
    g_dbus_proxy_call(watcher,"RegisterStatusNotifierItem",g_variant_new("(s)",PATH),
                      G_DBUS_CALL_FLAGS_NONE,3000,NULL,registration,GUINT_TO_POINTER(generation));
}

uint32_t mateinate_tray_attach_host(uint64_t h) {
    host = h;
    if (!app || !(bus = g_application_get_dbus_connection(app))) return 0;
    GDBusNodeInfo *node = g_dbus_node_info_new_for_xml(xml,NULL);
    if (!node) return 0;
    static const GDBusInterfaceVTable api = { .method_call=method, .get_property=property };
    item_id = g_dbus_connection_register_object(bus,PATH,node->interfaces[0],&api,NULL,NULL,NULL);
    menu_id = g_dbus_connection_register_object(bus,"/Menu",node->interfaces[1],&api,NULL,NULL,NULL);
    g_dbus_node_info_unref(node);
    if (!item_id || !menu_id) return 0;
    watcher = g_dbus_proxy_new_sync(bus,G_DBUS_PROXY_FLAGS_DO_NOT_AUTO_START,NULL,WATCHER,
                                    "/StatusNotifierWatcher",WATCHER,NULL,NULL);
    if (!watcher) return 0;
    g_signal_connect(watcher,"notify::g-name-owner",G_CALLBACK(owner_changed),NULL);
    g_signal_connect(watcher,"g-properties-changed",G_CALLBACK(refresh),NULL);
    owner_changed();
    return 1;
}
uint32_t mateinate_tray_hide_host(uint64_t h) {
    if (!h || !available || !blood_ui_set_visible(h,0)) return 0;
    hidden = TRUE;
    return 1;
}
uint32_t mateinate_tray_window_hidden(void) { return hidden; }
uint64_t mateinate_tray_poll(uint64_t flags, uint64_t seconds) {
    for (int i=0; i<32 && g_main_context_iteration(NULL,FALSE); ++i) {}
    if (bus && g_dbus_connection_is_closed(bus)) {
        available = FALSE;
        if (hidden) show();
    }
    int changed = (last_flags ^ flags) & 1;
    if (bus && update_status(flags,seconds) && available) {
        if (changed) g_dbus_connection_emit_signal(bus,NULL,PATH,ITEM,"NewIcon",NULL,NULL);
        g_dbus_connection_emit_signal(bus,NULL,"/Menu",MENU,"LayoutUpdated",
                                      g_variant_new("(ui)",++revision,0),NULL);
    }
    return take_command();
}
uint32_t mateinate_tray_destroy(void) {
    if (bus) g_dbus_connection_flush_sync(bus,NULL,NULL);
    if (item_id) g_dbus_connection_unregister_object(bus,item_id);
    if (menu_id) g_dbus_connection_unregister_object(bus,menu_id);
    item_id = menu_id = 0;
    ++generation;
    g_clear_object(&watcher);
    g_clear_object(&app);
    bus = NULL;
    host = 0;
    return 1;
}
