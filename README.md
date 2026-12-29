# Mateinate

A traditional mate / chimarrão–themed keep-awake app, built in [Blood](https://github.com/anomalyco/blood) with its native GPU `ui` package.

Repository: [github.com/tobiasraabe/mateinate](https://github.com/tobiasraabe/mateinate)

![Mateinate keeping the computer awake](docs/screenshots/steeping.png)

Mateinate is a small caffeinate-style app for Windows, macOS and Linux. Choose how long to keep the machine awake, press **Start**, and it asks the OS to hold the system awake until the timer runs out or you press **Stop**. The UI keeps the header, dial and active strip truthful, so it never pretends to keep a machine awake after a failed request. On Windows the app lives in the notification area (system tray): it starts hidden with only a tray icon, closing the window hides it back there instead of quitting, and a running countdown and power hold keep going while it is hidden.

## What it does

- **Three explicit timing tabs** — **Quick**, **Hours**, **Until**. One tab is active at a time and only that mode's input is shown; switching tabs or changing a value while active restarts the countdown from now.
  - **Quick** is the default: fixed `15m` / `30m` / `1h` / `2h` chips and `∞` (open-ended). The last Quick choice is remembered when you come back from another tab.
  - **Hours** is a real editable number field: type any whole number from **1–24**, or use the small `−` / `+` nudges. The dial previews `3:00:00`, `7:00:00`, and so on.
  - **Until** is a typed **24-hour clock field**: `until [21] : [30]`. Hours accept `00–23` and minutes `00–59`; there is no AM/PM switch. Invalid drafts never change the stored target and normalize back when you switch tabs or press Start.
- **Mouse-wheel number editing** — while in **Hours**, scroll anywhere over the tile to step the value; in **Until**, scroll over the hour or minute field to change that part. Wheel up increases, wheel down decreases. Custom hours clamp at `1` and `24`; clock fields wrap (`23 → 00`, `00 → 23`; `59 → 00`, `00 → 59`). Small trackpad deltas accumulate so one gentle swipe is one step, not a burst.
- **Real OS holds** — Windows uses `SetThreadExecutionState`; macOS uses `caffeinate -dims -w <pid>`; Linux uses `systemd-inhibit --mode=block` with a watchdog helper.
- **System + Wi-Fi first, display optional** — a session always holds the system awake, which keeps the network stack and Wi-Fi alive. **Keep the screen on** is a separate, description-free toggle: turn it off and the display may dim or sleep while the machine and its network stay up.
- **Chimarrao water animation** — at rest the gourd is dry and centered. On activation a Brazilian hot-water thermos slides in from the right, tilts, pours a golden stream into the gourd, fills it, then settles upright beside it with steam and rising bubbles. On deactivation the thermos withdraws, the water drains out, and the gourd glides back to its dry resting pose.
- **Countdown dial** — an amber bottle-cap gauge drains toward the deadline, with a cream bead at the leading edge. The numerals auto-fit inside the round disc: short values use 40 pt, while long 24-hour countdowns such as `24:00:00` or `23:59:57` step down to 29 pt so they stay clear of the ring. Open-ended sessions get a slowly orbiting terracotta sweep; Until previews the target clock time, and active Until sessions count down with `AWAKE UNTIL 21:30` under the numerals.
- **Compact active strip** — only while running, two small pills appear under the dial: `System + Wi-Fi awake` and either `Screen stays on` or `Screen may sleep`.
- **Traditional mate art & app icon** — the gourd, bombilla and Brazilian hot-water thermos, with warm label yellow, bottle-glass greens, cream paper and a terracotta accent. No third-party branding. The matching app icon is embedded in the Windows executable and used for Explorer, taskbar, title bar, Alt-Tab and the notification-area (tray) icon.
- **Windows tray icon & close-to-tray** — on Windows the app starts in the notification area with no visible window and no taskbar button. Left-click the tray icon to open Mateinate, or right-click it for **Open Mateinate** / **Exit** (**Open Mateinate** is the default item). The title-bar **X**, `Alt+F4`, and `Esc` hide the window back to the tray instead of quitting; the window draws nothing while hidden, but timers keep running so the countdown, keep-awake hold, and expiry all stay on time. **Exit** terminates cleanly and removes the icon. Launching Mateinate again (Start Menu, shortcut, or `mateinate.exe`) brings the already-running window to the foreground and exits the new process immediately, so there is never a second tray icon. macOS and Linux have no tray icon: the window opens normally, and closing it (or `Esc`) quits as before.
- **Safe cleanup** — stopping, timer expiry, closing the window, or pressing `Esc` releases the hold. On Windows, closing the window or pressing `Esc` only hides it to the tray and keeps an active session running; tray **Exit** (or an OS shutdown/sign-out) ends the process, and Windows drops its power request automatically on exit. If the app crashes, the macOS and Linux helpers also exit on their own.
- **Cross-platform UI** — one Blood `ui` layout for all three desktops; no network access and no background service or helper daemon (on Windows the app itself hosts the notification-area icon).

### Chimarrao pour & drain animation

![Chimarrao pour and drain animation](docs/animations/chimarrao.gif)

No Bloodshot required: this is native runtime UI, not a pre-rendered film. The animation is a pure pose function over time (`scene_pose` in `screen.blood`) painted by one `ui.canvas` inside the dial.

- **Activation (2.0 s):** thermos slides in (`0–420 ms`) → tilts toward the gourd (`380–660 ms`) → stream appears and water rises (`560–1,500 ms`) → thermos tilts back (`1,500–1,760 ms`) → settles upright beside the gourd. Water moves from whichever level was on screen (usually dry) to full; the mate heap darkens and shrinks into the water, a ripple arc appears, and steam begins.
- **Deactivation (0.9 s):** the thermos withdraws (`0–380 ms`), the gourd glides back to center, and the water smoothly drains to dry. If activation is stopped mid-pour, the drain starts from the currently visible water level; restarting mid-drain fills from that level.
- **Frame driving:** while a transition is running, `AnimTick` messages request redraws every `16 ms` (`~60 fps`). Every callback is epoch-tagged, so stale chains are ignored when the user toggles again. Steady-state bubbles and steam use GPU `Drift` strokes, so they keep moving without rebuilding the window.
- **Budget:** the scene uses one canvas with about 24 strokes and fewer than 80 triangles, comfortably below Blood's `256`-stroke / `128`-triangle per-canvas limits. Tests assert zero dropped strokes/triangles even at mid-pour.

**Why not Bloodshot?** [Bloodshot](https://github.com/anomalyco/bloodshot) is a code-first offline film studio (3D, path tracing, simulation, NLE, audio) that targets Blood `0.0.23`, not an interactive UI animation library. It could pre-render a cinematic clip or GIF for a README, but it cannot drive a live app window and would add a separate toolchain/runtime dependency. Blood's own `ui.canvas` with a small time-based pose state machine gives a crisp vector animation directly at runtime, works on every target the app already supports, and reacts correctly to mid-animation user input.

### What was removed to keep it calm

- No decorative `TONIGHT'S INFUSION`, `CUP NO. 01 · WINDOWS`, or `CHIMARRÃO · STAY AWAKE` subtitle lines.
- No permanent side-by-side custom stepper tiles; the mode tabs own exactly one input.
- No duplicate caption under the dial for presets/hours.
- No two large always-visible `SYSTEM` / `DISPLAY` tiles; the compact active strip appears only while running.
- **No text below the button and no footer at all.** The window is a compact 520×668. Stop/completion copy is gone; only a real acquisition failure surfaces, as a red warning pill inside the dial card.
- No `ESC` keycap and no hint sentence explaining the modes; the tabs speak for themselves.

| Quick (resting, dry gourd) | Quick (active, display may sleep) |
| --- | --- |
| ![Quick mode](docs/screenshots/resting.png) | ![Quick active with display auto](docs/screenshots/steeping-display-auto.png) |

| Hours: typed value preview | Until: typed 24-hour clock field |
| --- | --- |
| ![Seven custom hours](docs/screenshots/hours.png) | ![Until 21:30](docs/screenshots/until.png) |

| Until: active | Open-ended |
| --- | --- |
| ![Awake until 21:30](docs/screenshots/until-active.png) | ![Open-ended active](docs/screenshots/open-ended.png) |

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

The checked-in `package.lock` pins the `ui`, `ui.tokens` and `motion` dependencies; `blood pkg fetch` (or `blood test`) fetches them on a new machine.

On Windows the manifest links the executable with `/SUBSYSTEM:WINDOWS`, so double-clicking `mateinate.exe` starts only the tray icon, with no console window and no visible app window behind it. Windows 11 usually places new tray icons in the hidden-icons flyout: click the taskbar's `^` chevron to reveal the Mateinate icon, then left-click it to open the window (Windows remembers the choice if you drag it onto the taskbar). Right-click the icon for **Open Mateinate** / **Exit**. The same tray behavior applies when starting with `blood run`, which is a terminal command and naturally uses the terminal it was started from.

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

- Typing a valid value updates the dial immediately; an empty or out-of-range draft never changes the stored target and is normalized on tab switch or Start.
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

The active strip spells this out live: with the screen option off and a session running it reads `System + Wi-Fi awake` beside `Screen may sleep`.

A practical caveat: this prevents the operating system from sleeping the machine and suspending the network stack. A Wi-Fi adapter driver configured to aggressively power-save, a VPN reconnecting, or a router/ISP drop can still interrupt connectivity; those are outside what a keep-awake app controls.

### Controls

- Pick a mode tab, fill in its input (type, nudge, or mouse wheel), toggle **Keep the screen on**, then press **Start** / **Stop**.
- `Tab` / `Shift+Tab` moves focus, including into the editable fields; `Enter` or `Space` activates focused tabs, chips, nudges and the main button; fields accept typing, selection, copy/paste and normal caret keys.
- `Ctrl+A` selects a field's current value, so typing a new number replaces it.
- `Esc` closes the window and releases the hold. On Windows, when the tray icon is active, `Esc`, the title-bar **X**, and `Alt+F4` hide the window back to the tray instead and keep an active session running; use the tray menu's **Exit** to quit. On macOS and Linux (and on Windows if the tray icon could not be installed) `Esc` and closing the window quit as before.
- The timer ticks five times per second, but countdown labels only change once per second; the ring is animated by a UI spring, bubbles/steam by GPU drift, and the pour/drain transition at roughly 60 fps while it runs. While the window is hidden in the Windows tray, no frames are drawn; the timer tick and countdown continue in the background and the window repaints from the current state when reopened.

## App icon

| Asset | Purpose |
| --- | --- |
| `assets/mateinate.svg` | Editable vector source: label-yellow rounded tile, dark gourd and bombilla, green mate heap, terracotta dots. |
| `assets/mateinate-512.png` | Transparent 512 px raster for documentation, Linux `.desktop` / icon themes and further platform packaging. |
| `assets/mateinate.ico` | Multi-resolution Windows icon (16, 24, 32, 48, 64, 128, 256 px). |
| `docs/animations/chimarrao.gif` | Captured live pour → active → drain sequence. |

`package.blood` embeds `assets/mateinate.ico` plus `VERSIONINFO` strings (`ProductName`, `FileDescription`, `CompanyName`, `LegalCopyright`) directly into the PE through Blood's `windows: Windows { .. }` manifest section. Explorer and the taskbar read that embedded group; Blood's `ui` package loads group 1 from the same executable for the window title bar and Alt-Tab, and `win_tray.c` loads the same group 1 at the notification-area icon size for the tray icon, so no separate icon file is needed at runtime.

## How it is put together

| File | Role |
| --- | --- |
| `core.blood` | Pure session model: Quick presets, `quick_open` memory, custom hours clamping, 24-hour clock part helpers, "until" delay math, countdown formatting, progress, notice clearing, hold/release/acquire command vocabulary. No clock reads or OS calls. 22 unit tests. |
| `platform.blood` | Platform layer: Windows direct FFI to `kernel32!SetThreadExecutionState`; Windows tray wrappers around `win_tray.c` (single-instance claim, attach, hide, hidden-state query, destroy); macOS/Linux detached helper processes via `std.sys.spawn_io`; `now_moment` reads monotonic + local wall clocks. 4 tests. |
| `win_tray.c` | Windows-only C helper linked into the executable: named-mutex single-instance lock that surfaces the existing window (private show message) instead of opening a second copy; notification-area icon from embedded icon group 1 via `Shell_NotifyIconW` (version-4 callbacks, `TaskbarCreated` re-add); popup menu with **Open Mateinate** (default) / **Exit**; window subclass that hides on `WM_CLOSE`, lets the menu's **Exit** or the installer's private quit message through to the normal UI quit path, and brings the window to the foreground. Releases the icon, mutex, original window procedure, and loaded icon on detach/destroy. |
| `screen.blood` | Entire visual design, adaptive countdown font, editable-field and wheel draft logic, mode tabs, chimarrao pose math + canvas art, accessible labels and eleven headless layout/edit/routing/animation tests. |
| `main.blood` | Tray-aware event loop: claims the single-instance lock before opening the window on Windows; polls, routes, steps, and presents like `Window.run_with`, but skips drawing/presenting while the window is hidden and feeds clock ticks so `Cmds.after` timers still fire; epoch-based timer and animation scheduling; Esc-hides-to-tray handling; ambient service providers. |
| `package.blood` | Dependencies (`ui`, `ui.tokens`, `motion`), Windows icon/version metadata, GUI subsystem, the `win_tray.c` C source link (`shell32`, `user32`), and the FFI symbol allowlist (`SetThreadExecutionState` plus the tray exports). |

### Platform mechanisms

| Platform | While active | On stop / expiry / exit |
| --- | --- | --- |
| Windows | `SetThreadExecutionState(ES_CONTINUOUS \| ES_SYSTEM_REQUIRED \| ES_DISPLAY_REQUIRED)` — the display bit is included only while the display option is on. | `SetThreadExecutionState(ES_CONTINUOUS)`; if the process exits first, Windows drops the thread's request automatically. |
| macOS | `/usr/bin/caffeinate` with `-i -m -s`, plus `-d` when the display option is on, and `-w <our pid>`. It holds assertions while Mateinate lives and exits by itself if Mateinate disappears. | The helper is sent `SIGTERM`, releasing the assertions immediately. |
| Linux | `systemd-inhibit --mode=block --what=sleep` (or `idle:sleep` when the display option is on) runs a tiny `sh` loop that watches Mateinate's PID. | The helper is sent `SIGTERM`; if Mateinate crashes, the loop notices the missing parent within two seconds and exits, releasing the inhibitor. |

On Linux the display option adds `idle` to the logind inhibitor; whether that also keeps the physical screen lit depends on the desktop environment honoring logind idle inhibitors. The active strip shows what is held; if a helper cannot start, the session unwinds and a warning pill names what failed.

### Windows tray behavior

- **Starting:** on Windows the UI window is created hidden and the tray icon is installed before the first frame, so no window or taskbar button flashes at launch. If the icon cannot be installed, the app fails open: the ordinary window is shown and closing it quits.
- **Single instance:** the helper creates a per-session named mutex (`Local\Mateinate.SingleInstance.v1`) before any window exists. A second launch sees the mutex, posts the private show message to the existing `BloodUiWindowClass` / `Mateinate` window, and exits with code 0; the existing instance shows and foregrounds its window (or just brings an already-visible window forward). If the mutex cannot be created at all, the app fails open and runs normally.
- **Hiding:** the title-bar **X**, `Alt+F4`, and `Esc` hide the window to the tray (`ShowWindow(SW_HIDE)` through the UI shell); `Esc` no longer quits while the tray icon is active. Minimizing still minimizes to the taskbar.
- **Timers while hidden:** hiding does not stop the event loop or release the power request. The loop stops drawing frames while hidden, but feeds `EV_TICK` clock events to the scene so `Cmds.after` timers (the 200 ms countdown tick, expiry release, drain animation completions) keep firing; on reopen it invalidates and redraws from the current model state.
- **Opening:** left-clicking the tray icon, pressing Enter/Space on it, or choosing **Open Mateinate** from its context menu shows the window (restoring it if minimized) and brings it to the foreground. The menu is a normal popup with **Open Mateinate** as the bold default item, a separator, and **Exit**.
- **Exiting:** **Exit** asks the UI window procedure to close for real (`g_quitting` lets `WM_CLOSE` through); the loop ends, `tray_destroy()` removes the icon and releases the single-instance mutex, and the process exits with code 0. The icon is also removed if the window is destroyed directly.
- **Installer upgrades and uninstalls:** the Windows installer first posts a private `WM_APP + 0x52` quit message to the hidden `BloodUiWindowClass` / `Mateinate` window (with a taskkill fallback for hung or older builds). The tray helper treats that message like **Exit**, so the app removes its icon, releases the single-instance mutex, and lets setup replace or uninstall `mateinate.exe` without a "file in use" prompt. Upgrading or uninstalling while Mateinate is running in the tray needs no manual **Exit**.
- **Explorer restarts:** the helper listens for the `TaskbarCreated` message and re-adds the icon.
- **Other targets:** the tray helper and `WinTray` service are Windows-only (`@target(os = "windows")`); macOS and Linux keep the ordinary visible window, `Esc`/close quit and release the hold.

### Cross-platform status

Verified in this workspace with Blood `0.0.26`:

- **Windows 11 x64** — `check`, `lint`, 37/37 tests, production build (`mateinate.exe`, 520×668 logical window, Windows GUI subsystem, embedded icon + version info), live window and tray run. The tray build was exercised on a 200% DPI desktop: launch showed the hidden `BloodUiWindowClass` window with no visible window/taskbar button and only the embedded app icon in the tray overflow flyout; left-clicking the icon and choosing tray **Open Mateinate** both showed and foregrounded the window with a correctly painted frame; **X**, `Alt+F4`, and `Esc` (twice) all hid the window while the process stayed alive; a 30 m session started before hiding kept counting down (read 29:47 after 14 s, 12 s of it hidden) and the ACTIVE pill, `System + Wi-Fi awake` / `Screen stays on` strip, and **Stop** button were intact on reopen; the tray context menu showed **Open Mateinate** (bold) and **Exit**; **Exit** exited with code 0 and the icon was gone from the flyout; a simulated `TaskbarCreated` re-add kept the icon working. A second launch while hidden or visible foregrounded the existing window, exited with code 0, and left exactly one process; a posted installer quit message exited cleanly with code 0 and removed the window. Hidden with an active session, CPU use fell from ~14% of a core (rendering drift frames while hidden) to ~0.3% after the hidden-aware loop. An Until `13:30` session started at 13:28:01 and hidden at 13:28:20 expired on time while hidden: reopening at 13:30:12 showed the `DONE` badge, a drained dry gourd (the 0.9 s drain animation had finished while hidden), no active strip, and the yellow **Start** button, with hidden CPU still ~0.1–0.3% across the expiry. Earlier window-run checks still apply: Quick, custom Hours typing (including the 24-hour `24:00:00` / `23:59:57` fit check) and mouse wheel, typed 24-hour Until (`21:30`) and wheel on both time fields, display on/off, open-ended, Start/Stop; the 2 s pour and 0.9 s drain animations were captured frame by frame into the GIF above. `powercfg /requests` could not be run in this workspace because it requires elevation; the Windows hold was verified by API tests and stays in force because hiding never calls `SetThreadExecutionState(ES_CONTINUOUS)` while the process and active session continue.
- **Linux x86-64 (Ubuntu 22.04 WSL, Clang 19)** — `check`, 37/37 native tests, and `blood build` succeeded. The window itself was not launched under WSL because `wgpu-native` v29 and the desktop development stack are not installed there.
- **macOS arm64** — `blood build --emit ir --target macos-arm64` compiles cleanly. Not executed on Mac hardware in this workspace.

## Notes

- Blood is pre-alpha; this project pins package versions in `package.lock`.
- Unsupported targets (for example WebAssembly) show a warning instead of claiming the machine is held awake.
- If a helper cannot start, the session unwinds, the button returns to **Start**, and a red warning pill under the dial explains what failed.
- The single-instance lock is Windows-only, matching the tray behavior; on macOS and Linux each launch still opens its own window.

## License

[MIT](LICENSE) © 2026 Tobias Raabe.
