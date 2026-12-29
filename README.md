# Mateinate

A traditional mate / chimarrão–themed keep-awake app, built in [Blood](https://github.com/anomalyco/blood) with its native GPU `ui` package.

Repository: [github.com/tobiasraabe/mateinate](https://github.com/tobiasraabe/mateinate)

![Mateinate keeping the computer awake](docs/screenshots/steeping.png)

Mateinate is a small caffeinate-style app for Windows, macOS and Linux. Choose how long to keep the machine awake, press **Start**, and it asks the OS to hold the system awake until the timer runs out or you press **Stop**. The UI keeps the header, dial and active strip truthful, so it never pretends to keep a machine awake after a failed request.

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
- **Traditional mate art & app icon** — the gourd, bombilla and Brazilian hot-water thermos, with warm label yellow, bottle-glass greens, cream paper and a terracotta accent. No third-party branding. The matching app icon is embedded in the Windows executable and used for Explorer, taskbar, title bar and Alt-Tab.
- **Safe cleanup** — stopping, timer expiry, closing the window, or pressing `Esc` releases the hold. If the app crashes, the macOS and Linux helpers also exit on their own.
- **Cross-platform UI** — one Blood `ui` layout for all three desktops; no network access, no background service or tray process.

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

## Install

Prebuilt builds are attached to [GitHub Releases](https://github.com/tobiasraabe/mateinate/releases). Every asset is listed in the release's `SHA256SUMS.txt`.

| Platform | Architecture | Release assets |
| --- | --- | --- |
| Windows 10/11 | x64 | `Mateinate-<version>-windows-x64-setup.exe` (per-user installer), `Mateinate-<version>-windows-x64.zip` (portable) |
| macOS 15+ | Apple Silicon (arm64) | `Mateinate-<version>-macos-arm64.dmg`, `Mateinate-<version>-macos-arm64.zip` |
| Linux (glibc 2.35+) | x86-64 | `Mateinate-<version>-linux-x64.tar.gz`, `Mateinate-<version>-linux-x64.AppImage`, `Mateinate-<version>-linux-x64.deb` |

Those are the only combinations built: no Intel Macs, no Linux arm64, no 32-bit, no Windows on ARM.

### One-line installers

**Windows (Windows PowerShell 5.1 or PowerShell 7), per-user, no admin:**

```powershell
irm https://github.com/tobiasraabe/mateinate/releases/latest/download/install.ps1 | iex
```

The script downloads `Mateinate-<version>-windows-x64-setup.exe`, verifies its SHA-256 against `SHA256SUMS.txt`, and runs the installer silently for the current user. `irm | iex` cannot take arguments, so use environment variables (or save the script and pass `-Version`, `-InstallDir`, `-Autostart`, `-NoAutostart`, `-Uninstall`):

| Setting | Env var | Default |
| --- | --- | --- |
| Version | `MATEINATE_VERSION` | latest release |
| Install directory | `MATEINATE_INSTALL_DIR` | `%LOCALAPPDATA%\Programs\Mateinate` |
| Autostart | `MATEINATE_NO_AUTOSTART=1` (or `MATEINATE_AUTOSTART=1`) | on for a fresh install; existing choice kept on upgrades |
| Uninstall | `MATEINATE_UNINSTALL=1` | |

You can also run the `-setup.exe` directly. It is an Inno Setup installer that installs **per-user** to `%LOCALAPPDATA%\Programs\Mateinate` with no admin rights and no UAC prompt, creates a Start Menu shortcut and an **Apps & Features** uninstall entry, offers a **desktop shortcut** (unchecked by default) and **Start Mateinate when I sign in** (checked by default, stored as an `HKCU\...\Run` value). It launches Mateinate once at the end unless run silently. The app then starts at sign-in like any windowed app — this build has no background or tray mode.

**macOS arm64 and Linux x86-64 (POSIX shell), per-user, no sudo:**

```sh
curl -fsSL https://github.com/tobiasraabe/mateinate/releases/latest/download/install.sh | sh
```

Add options after `sh -s --`:

```sh
curl -fsSL https://github.com/tobiasraabe/mateinate/releases/latest/download/install.sh | sh -s -- --version 0.1.0
curl -fsSL https://github.com/tobiasraabe/mateinate/releases/latest/download/install.sh | sh -s -- --autostart
curl -fsSL https://github.com/tobiasraabe/mateinate/releases/latest/download/install.sh | sh -s -- --uninstall
```

| Option / env var | Effect |
| --- | --- |
| `--version X.Y.Z` / `MATEINATE_VERSION` | install a specific release instead of the latest |
| `--autostart` / `MATEINATE_AUTOSTART=1` | start Mateinate at sign-in (opt-in) |
| `--no-autostart` / `MATEINATE_AUTOSTART=0` | do not start at sign-in; removes an existing autostart entry |
| `--uninstall` | remove the app and the files this installer owns |
| `MATEINATE_INSTALL_DIR` | macOS: directory that receives `Mateinate.app` (default `~/Applications`); Linux: the app tree (default `~/.local/opt/mateinate`) |

- **macOS:** installs `~/Applications/Mateinate.app`, replaces an older copy, and clears the `com.apple.quarantine` attribute for that app (the build is ad-hoc signed, not notarized). `--autostart` writes `~/Library/LaunchAgents/io.github.tobiasraabe.mateinate.plist`; `--uninstall` removes the app and the LaunchAgent.
- **Linux:** installs to `~/.local/opt/mateinate` with a `~/.local/bin/mateinate` launcher symlink, `~/.local/share/applications/mateinate.desktop` and the 512 px icon in the hicolor theme. `--autostart` writes `~/.config/autostart/mateinate.desktop`; `--uninstall` removes everything it installed (the tree, launcher, desktop entry, icon, autostart entry).
- Both scripts resolve the latest version from `SHA256SUMS.txt` (no GitHub API calls), verify the downloaded asset's SHA-256 fail-closed before installing, and leave an existing autostart choice alone on upgrades unless told otherwise. On macOS and Linux autostart is opt-in: at login Mateinate simply opens its visible window, since there is no tray/background mode yet.

### Unsigned builds

These builds are **unsigned**: no Windows code-signing certificate, no Apple Developer ID, no notarization. The macOS app is only ad-hoc signed (`codesign --sign -`), which is required to run at all on Apple Silicon. `SHA256SUMS.txt` lets you verify that a download matches what CI built; it says nothing about who built it, and there is no reputation or trust signal attached.

- **Windows:** SmartScreen may show *"Windows protected your PC"* with an unknown publisher. Choose **More info → Run anyway**.
- **macOS:** Gatekeeper will block a downloaded app on first launch. Right-click (Control-click) `Mateinate.app` → **Open** → **Open**, or allow it in **System Settings → Privacy & Security → Open Anyway**. If you unzipped the app by hand, you can also run `xattr -dr com.apple.quarantine /Applications/Mateinate.app`. `install.sh` already does this for the copy it installs.
- **Linux:** no OS-level publisher prompt; verify with `sha256sum -c SHA256SUMS.txt` or let your package manager handle the `.deb`.

### Linux runtime requirements

The Linux builds are compiled on Ubuntu 22.04 x86-64 with Clang 19 and wgpu-native v29, giving a **glibc 2.35** baseline (Ubuntu 22.04+, Debian 12+, Fedora 36+ or equivalent), an x86-64 CPU and a working Vulkan driver (Mesa's lavapipe software driver also works in VMs). They are real GPU UI builds, not headless ones: `pkg/ui` is linked against Wayland/XCB, wgpu-native, HarfBuzz, FreeType and Fontconfig (confirmed with `readelf -d`: `libwgpu_native.so`, `libwayland-client.so.0`, `libxkbcommon.so.0`, `libxcb.so.1`, `libxcb-randr.so.0`, `libharfbuzz.so.0`, `libfontconfig.so.1`, `libfreetype.so.6` are `NEEDED`), and `libwgpu_native.so` ships inside the tar.gz, AppImage and `.deb`.

- The binary's `RUNPATH` is `$ORIGIN/../lib:/usr/local/lib` and the launchers also prepend the bundled `lib/` to `LD_LIBRARY_PATH`, so the bundled `libwgpu_native.so` is used and no `/usr/local/lib/libwgpu_native.so` needs to exist on the machine.
- Runtime shared libraries: glibc (`libc.so.6`, `libm.so.6`), `libwayland-client.so.0`, `libxcb.so.1`, `libxcb-randr.so.0`, `libxkbcommon.so.0`, `libfreetype.so.6`, `libharfbuzz.so.0`, `libfontconfig.so.1` (plus their transitive dependencies such as `libglib-2.0`, `libffi`, `libgraphite2`, `libexpat`, `libpng16`, `libz`, `libXau`, `libXdmcp`, `libgcc_s`), and the Vulkan loader `libvulkan.so.1`, which wgpu-native loads at runtime. A Wayland compositor or X11 display is required, and `systemd-inhibit` (systemd) is used to hold the keep-awake lock.
- The `.deb` declares these dependencies for Debian/Ubuntu; on other distributions install the equivalents. No `.rpm` is published yet.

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
- `Esc` closes the window and releases the hold.
- The timer ticks five times per second, but countdown labels only change once per second; the ring is animated by a UI spring, bubbles/steam by GPU drift, and the pour/drain transition at roughly 60 fps while it runs.

## App icon

| Asset | Purpose |
| --- | --- |
| `assets/mateinate.svg` | Editable vector source: label-yellow rounded tile, dark gourd and bombilla, green mate heap, terracotta dots. |
| `assets/mateinate-512.png` | Transparent 512 px raster for documentation, Linux `.desktop` / icon themes and further platform packaging. |
| `assets/mateinate.ico` | Multi-resolution Windows icon (16, 24, 32, 48, 64, 128, 256 px). |
| `docs/animations/chimarrao.gif` | Captured live pour → active → drain sequence. |

`package.blood` embeds `assets/mateinate.ico` plus `VERSIONINFO` strings (`ProductName`, `FileDescription`, `CompanyName`, `LegalCopyright`) directly into the PE through Blood's `windows: Windows { .. }` manifest section. Explorer and the taskbar read that embedded group; Blood's `ui` package loads group 1 from the same executable for the window title bar and Alt-Tab, so no separate icon file is needed at runtime.

## How it is put together

| File | Role |
| --- | --- |
| `core.blood` | Pure session model: Quick presets, `quick_open` memory, custom hours clamping, 24-hour clock part helpers, "until" delay math, countdown formatting, progress, notice clearing, hold/release/acquire command vocabulary. No clock reads or OS calls. 22 unit tests. |
| `platform.blood` | Platform layer: Windows direct FFI to `kernel32!SetThreadExecutionState`; macOS/Linux detached helper processes via `std.sys.spawn_io`; `now_moment` reads monotonic + local wall clocks. 2 tests. |
| `screen.blood` | Entire visual design, adaptive countdown font, editable-field and wheel draft logic, mode tabs, chimarrao pose math + canvas art, accessible labels and eleven headless layout/edit/routing/animation tests. |
| `main.blood` | `ui.run` wiring, epoch-based timer and animation scheduling, ambient service providers. |
| `package.blood` | Dependencies (`ui`, `motion`), Windows icon/version metadata, GUI subsystem, and the `SetThreadExecutionState` FFI symbol allowlist. |

### Platform mechanisms

| Platform | While active | On stop / expiry / exit |
| --- | --- | --- |
| Windows | `SetThreadExecutionState(ES_CONTINUOUS \| ES_SYSTEM_REQUIRED \| ES_DISPLAY_REQUIRED)` — the display bit is included only while the display option is on. | `SetThreadExecutionState(ES_CONTINUOUS)`; if the process exits first, Windows drops the thread's request automatically. |
| macOS | `/usr/bin/caffeinate` with `-i -m -s`, plus `-d` when the display option is on, and `-w <our pid>`. It holds assertions while Mateinate lives and exits by itself if Mateinate disappears. | The helper is sent `SIGTERM`, releasing the assertions immediately. |
| Linux | `systemd-inhibit --mode=block --what=sleep` (or `idle:sleep` when the display option is on) runs a tiny `sh` loop that watches Mateinate's PID. | The helper is sent `SIGTERM`; if Mateinate crashes, the loop notices the missing parent within two seconds and exits, releasing the inhibitor. |

On Linux the display option adds `idle` to the logind inhibitor; whether that also keeps the physical screen lit depends on the desktop environment honoring logind idle inhibitors. The active strip shows what is held; if a helper cannot start, the session unwinds and a warning pill names what failed.

### Cross-platform status

Verified in this workspace with Blood `0.0.26`:

- **Windows 11 x64** — `check`, `lint`, 35/35 tests, production build (`mateinate.exe`, 520×668 window, Windows GUI subsystem, embedded icon + version info), live window run. Scripted through Quick, custom Hours typing (including the 24-hour `24:00:00` / `23:59:57` fit check) and mouse wheel, typed 24-hour Until (`21:30`) and wheel on both time fields, display on/off, open-ended, Start/Stop, and `Esc` close (exit code 0). Captured the 2 s pour and 0.9 s drain animations frame by frame into the GIF above.
- **Linux x86-64 (Ubuntu 22.04 WSL, Clang 19)** — `check`, 35/35 native tests, and `blood build` succeeded. The window itself was not launched under WSL because `wgpu-native` v29 and the desktop development stack are not installed there.
- **macOS arm64** — `blood build --emit ir --target macos-arm64` compiles cleanly. Not executed on Mac hardware in this workspace.

## Notes

- Blood is pre-alpha; this project pins package versions in `package.lock`.
- Unsupported targets (for example WebAssembly) show a warning instead of claiming the machine is held awake.
- If a helper cannot start, the session unwinds, the button returns to **Start**, and a red warning pill under the dial explains what failed.
- Maintainers: see [`docs/RELEASING.md`](docs/RELEASING.md) for how a release is cut.

## License

[MIT](LICENSE) © 2026 Tobias Raabe.
