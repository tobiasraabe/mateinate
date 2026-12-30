# Developing Mateinate

## Building from source

Install [Blood](https://github.com/anomalyco/blood) and the tools for your platform. The project uses Blood `v0.0.26` and pins its dependencies in [package.lock](../package.lock). Node.js is only needed when regenerating artwork.

| Platform | Needs |
| --- | --- |
| Windows 10/11 x64 | Clang 16+, `lld-link`, MSVC C++ Build Tools and a Windows SDK. Blood `ui` targets Direct3D 12 / DirectWrite natively. |
| macOS 15+ Apple Silicon | Xcode Command Line Tools 16.3 or newer. No extra libraries: `/usr/bin/caffeinate` ships with macOS. |
| Linux x86-64 | Clang 19+, `wgpu-native` v29, GLib/GIO, Wayland/XCB/xkbcommon/FreeType/HarfBuzz/Fontconfig development packages, and `systemd-inhibit` at runtime. See the [Blood `ui` README](https://github.com/anomalyco/blood/blob/dev/pkg/ui/README.md) for the exact Linux setup. |

From the repository root, fetch the dependencies and run the app.

```sh
blood pkg fetch
blood run
```

To build a standalone executable, choose the command for your platform.

```sh
blood build -o mateinate.exe        # Windows
blood build -o mateinate            # macOS / Linux
```

On Windows, the standalone executable opens without a console window.

## Testing

```sh
blood check
blood test
blood lint
```

The tests cover session timing, input handling, layout and animation. To check the native behavior, start a short session and confirm that the header shows **Awake**. Toggle the screen setting, change the duration, then press **Stop**. With a tray or menu bar item, verify that closing the window preserves an active session and relaunching restores the same instance. Let the timer expire while hidden and verify the OS power request disappears. Start again and choose **Quit Mateinate** to check immediate release. On Linux without a tray, closing should quit.

## Architecture

| File | Responsibility |
| --- | --- |
| [core.blood](../core.blood) | Calculates deadlines, formats the countdown and decides when to request or release a hold. |
| [platform.blood](../platform.blood) | Reads the clocks and manages native sleep requests. |
| [linux_tray.c](../linux_tray.c) | GIO session activation, StatusNotifierItem and D-Bus menu. |
| [mac_tray.m](../mac_tray.m) | AppKit menu bar and relaunch handling. |
| [win_tray.c](../win_tray.c) | Windows tray menu, single-instance lock and clean installer shutdown. |
| [main.blood](../main.blood) | Opens the window, handles messages and schedules timer and animation updates. |
| [screen.blood](../screen.blood) | Lays out the controls, handles editable fields and calculates animation poses. |
| [serra.blood](../serra.blood) | Loads textures, positions the layers and draws the live effects. |
| [package.blood](../package.blood) | Declares dependencies, native symbols and Windows packaging settings. |

**Until** chooses the next occurrence of the requested local time. The app converts that interval to a monotonic deadline, so a daylight-saving change during a session can shift the local end time.

### Platform mechanisms

| Platform | While active | On stop / expiry / exit |
| --- | --- | --- |
| Windows | `SetThreadExecutionState(ES_CONTINUOUS \| ES_SYSTEM_REQUIRED \| ES_DISPLAY_REQUIRED)` — the display bit is included only while the display option is on. | `SetThreadExecutionState(ES_CONTINUOUS)`; if the process exits first, Windows drops the thread's request automatically. |
| macOS | `/usr/bin/caffeinate` with `-i -m -s`, plus `-d` when the display option is on, and `-w <our pid>`. It holds assertions while Mateinate lives and exits by itself if Mateinate disappears. | The helper is sent `SIGTERM`, releasing the assertions immediately. |
| Linux | `systemd-inhibit --mode=block --what=sleep` (or `idle:sleep` when the display option is on) runs a tiny `sh` loop that watches Mateinate's PID. | The helper is sent `SIGTERM`; if Mateinate crashes, the loop notices the missing parent within two seconds and exits, releasing the inhibitor. |

On Linux the display option adds `idle` to the logind inhibitor; whether that also keeps the physical screen lit depends on the desktop environment honoring logind idle inhibitors. If a helper cannot start, the session unwinds and a warning under the timer names what failed.

## Artwork

The editable SVG layers live in [assets/serra](../assets/serra). After editing them, regenerate the embedded textures from the repository root.

```sh
cd tools/serra
npm ci --ignore-scripts
npm run build
cd ../..
blood check
blood test
```

Commit the SVGs, updated icons and regenerated `serra_assets.blood` together. The normal Blood build uses the checked-in textures and needs neither Node nor resvg. The generator rasterizes at 3× with resvg, converts premultiplied pixels to straight-alpha RGBA and packs repeated colors into runs. At window creation, the app caches 15 packet angles and 29 thermos angles for hosts that ignore image rotation. During animation, Blood positions and fades the layers and draws the falling yerba, stream and steam on a transparent canvas.

### App icon

The [artwork build](#artwork) also generates the icon family from the gourd and yerba SVGs. Edit the composition in [icon.cjs](../tools/serra/)icon.cjs). At 32 px and below a single gold band replaces the zigzag pattern and the bombilla is thicker.

| Asset | Purpose |
| --- | --- |
| `assets/mateinate.svg` | Standalone SVG of the terracotta gourd, sunrise and hills. |
| `assets/mateinate-512.png` | Transparent 512 px raster for documentation, Linux `.desktop` / icon themes and further platform packaging. |
| `assets/mateinate.ico` | Multi-resolution Windows icon (16, 24, 32, 48, 64, 128, 256 px). |

`package.blood` embeds `assets/mateinate.ico` plus `VERSIONINFO` strings (`ProductName`, `FileDescription`, `CompanyName`, `LegalCopyright`) directly into the PE through Blood's `windows: Windows { .. }` manifest section. Explorer and the taskbar read that embedded group; Blood's `ui` package loads group 1 from the same executable for the window title bar and Alt-Tab, so no separate icon file is needed at runtime.
