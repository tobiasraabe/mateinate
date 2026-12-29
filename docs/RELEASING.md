# Releasing Mateinate

Releases are built and published by [`.github/workflows/release.yml`](../.github/workflows/release.yml) on GitHub-hosted runners. Nothing needs to be built or uploaded by hand.

## Checklist

1. Make sure everything release-blocking is merged to `main` (the tray/close-to-tray PR lands before the first tag).
2. Bump `version` in `package.blood` to `X.Y.Z` (no leading `v`). Keep `toolchain: "0.0.26"` in sync with `BLOOD_VERSION` in the workflow; only change it together with `package.lock` (`blood pkg update`).
3. Run `blood check`, `blood test`, `blood lint` locally, then open and merge a PR into `main`.
   - Pull requests and `workflow_dispatch` runs build, test and package all three OSes and upload workflow artifacts only. They never create a release.
4. Tag the merged commit on `main` and push the tag:

   ```sh
   git checkout main
   git pull --ff-only
   git tag -a vX.Y.Z -m "Mateinate X.Y.Z"
   git push origin vX.Y.Z
   ```

   The tag must be exactly `v` + the `version` in `package.blood`. Anything else makes the `meta` job fail before any build starts.
5. Watch the `release` workflow. `build-windows`, `build-macos` and `build-linux` run in parallel; then `publish` downloads their artifacts, adds `scripts/install.sh` and `scripts/install.ps1`, writes `SHA256SUMS.txt`, and runs `gh release create --verify-tag --generate-notes --title "Mateinate X.Y.Z"`.
6. Do not replace assets of a published release in place: `SHA256SUMS.txt` and the `releases/latest/download/...` one-liners depend on them. If a release is wrong, delete the release and tag and re-tag a fixed commit with the same version (or bump the patch version).

Only the `meta` job reads the version; all other jobs consume its output. The workflow's default permission is `contents: read`; only `publish` gets `contents: write`, and it runs only for `push` of a `v*` tag. No repository secrets or signing keys are used.

## Assets published for `vX.Y.Z`

| Asset | Built by | Notes |
| --- | --- | --- |
| `Mateinate-X.Y.Z-windows-x64-setup.exe` | `packaging/windows/package.ps1` + `packaging/windows/mateinate.iss` (ISCC on `windows-2025`) | Inno Setup, per-user, unsigned |
| `Mateinate-X.Y.Z-windows-x64.zip` | same | portable `mateinate.exe`, `README.md`, `LICENSE` |
| `Mateinate-X.Y.Z-macos-arm64.dmg` / `.zip` | `packaging/macos/package.sh` (`macos-15`) | `Mateinate.app`, ad-hoc signed only |
| `Mateinate-X.Y.Z-linux-x64.tar.gz` / `.AppImage` / `.deb` | `packaging/linux/ci-build-ubuntu22.sh` + `packaging/linux/package.sh` (`ubuntu:22.04` container) | glibc 2.35 baseline, bundles `libwgpu_native.so` v29 |
| `install.sh`, `install.ps1` | `scripts/` | copied into `dist/` by the publish job |
| `SHA256SUMS.txt` | publish job | covers every other asset; generated from the final files |

There is no `.rpm`: nfpm can emit one, but RPM runtime dependency names differ across distributions and were not validated. The `.deb`, AppImage and tar.gz cover Linux.

## Updating package helpers

- `packaging/windows/mateinate.iss`: keep the `AppId` GUID stable. `scripts/install.ps1` locates the uninstaller through `{AppId}_is1`. The `[Code]` section matches the exact `BloodUiWindowClass` / `Mateinate` window with Win32 `FindWindowW` (Inno's `FindWindowByWindowName` matches substrings) and posts `WM_APP + 0x52` so the tray app exits cleanly before upgrade/uninstall; keep that id in sync with `MATEINATE_MSG_QUIT_FOR_UPDATE` in `win_tray.c`.
- `packaging/linux/ci-build-ubuntu22.sh`: all downloaded tools (wgpu-native, appimagetool, nfpm) are version- and SHA-256-pinned at the top; bump them together. Blood is installed with its official installer at `BLOOD_VERSION`.
- `scripts/install.sh` and `scripts/install.ps1`: uploaded verbatim, so edits only reach users with the next release. Both resolve the latest version from `SHA256SUMS.txt` (`releases/latest/download/SHA256SUMS.txt`) to avoid GitHub API rate limits, and both support `MATEINATE_RELEASE_BASE_URL` for mirrors and local tests (checksum verification stays on).

## Local dry runs

- Windows: `pwsh -File packaging/windows/package.ps1 -Version X.Y.Z` (needs `blood` and Inno Setup 6 `ISCC.exe`).
- macOS arm64: `bash packaging/macos/package.sh X.Y.Z` (needs `blood` on macOS 15+).
- Linux x64, any host with Docker:

  ```sh
  docker run --rm -e VERSION=X.Y.Z -v "$PWD:/workspace" -w /workspace \
    ubuntu:22.04 bash packaging/linux/ci-build-ubuntu22.sh
  ```
