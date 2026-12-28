<div align="center">

<img src="mac/AppIcon.svg" alt="Slate icon" width="100">

# Slate

**Your desk. Your controls.**

A compact, customizable touchscreen controller for macOS — powered by an ESP32-S3 and designed to be built at home.

![Version](https://img.shields.io/badge/version-0.6.2--beta-536c89)
![macOS](https://img.shields.io/badge/macOS-13%2B-252c38)
![ESP32-S3](https://img.shields.io/badge/hardware-ESP32--S3-375d77)
![Status](https://img.shields.io/badge/status-prototype-d39b43)

[Discover Slate](#discover-slate) · [Hardware](#hardware) · [Get started](#get-started) · [Documentation](#documentation)

</div>

![Slate assembled in its removable 45-degree desktop cradle](docs/images/slate-product.svg)

<sub>Product design illustration based on the included enclosure dimensions and stand geometry. Not a photograph of an assembled unit.</sub>

## Discover Slate

Slate brings everyday Mac controls within reach. Launch an application, trigger a shortcut, control music or glance at system information without leaving your current workspace. Configure everything in **Slate Studio**, a native macOS companion, and synchronize your layouts to the physical touchscreen.

The project combines custom ESP32 firmware, a native SwiftUI application and a printable enclosure in a single repository. It is designed to be adaptable: the hardware can stay on your desk or be removed from its inclined stand and powered by a compatible battery.

### Highlights

| | |
| --- | --- |
| **Touch-first controls** | Nine buttons per page, up to six pages per layout, swipe navigation and nested folder workflows. |
| **Make it personal** | App icons, custom images, button colors, labels, photo wallpapers and a clock lock screen. |
| **Built for macOS** | App launching, media controls, keyboard shortcuts, files, URLs and contextual profiles. |
| **Live information** | CPU usage, estimated RAM usage, system thermal state, clock and estimated battery level. |
| **Wired or wireless** | USB-C data connection and experimental authenticated local Wi-Fi. |
| **Made to evolve** | Editable 3D models, configurable firmware, CI builds and experimental firmware updates via USB or Wi-Fi. |

![Illustrative Slate home, lock screen and additional page](docs/images/slate-experience.svg)

<sub>Illustrative interface concepts; the real display uses a 320 × 240-pixel framebuffer.</sub>

## Slate Studio

Slate Studio is the control center for your device. Its adaptive SwiftUI interface provides a dedicated button editor and separate pages for folders, profiles, display, audio, battery, connectivity and updates.

- Configure actions and import application icons or custom images. Run existing Apple Shortcuts from a dedicated action that lists shortcuts installed on your Mac.
- Reorder buttons by drag and drop, create pages and organize controls into folders. Create and link a folder directly from any button, drag existing folders onto the grid and open their contents from the inspector.
- Associate multiple macOS applications with one shared profile. Switching between applications assigned to the same profile preserves the current page or folder. Add and remove each association independently; legacy single-app profiles are loaded automatically.
- Distinct play/pause, previous/next, volume and mute glyphs, while keeping custom button icons.
- A persistent USB/Wi-Fi/offline indicator reflects the actual data connection, including clock standby.
- Adjust normal and standby brightness, timeout, click sound and volume.
- Choose independent home and lock-screen photos, with crop or fit modes.
- Choose a clock, dimmed display, display off or always-on mode.
- Enable launch at login and keep the companion running in the background.

The companion must be running for Mac actions, live metrics and host-managed folder/profile navigation. Wallpaper and layout data are restored from the Mac after a device restart; device settings are retained separately.

## Hardware

| Component | Specification |
| --- | --- |
| Development board | Freenove FNK0104B, 2.8-inch model |
| Microcontroller | ESP32-S3 |
| Memory | 16 MB Flash / 8 MB PSRAM |
| Display | 2.8-inch, 320 × 240, capacitive touch |
| Connectivity | USB-C data / 2.4 GHz Wi-Fi |
| Audio | ES8311 codec, compatible speaker |
| Power | USB-C or compatible protected single-cell 3.7 V LiPo |
| Enclosure | Two printed parts + removable 45° cradle |

A battery is optional. Verify connector pitch, polarity, permitted charging current and physical clearance before connecting one. Battery percentage is estimated from voltage; presence is configured manually in this version. The thermal widget reports macOS thermal state, not a sensor temperature in degrees.

### Optional battery and slide switch

Slate can run from a compatible single-cell LiPo battery, with an optional physical slide switch for isolating the battery.

| Slide switch | Optional protected battery |
| --- | --- |
| ![3D illustration of the slide switch](docs/images/slate-slide-switch.jpg) | ![3D illustration of a single-cell LiPo pack](docs/images/slate-optional-battery.jpg) |
| The [switch enclosure](case/with-switch/) is designed for a 23.35 mm mounting length and 18.30 mm screw pitch. | A 3.7 V nominal protected 1S LiPo; 403450 is an example of a nominal cell size (4 × 34 × 50 mm). Check the full pack dimensions, connector, polarity and electrical ratings. |

<sub>Illustrative 3D renders, not photographs or verified physical pinouts. The exact battery and switch electrical ratings must be checked before assembly.</sub>

![Logical battery wiring showing the slide switch in series with the positive battery lead and the negative lead connected directly to the board](docs/images/slate-battery-wiring.svg)

The switch disconnects the battery, not the USB-C supply. With the switch OFF, the battery is also disconnected from the onboard charger. With it ON, the compatible battery can charge via the board when USB-C is attached. **Verify the connector polarity, actual switch contacts and DC ratings before connecting a battery.**

See the [battery and switch wiring guide](docs/battery-power.md) for assembly precautions, electrical checks and manufacturer documentation.

### Print your own enclosure

![Slate enclosure parts and 45-degree side profile](docs/images/slate-enclosure.svg)

The enclosure measures **90.6 × 54.6 mm**, with a choice of 20.8 or 22.8 mm depth. The removable cradle holds the screen at 45° to the desk.

| Enclosure variant | Depth | Files |
| --- | --- | --- |
| With slide switch (23.35 mm mounting length, 18.30 mm screw pitch) | 22.8 mm | [STL + OpenSCAD](case/with-switch/) |
| Without switch, matching deeper enclosure | 22.8 mm | [STL + OpenSCAD](case/without-switch/22.8mm/) |
| Without switch, original enclosure | 20.8 mm | [STL + OpenSCAD](case/without-switch/20.8mm/) |

See the [case selection and printing guide](case/) for all files. Print the fit test first, and for the switch variant use the [switch fit test](case/with-switch/Slate_test_interruttore_23_35.stl) to check movement and mounting. Do not mix 20.8 and 22.8 mm front and rear pieces.

Suggested starting settings: PLA or PETG, 0.2 mm layers, 3–4 walls and 15–20% infill. Validate screw length, internal switch clearance and battery space before final assembly. The models are digitally checked but not physically validated; the drawings above are schematic rather than manufacturing drawings.

## Get started

### 1. Prerequisites

- macOS 13 or later with Xcode Command Line Tools.
- Arduino CLI, ESP32 Arduino core 3.2.0, LovyanGFX 1.3.0 and ArduinoJson 7.4.3.
- Freenove FNK0104B and a USB-C data cable.

Install the tools if needed:

```bash
xcode-select --install
brew install arduino-cli
arduino-cli config add board_manager.additional_urls https://espressif.github.io/arduino-esp32/package_esp32_index.json
arduino-cli core update-index
arduino-cli core install esp32:esp32@3.2.0
arduino-cli lib install "LovyanGFX@1.3.0" "ArduinoJson@7.4.3"
```

If the board manager URL is already configured, skip adding it again.

### 2. Flash the firmware

Clone this repository, close any running copy of Slate or DeskPad Studio, then connect the board.

```bash
git clone https://github.com/Giacomo29/Slate.git
cd Slate
arduino-cli board list
cd firmware
./build.sh flash
```

If multiple devices appear, specify the port: `./build.sh flash /dev/cu.usbmodemXXXX`. If upload fails, try a direct USB connection and enter download mode using BOOT + RESET.

### 3. Install Slate Studio

```bash
cd ../mac
./build.sh install
```

The application is installed in `~/Applications/Slate Studio.app`. Allow Accessibility or Automation permissions when required by the actions you select. Open the connection section, connect via USB and synchronize your layout.

Firmware and app versions should match (v0.5.x uses protocol 6). Version 0.5.1 enables firmware updates through USB directly from Slate Studio. See the [technical guide](docs/technical-guide.md) for Wi-Fi provisioning, OTA, migration, troubleshooting and the optional Sparkle updater.

## Architecture

```mermaid
flowchart LR
    U["Slate Studio · macOS"] <-->|USB-C or authenticated LAN| F["Slate firmware · ESP32-S3"]
    U --> A["Apps · shortcuts · metrics"]
    F --> D["Touchscreen · audio · power"]
```

| Directory | Contents |
| --- | --- |
| [firmware/](firmware/) | ESP32 Arduino firmware and board drivers |
| [mac/](mac/) | SwiftUI application, transport, icon and build scripts |
| [case/](case/) | Printable STL and editable OpenSCAD sources |
| [tests/](tests/) | Navigation, standby and protocol reference tests |
| [docs/](docs/) | Technical documentation and project illustrations |
| [.github/workflows/](.github/workflows/) | Automated firmware and macOS builds, tagged pre-releases |

## Development status

**Slate v0.6.2 is a beta prototype.** The code includes the features described above, but this release still requires full toolchain and physical-device validation. USB, Wi-Fi, OTA, audio, backlight control and migration should be tested before everyday use.

| Area | Status |
| --- | --- |
| Editor, pages, profiles, wallpapers | Implemented; integration testing needed |
| USB and local Wi-Fi | Implemented; wireless path experimental |
| Firmware updates | USB or Wi-Fi in Slate Studio; experimental, manual confirmation and trusted binary required |
| macOS automatic updates | Optional Sparkle integration; signed HTTPS feed not configured |
| CI / tagged pre-releases | Workflow configured; build results visible in [Actions](https://github.com/Giacomo29/Slate/actions) |
| Printed enclosure | Models included; fit test recommended |

### Roadmap

- [ ] Complete physical testing of the current beta.
- [ ] Improve Wi-Fi discovery and reconnection.
- [ ] Persist device wallpapers and layouts across cold boots without a Mac.
- [ ] Configure signed, notarized macOS releases and Sparkle distribution.
- [ ] Validate OTA recovery and firmware authenticity.
- [ ] Refine enclosure fit and publish photographs of the assembled device.

## Documentation

- [Technical guide](docs/technical-guide.md) — setup, operation, network security, OTA and release configuration.
- [Optional battery and slide switch](docs/battery-power.md) — component selection, logical circuit and assembly precautions.
- [Previous v0.5 notes (Italian)](docs/legacy-v0.5-it.md) — original detailed implementation notes.
- [Legacy v0.3 hardware notes](docs/legacy-v0.3.md) — board-level implementation details.
- [Releases](https://github.com/Giacomo29/Slate/releases) · [Issues](https://github.com/Giacomo29/Slate/issues)

Slate is an independent project. It is not affiliated with Apple, Elgato or Freenove. Slate’s source code and enclosure models are available under the [MIT License](LICENSE). Artwork, logos, and third-party material are outside the scope of this license.

---

<div align="center">

**Slate** · Built for a more personal desktop.

</div>
