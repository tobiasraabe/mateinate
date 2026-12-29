# Mateinate

A traditional mate / chimarrão–themed keep-awake app, built in [Blood](https://github.com/anomalyco/blood) with its native GPU `ui` package.

Repository: [github.com/tobiasraabe/mateinate](https://github.com/tobiasraabe/mateinate)

<p align="center">
  <img src="docs/animations/serra.png" width="456" alt="Mateinate starts at night. The sun rises, yerba fills the gourd and the thermos pours hot water. Stopping returns the scene to night.">
</p>

Mateinate is a small caffeinate-style app for Windows, macOS and Linux. Choose how long to keep the machine awake, press **Start**, and it asks the OS to hold the system awake until the timer runs out or you press **Stop**. The header shows Awake only after the system accepts the request.

## What it does

- **Three explicit timing tabs** — **Quick**, **Hours**, **Until**. One tab is active at a time and only that mode's input is shown; switching tabs or changing a value while active restarts the countdown from now.
  - **Quick** is the default: fixed `15m` / `30m` / `1h` / `2h` chips and `∞` (open-ended). The last Quick choice is remembered when you come back from another tab.
  - **Hours** is a real editable number field: type any whole number from **1–24**, or use the small `−` / `+` nudges. The timer previews `3:00:00`, `7:00:00`, and so on.
  - **Until** is a typed **24-hour clock field**: `until [21] : [30]`. Hours accept `00–23` and minutes `00–59`; there is no AM/PM switch. Invalid drafts never change the stored target and normalize back when you switch tabs or press Start.
- **Mouse-wheel number editing** — while in **Hours**, scroll anywhere over the tile to step the value; in **Until**, scroll over the hour or minute field to change that part. Wheel up increases, wheel down decreases. Custom hours clamp at `1` and `24`; clock fields wrap (`23 → 00`, `00 → 23`; `59 → 00`, `00 → 59`). Small trackpad deltas accumulate so one gentle swipe is one step, not a burst.
- **Real OS holds** — Windows uses `SetThreadExecutionState`; macOS uses `caffeinate -dims -w <pid>`; Linux uses `systemd-inhibit --mode=block` with a watchdog helper.
- **System + Wi-Fi first, display optional** — a session always holds the system awake, which keeps the network stack and Wi-Fi alive. **Keep the screen on** is a separate, description-free toggle: turn it off and the display may dim or sleep while the machine and its network stay up.
- **Serra landscape** — A moonlit valley turns to daylight when a session starts. Yerba falls into the gourd before the thermos pours hot water. Stop or let the timer expire to return to night.
- **Countdown** — The large timer above the valley uses smaller type for long durations. Open-ended sessions show ∞. Until shows the target clock time before starting and a countdown with the target underneath while active.
- **Session status** — The header shows whether the screen stays on or may sleep during an active session.
- **Traditional mate art & app icon** — the gourd, bombilla and Brazilian hot-water thermos, with warm label yellow, bottle-glass greens, cream paper and a terracotta accent. No third-party branding. The matching app icon is embedded in the Windows executable and used for Explorer, taskbar, title bar and Alt-Tab.
- **Safe cleanup** — stopping, timer expiry, closing the window, or pressing `Esc` releases the hold. If the app crashes, the macOS and Linux helpers also exit on their own.
- **Cross-platform UI** — one Blood `ui` layout for all three desktops; no network access, no background service or tray process.

### How the scene works

[View the four stages as still images](docs/screenshots/serra.png).

The artwork fills a 456 × 192 point landscape. The header and timer share its sky. Georgia is used when available, with a fallback to system fonts.

- **First 2.2 seconds** — The sun rises, the packet tips and the gourd fills with yerba.
- **Next 2 seconds** — The thermos moves into position, pours and returns upright. GPU-driven wisps of steam continue while the session is active.
- **Stop or expiry** — The water drains and night returns over 0.9 seconds. Stopping during sunrise fades the partially lit sky without starting a pour.

The timer starts immediately. The animation never delays a hold or its release.

### Editing the artwork

The editable SVG layers live in [assets/serra](assets/serra). After editing them, regenerate the embedded textures from the repository root.

```sh
cd tools/serra
npm ci --ignore-scripts
npm run build
cd ../..
blood check
blood test
```

Commit the SVGs, updated icons and regenerated `serra_assets.blood` together. The normal Blood build uses the checked-in textures and needs neither Node nor resvg. The generator rasterizes at 3× with resvg, converts premultiplied pixels to straight-alpha RGBA and packs repeated colors into runs. At window creation, the app caches 15 packet angles and 29 thermos angles for hosts that ignore image rotation. During animation, Blood positions and fades the layers and draws the falling yerba, stream and steam on a transparent canvas.

## Run it

Install Blood from <https://github.com/anomalyco/blood> (this project was built with `v0.0.26`), then from this folder:

```sh
blood check
blood test
blood lint
blood run
```

Build a standalone binary:

```sh
blood build -o mateinate.exe        # Windows
blood build -o mateinate            # macOS / Linux
```

The checked-in `package.lock` pins the `ui` and `motion` dependencies; `blood pkg fetch` (or `blood test`) fetches them on a new machine.

On Windows the manifest links the executable with `/SUBSYSTEM:WINDOWS`, so double-clicking `mateinate.exe` opens only the app window, with no console window behind it. `blood run` is a terminal command, so it naturally uses the terminal it was started from; use the built `.exe` for a clean launch.

### Requirements

| Platform | Needs |
| --- | --- |
| Windows 10/11 x64 | Clang 16+, `lld-link`, MSVC C++ Build Tools and a Windows SDK. Blood `ui` targets Direct3D 12 / DirectWrite natively. |
| macOS 15+ Apple Silicon | Xcode Command Line Tools 16.3 or newer. No extra libraries: `/usr/bin/caffeinate` ships with macOS. |
| Linux x86-64 | Clang 19+, `wgpu-native` v29, Wayland/XCB/xkbcommon/FreeType/HarfBuzz/Fontconfig development packages, and `systemd-inhibit` at runtime. See the [Blood `ui` README](https://github.com/anomalyco/blood/blob/dev/pkg/ui/README.md) for the exact Linux setup. |

No administrator rights are needed at runtime on any platform.

### Using the timing tabs

| Tab | Input | Preview while resting | While active |
| --- | --- | --- | --- |
| **Quick** | `15m` `30m` `1h` `2h` `∞` chips | Preview countdown or `∞` | Countdown + draining ring; open-ended gets the orbiting sweep |
| **Hours** | Typed number `1–24` (plus small `−` / `+` nudges and mouse wheel) | `N:00:00` | Countdown over `N` hours |
| **Until** | Typed 24-hour `HH : MM` (`00–23` / `00–59`, mouse wheel on each field) | Target time, e.g. `21:30` | Countdown + `AWAKE UNTIL 21:30` |

- Typing a valid value updates the timer immediately; an empty or out-of-range draft never changes the stored target and is normalized on tab switch or Start.
- `Until` means the next occurrence of that local clock time: if it is still ahead today, it means today; if it has passed (or is the current minute), it means tomorrow.
- The wait is computed from local wall-clock fields, so a daylight-saving transition during the wait can shift the actual wake-up instant by the offset.
- Changing any mode or value while a session is running restarts the timer from that moment without releasing the OS hold. Switching modes while resting clears any old completion/stop notice.

### Screen off, Wi-Fi still up

You do **not** need to keep the screen lit to keep Wi-Fi alive. Mateinate always prevents system sleep first; keeping the display awake is an independent extra bit:

| Desired mode | Keep the screen on | What the OS is asked to hold | What may sleep |
| --- | --- | --- | --- |
| Screen lit, network up | On | System + network stack + display | Nothing while active |
| Screen off, network up | Off | System + network stack only | Display / screen blanking |
| Resting | Either | Nothing | System, network, display all follow normal power settings |

That maps to the native APIs like this:

- **Windows:** `SetThreadExecutionState` always includes `ES_CONTINUOUS | ES_SYSTEM_REQUIRED`; `ES_DISPLAY_REQUIRED` is added only when the screen option is on.
- **macOS:** `caffeinate -i -m -s -w <pid>` always holds system/idle/disk assertions; `-d` (display) is added only when the screen option is on.
- **Linux:** `systemd-inhibit --what=sleep` always blocks system sleep; `idle` is added to `--what` only when the screen option is on.

With the screen option off, the running header reads “Awake · Screen may sleep”.

A practical caveat: this prevents the operating system from sleeping the machine and suspending the network stack. A Wi-Fi adapter driver configured to aggressively power-save, a VPN reconnecting, or a router/ISP drop can still interrupt connectivity; those are outside what a keep-awake app controls.

### Controls

- Pick a mode tab, fill in its input (type, nudge, or mouse wheel), toggle **Keep the screen on**, then press **Start** / **Stop**.
- `Tab` / `Shift+Tab` moves focus, including into the editable fields; `Enter` or `Space` activates focused tabs, chips, nudges and the main button; fields accept typing, selection, copy/paste and normal caret keys.
- `Ctrl+A` selects a field's current value, so typing a new number replaces it.
- `Esc` closes the window and releases the hold.
- The timer ticks five times per second, but countdown labels only change once per second; GPU drift animates the steam. The preparation and drain transitions request redraws every 16 ms.

## App icon

<img src="assets/mateinate-512.png" width="112" alt="Terracotta mate gourd against the sunrise over Serra">

The [artwork build](#editing-the-artwork) also generates the icon family from the gourd and yerba SVGs. Edit the composition in [icon.cjs](tools/serra/icon.cjs). At 32 px and below a single gold band replaces the zigzag pattern and the bombilla is thicker.

| Asset | Purpose |
| --- | --- |
| `assets/mateinate.svg` | Standalone SVG of the terracotta gourd, sunrise and hills. |
| `assets/mateinate-512.png` | Transparent 512 px raster for documentation, Linux `.desktop` / icon themes and further platform packaging. |
| `assets/mateinate.ico` | Multi-resolution Windows icon (16, 24, 32, 48, 64, 128, 256 px). |

`package.blood` embeds `assets/mateinate.ico` plus `VERSIONINFO` strings (`ProductName`, `FileDescription`, `CompanyName`, `LegalCopyright`) directly into the PE through Blood's `windows: Windows { .. }` manifest section. Explorer and the taskbar read that embedded group; Blood's `ui` package loads group 1 from the same executable for the window title bar and Alt-Tab, so no separate icon file is needed at runtime.

## How it is put together

| File | Role |
| --- | --- |
| `core.blood` | Pure session model: Quick presets, `quick_open` memory, custom hours clamping, 24-hour clock part helpers, "until" delay math, countdown formatting, progress, notice clearing, hold/release/acquire command vocabulary. No clock reads or OS calls. 22 unit tests. |
| `platform.blood` | Platform layer: Windows direct FFI to `kernel32!SetThreadExecutionState`; macOS/Linux detached helper processes via `std.sys.spawn_io`; `now_moment` reads monotonic + local wall clocks. 2 tests. |
| `screen.blood` | Window layout, adaptive countdown font, editable-field and wheel draft logic, mode tabs, chimarrão timing, accessible labels and headless layout/edit/routing/animation tests. |
| `serra.blood` | Texture loading, sprite positioning, rotation cache and live canvas effects. |
| `main.blood` | Window setup, epoch-based timer and animation scheduling, ambient service providers. |
| `package.blood` | Dependencies (`ui`, `motion`), Windows icon/version metadata, GUI subsystem, and the `SetThreadExecutionState` FFI symbol allowlist. |

### Platform mechanisms

| Platform | While active | On stop / expiry / exit |
| --- | --- | --- |
| Windows | `SetThreadExecutionState(ES_CONTINUOUS \| ES_SYSTEM_REQUIRED \| ES_DISPLAY_REQUIRED)` — the display bit is included only while the display option is on. | `SetThreadExecutionState(ES_CONTINUOUS)`; if the process exits first, Windows drops the thread's request automatically. |
| macOS | `/usr/bin/caffeinate` with `-i -m -s`, plus `-d` when the display option is on, and `-w <our pid>`. It holds assertions while Mateinate lives and exits by itself if Mateinate disappears. | The helper is sent `SIGTERM`, releasing the assertions immediately. |
| Linux | `systemd-inhibit --mode=block --what=sleep` (or `idle:sleep` when the display option is on) runs a tiny `sh` loop that watches Mateinate's PID. | The helper is sent `SIGTERM`; if Mateinate crashes, the loop notices the missing parent within two seconds and exits, releasing the inhibitor. |

On Linux the display option adds `idle` to the logind inhibitor; whether that also keeps the physical screen lit depends on the desktop environment honoring logind idle inhibitors. If a helper cannot start, the session unwinds and a warning under the timer names what failed.

### Cross-platform status before the Serra redesign

Verified in this workspace with Blood `0.0.26`:

- **Windows 11 x64** — `check`, `lint`, 35/35 tests, production build (`mateinate.exe`, 520×668 window, Windows GUI subsystem, embedded icon + version info), live window run. Scripted through Quick, custom Hours typing (including the 24-hour `24:00:00` / `23:59:57` fit check) and mouse wheel, typed 24-hour Until (`21:30`) and wheel on both time fields, display on/off, open-ended, Start/Stop, and `Esc` close (exit code 0). Captured the 2 s pour and 0.9 s drain animations frame by frame in the original design.
- **Linux x86-64 (Ubuntu 22.04 WSL, Clang 19)** — `check`, 35/35 native tests, and `blood build` succeeded. The window itself was not launched under WSL because `wgpu-native` v29 and the desktop development stack are not installed there.
- **macOS arm64** — `blood build --emit ir --target macos-arm64` compiles cleanly. Not executed on Mac hardware in this workspace.

## Notes

- Blood is pre-alpha; this project pins package versions in `package.lock`.
- Unsupported targets (for example WebAssembly) show a warning instead of claiming the machine is held awake.
- If a helper cannot start, the session unwinds, the button returns to **Start**, and a warning under the timer explains what failed.

## License

[MIT](LICENSE) © 2026 Tobias Raabe.
