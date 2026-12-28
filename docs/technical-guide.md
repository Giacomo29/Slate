# Slate technical guide

This guide applies to firmware v0.6.3 beta, Slate Studio v0.6.2 and protocol 6. The original implementation notes remain available in [Italian](legacy-v0.5-it.md).

## Installation and migration

Follow the [README](../README.md) for toolchain setup. LVGL is not currently used. The application uses the existing bundle identifier `local.deskpad.studio` and profile directory `~/Library/Application Support/DeskPad Studio/`. Back up this directory before upgrading. The default application is ad-hoc signed; macOS may request Accessibility, Automation, Login Items or Keychain permissions again. Close the old application and Python bridge; never run both companions at once. Remove the old app manually after checking the new one. To roll back, reinstall matching firmware and app versions via USB.

The build script uses the ESP32-S3 with 16 MB flash, OPI PSRAM, hardware USB CDC and 115200 baud. If flashing fails, disconnect any serial clients, use a known-good data cable directly to the Mac, enter download mode (hold BOOT, press and release RESET, then release BOOT) and check the new port using `arduino-cli board list`.

## Layouts and actions

Nine tiles per page, six pages per layout. Swipe horizontally or use the on-device arrows. Select a tile in Slate Studio, choose an action and customize the icon, name and color. The editor converts icons to 32 × 32 RGB565. Drag within the same grid to swap tiles, then save and synchronize. Available actions include applications, URLs, files, multimedia, shortcuts, system widgets, open folder and back.

In Slate Studio 0.5.3, select a button, choose New folder here (Nuova cartella qui), enter its name and create the link without leaving the editor. Existing folders are listed in the action library: click or drag one onto a button. Links receive a default folder icon and label. Save the parent layout, then use Open contents (Apri contenuto) to configure the new folder; its initial Back tile returns to the previous layout. The Folders section lists the layout, page and slot of each link, or indicates an unlinked folder. Existing folder creation from the Folders section also remains available. In 0.5.4, Delete folder (Elimina cartella) removes the selected folder and clears its links across layouts after confirmation; other folders remain available. Unlink from this button (Scollega da questo pulsante) clears only the selected button and is saved with the layout. The Mac manages the navigation stack (maximum 12 successive folder openings); the ESP32 does not have a local folder filesystem.

For automatic profiles, create a layout and use Aggiungi applicazioni… to associate multiple apps. Remove individual associations with the minus button. Legacy single-app profiles are loaded automatically. An app can belong to only one new profile association; switching between apps sharing a profile keeps the current page/folder. Enable automatic profiles. When the frontmost app changes, the first matching profile is selected, or the main layout if no match exists. The editor stays on the layout being edited. Save before switching layouts. Disable automatic profiles for manual navigation.

System widgets update approximately every two seconds. CPU is measured using Mach tick deltas; RAM estimates active + wired + compressed memory (not necessarily Activity Monitor's value). Thermal state is nominal, fair, serious or critical, not a temperature in degrees. Offline metrics show dashes.

## Apple Shortcuts

Slate Studio 0.5.6 supports a separate Comando rapido (macOS) action. Select it in the button editor, choose an installed shortcut (refresh the local list if necessary), test it on the Mac and save. It invokes Apple’s local /usr/bin/shortcuts CLI with explicit arguments, without a shell or additional credentials. Shortcut names stay on the Mac; the ESP32 receives only the button label/icon. Interactive shortcuts may ask for input or permissions. Renamed shortcuts need to be selected again.

## Display, standby and audio

Firmware 0.6.3 requires multiple contact samples and 36 ms of continuous release before dispatching a gesture. A dedicated TX-only I2S channel uses small auto-clearing DMA buffers; each click is padded with silence to complete whole DMA blocks. Each confirmed button tap wakes a dedicated playback task. It finishes the current click and keeps at most one pending click during a burst, so the touch loop can continue sampling while I2S writes are in progress. The three click styles and volume are retained. The firmware remains compatible with Slate Studio 0.6.2. Verify sound and touch behaviour on the physical device.

Firmware 0.6.1 reduces the USB/Wi-Fi/offline status glyph to a 15 × 15 pixel area, keeps the green connected accent, and reduces its clock-standby backing. Slate Studio 0.6.0 remains compatible.

Firmware 0.6.0 draws media-action-specific glyphs and an always-visible connection indicator (USB, Wi-Fi or offline) in the header and clock standby. Protocol 6 is retained so the 0.5.8 USB/Wi-Fi updater remains compatible; update both app and firmware to see the new device appearance. Custom tile images take precedence over the built-in icons.

Firmware 0.5.7 fixes the byte order of RGB565 wallpaper rendering. Full-screen home/lock photos, empty tiles and widget sprites now use the explicit LovyanGFX rgb565_t source type. The wire format and saved PNG files are unchanged; existing Studio 0.5.6 is compatible. Physical colour validation remains necessary.

Firmware 0.5.5 filters intermittent touch release readings using a continuous 24 ms release interval, without delaying initial contact. Click feedback uses a single smooth, short tone and an explicit silent tail. This targets accidental double clicks and double-sounding audio; physical speaker and touch validation is still required. The existing Studio 0.5.4 is compatible.

Version 0.5.2 redraws the header and widget tiles only when their visible content changes, and uses RGB565 sprite buffers where memory is available. Automatic profiles no longer resend an unchanged layout; ordinary actions are routed against the last acknowledged on-device revision. Icon conversion and USB writes have also been optimized. These changes target flickering and response latency and require physical testing.

The adaptive window has a minimum size of 460 × 380 points, with sidebar or compact navigation. Global device settings are shared between layouts. Use Display to set clock, dim, off or always-on mode, timeout, brightness, colors, labels and page indicators. Audio offers click feedback and volume; physical audio still needs testing. Battery presence is selected manually; percentage is a voltage-based estimate.

The firmware drives the backlight using PWM on GPIO 45, independent of the graphics driver. Synchronization does not reset the idle timer. Standby brightness does not exceed normal brightness. Apply settings, use the manual standby test, then wake the display. The displayed PWM duty cycle is a controller value, not measured physical brightness.

Choose separate photos for the home and lock screens. Fill crops to the center; Fit preserves the entire image with black borders. In clock mode the wallpaper is darkened by 35%, with configurable clock text color and optional date. Active tiles remain opaque; unused tiles expose the background. Photos are converted to 320 × 240 RGB565 and transferred in acknowledged blocks with SHA-256 integrity verification. A photo is replaced only after complete reception. USB transfer can take tens of seconds per photo. The Mac retains photos; the ESP32 stores them in PSRAM while powered and receives them again after reconnection. They are not yet persisted in device flash. Remove a photo and apply to restore a solid background. The clock keeps running while powered, but a cold boot requires time synchronization.

## Wi-Fi (experimental)

1. Synchronize via USB, open Connection, enter your personal WPA 2.4 GHz network SSID and password, and provision over USB. A random 256-bit shared key is stored in the Mac Keychain; Wi-Fi credentials and key are stored in ESP32 NVS, not in this repository.
2. Wait for the detected IP, select it and switch to Wi-Fi. The Mac connects via TCP port 45820. Grant local-network access if requested. Both devices must be on the same LAN without client isolation. If the IP changes, use USB to rediscover it or enter the new address. There is no mDNS discovery in this release.
3. Power Slate from a compatible battery or USB power supply, then disconnect the Mac data cable. Enable automatic reconnection if desired. Switch back to USB in Connection.

**Security:** provisioning is restricted to the physical USB path. LAN messages use HMAC-SHA256 with a shared key, fresh peer nonces and directional counters. This is not TLS and traffic contents (names, icons, metrics and OTA files) can be observed. Use a trusted personal network only. Do not expose port 45820 to the Internet or configure port forwarding. NVS is unencrypted; someone with physical access can read stored credentials. The implementation is experimental and unaudited; USB remains a physically trusted channel. No cloud remote control is provided.

## Firmware updates: USB / Wi-Fi (experimental)

Slate Studio 0.6.2 drains partial nonblocking USB writes more efficiently, polls at 4 ms only during OTA and sends the next chunk immediately after its ACK. Firmware 0.6.2 advertises optional base64 USB OTA: 3072 data bytes per 4096-character payload instead of 2048 hexadecimal bytes. It retains protocol 6, legacy hex transfers, per-chunk offset acknowledgements, retry handling, SHA-256 integrity verification and ESP image validation. Install the new Studio first: older firmware uses the original hex protocol, so Base64 acceleration takes effect on subsequent updates once firmware 0.6.2 is installed. Speed and reliability still require physical measurements.

Version 0.5.8 avoids cancelling USB OTA on transient HWCDC connection flags and reports actual idle timeout, LAN disconnect or cancellation. The session remains bounded by 30 seconds without progress; the image still needs complete SHA-256 verification before activation. The Mac switches its pump interval from 50 ms to 10 ms while transferring, prevents idle system sleep, displays measured average KiB/s, and limits progress UI refresh to four times per second. New firmware negotiates 2048-byte USB chunks and larger nonblocking writes; older firmware retains smaller chunks. Flash 0.5.8 once via the build script if the previously installed firmware cannot complete USB OTA. The speed and reliability require hardware validation.

Version 0.5.6 uses 512-byte USB OTA chunks. An early rejection from older firmware can restart once with 256-byte chunks. New firmware supports explicit error diagnostics and up to three safe retransmissions of a recoverable chunk, including duplicate acknowledgements without rewriting flash. Fatal flash or verification errors are not retried blindly. The old firmware can only provide a generic error; if installation still fails, bootstrap with the USB build script.

Slate 0.5.1 enables application firmware updates from Slate Studio over USB-C data or the authenticated Wi-Fi link. Existing firmware 0.5.0 supports only Wi-Fi updates, so bootstrap the feature once using the existing Wi-Fi updater or USB build script. Update Slate Studio to 0.5.1 as well. Protocol 6 is unchanged; status reports the firmware version and USB-update capability.

The `app3M_fat9M_16MB` partition scheme provides two 3 MiB application slots. Build with `bash firmware/build.sh compile`. Use only `firmware/build/DeskPad.ino.bin` or the matching `Slate-fnk0104b.bin` release asset — not the merged flash image, bootloader or partition table.

1. In Slate Studio, open Updates and choose USB or Wi-Fi. Use a stable data cable directly to the Mac or stable external power and a trusted LAN for Wi-Fi.
2. Wait for the device handshake and any existing synchronization. Select the application .bin and confirm. The app checks size, ESP32-S3 chip ID and application descriptor.
3. Track acknowledged bytes in the progress bar. The firmware writes to the inactive slot, checks SHA-256 and validates the ESP application image before switching the boot partition. The app waits for reconnection and shows the reported version. Do not disconnect or quit during transfer or verification.
4. Cancel before verification if needed. An interrupted or rejected transfer before activation does not select the incomplete image. Cancellation is disabled once final verification/activation begins.

SHA-256 checks transfer integrity, not publisher authenticity: install only trusted binaries you have compiled or verified yourself for FNK0104B. There is no automatic rollback for bootable but faulty firmware. USB in-app updates need a running compatible Slate firmware; they do not replace ROM bootloader recovery (BOOT + RESET and USB build script). No automatic GitHub release download or additional credentials are included. Both update paths require physical validation.

## Application icon and updates

The supplied app icon is included as `mac/AppIcon.icns` and `mac/AppIcon.svg`. To replace it, add an original square `AppIcon.png` (preferably 1024 × 1024) or `AppIcon.icns` in mac/. PNG takes precedence. The build script embeds the icon. To convert manually, run `cd mac && ./make-icon.sh AppIcon.png`.

Optional Sparkle 2 integration is disabled in default builds. Obtain the official Sparkle framework, generate EdDSA keys with Sparkle tools and keep the private key secret. Host a signed appcast and archive over HTTPS. Configure the build:

```bash
cd mac
SPARKLE_DIR=/path/to/framework-directory \
SLATE_FEED_URL=https://your-server.example/appcast.xml \
SLATE_UPDATE_PUBLIC_KEY=BASE64_PUBLIC_KEY \
./build.sh install
```

Sparkle provides periodic checks and a Check for Updates menu. Use Developer ID signing and notarization for distribution. Private GitHub releases do not automatically provide a publicly accessible updater feed; use authorized hosting or separate publication. Default CI does not sign appcasts or embed update credentials. Never enable automatic installation of untrusted artifacts. See [Sparkle documentation](https://sparkle-project.org/documentation/) and [publishing](https://sparkle-project.org/documentation/publishing/).

## CI and release process

The [workflow](../.github/workflows/build-release.yml) compiles the ESP32 firmware on Linux and the SwiftUI app on macOS for arm64 and x86_64. C++ navigation/display-power tests and Python protocol reference tests run in the firmware job. A pushed tag matching `v*` creates a pre-release after all builds pass, with the application firmware binary, architecture-specific app ZIPs and SHA-256 files. Default app archives are ad-hoc signed, not notarized or Sparkle-signed. macOS runners may consume Actions quotas.

After testing and checking CI, tag a new version, e.g.:

```bash
git tag v0.6.0-beta
git push origin v0.6.0-beta
```

Use a new tag if it already exists. The tests are not end-to-end hardware or transport tests. Validate USB, Wi-Fi, OTA, audio, metrics, standby, brightness and migration on the real device. Print the fit test before the enclosure; check all fasteners, board supports and clearances. Do not use OTA before USB validation.
