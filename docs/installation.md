# Installing Mateinate

Check [GitHub Releases](https://github.com/tobiasraabe/mateinate/releases) for available builds. If no release is available, [build from source](development.md#building-from-source).

| Platform | Download | Requirements |
| --- | --- | --- |
| Windows | Setup EXE or portable ZIP | Windows 10/11 x64 |
| macOS | DMG or app ZIP | macOS 15+ on Apple Silicon |
| Linux | DEB, AppImage or tar.gz | x86-64, glibc 2.35+, GLib/GIO, Vulkan, Wayland or X11 and systemd-inhibit |

Windows builds are unsigned. The macOS app is ad hoc signed and not notarized. Check the file against the release's SHA256SUMS.txt before installing. The Linux packages bundle wgpu-native. On Debian or Ubuntu the DEB declares the required runtime libraries.

## Windows

Run the setup EXE to install for your account. Sign-in startup defaults to on for a new installation. Open Mateinate from the notification area and choose **Quit Mateinate** before updating. Uninstall through Windows Settings.

For a silent install, download install.ps1 from the release and run it with PowerShell. Use -NoAutostart or -Autostart to change sign-in behavior, -Version X.Y.Z to select a release and -Uninstall to remove it.

## macOS and Linux

For a per-user installation, download install.sh from the release and run `sh install.sh`. Optional flags include `--version X.Y.Z`, `--autostart` and `--no-autostart`. Sign-in startup defaults to off. Quit Mateinate before updating or running `sh install.sh --uninstall`.

On macOS the script installs into ~/Applications. On Linux it uses ~/.local/opt/mateinate and links the launcher into ~/.local/bin. Set MATEINATE_INSTALL_DIR to choose a different parent directory on macOS or a dedicated new absolute directory on Linux. Use the same settings for future updates and removal.
