import sys
import dbus, dbus.service, dbus.mainloop.glib, subprocess
from gi.repository import GLib
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus=dbus.SessionBus()
name='org.kde.StatusNotifierWatcher'
exe=sys.argv[1]
p=subprocess.Popen([exe],stdout=subprocess.PIPE,text=True)
def expect(x):
    v=p.stdout.readline().strip()
    print(v,flush=True)
    assert v==x
expect('ready')
loop=GLib.MainLoop()
class Watch(dbus.service.Object):
    @dbus.service.method('org.freedesktop.DBus.Properties',in_signature='s',out_signature='a{sv}')
    def GetAll(self,i): return {'IsStatusNotifierHostRegistered':dbus.Boolean(True)}
    @dbus.service.method(name,in_signature='s',out_signature='')
    def RegisterStatusNotifierItem(self,item):
        assert item=='/StatusNotifierItem'
        loop.quit()
w=Watch(bus,'/StatusNotifierWatcher')
bus.request_name(name)
GLib.timeout_add(3000,loop.quit)
loop.run()
expect('hidden')
subprocess.run([exe],check=True,timeout=4)
expect('shown')
m=dbus.Interface(bus.get_object('io.github.tobiasraabe.mateinate','/Menu'),'com.canonical.dbusmenu')
assert '15 minutes' in str(m.GetLayout(0,-1,[]))
m.Event(10,'clicked',0,0)
expect('hidden')
bus.release_name(name)
expect('shown')
m.Event(2,'clicked',0,0)
assert p.wait(timeout=2)==0
