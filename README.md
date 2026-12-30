<p align="center">
  <img src="assets/mateinate-512.png" width="92" alt="">
</p>

<h1 align="center">Mateinate</h1>

<p align="center"><strong>Keep your computer awake while you enjoy a mate.</strong></p>

Mateinate keeps your computer awake while a coding agent works on your project, a large file downloads or a long calculation runs. It works on Windows, macOS and Linux.

<p align="center">
  <img src="docs/animations/serra.png" width="456" alt="Mateinate starts at night. The sun rises, yerba fills the gourd and the thermos pours hot water. Stopping returns the scene to night.">
</p>

## Getting started

Check [GitHub Releases](https://github.com/tobiasraabe/mateinate/releases) for prebuilt downloads. See the [installation guide](docs/installation.md) for platform requirements, updates and uninstall instructions.

To run Mateinate from source, install [Blood](https://github.com/anomalyco/blood) and the [tools for your platform](docs/development.md#building-from-source). Then run these commands from the repository folder.

```sh
blood pkg fetch
blood run
```

On Windows, Mateinate starts in the notification area. Click its icon or launch it again to open the window.

## Using Mateinate

Choose how long to keep your computer awake, then press **Start**.

| Mode | Choose |
| --- | --- |
| **Quick** | 15 minutes, 30 minutes, 1 hour, 2 hours or ∞ for no time limit |
| **Hours** | Any whole number of hours from 1 to 24 |
| **Until** | A local time in 24-hour format, such as 21:30. If it has passed, Mateinate uses tomorrow. |

Turn off **Keep the screen on** to let the display sleep. If you change the mode or duration while Mateinate is running, the timer restarts immediately.

Your usual sleep settings resume when the timer ends or you press **Stop**.

- **Windows** — Close or press `Esc` to hide the window. Right-click the tray icon and choose **Quit Mateinate** to quit.
- **macOS** — Close or press `Esc` to hide the window. Click the Dock icon to reopen it. The menu bar gourd lets you control the session or quit.
- **Linux** — Close or press `Esc` to hide Mateinate when a system tray is available. Without one, minimize to keep the timer running. Closing the window then quits Mateinate.

Mateinate remembers your duration and screen settings. It always starts with the timer off.

## Development

See the [development guide](docs/development.md) for build instructions, tests, platform details and artwork generation. Maintainers can follow the [release checklist](docs/RELEASING.md).

## License

[MIT](LICENSE) © 2026 Tobias Raabe.
