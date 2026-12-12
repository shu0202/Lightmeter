# Lightmeter

A native iOS light meter for film photography. It uses the iPhone camera to measure the light and calculates the exposure for your film camera.

Built with Swift and SwiftUI. Made for the iPhone 16 Pro, and works on other iPhones with iOS 18.

## Features

- **Exposure calculator.** Set 2 of the 3 values (ISO, aperture, shutter speed). The app calculates the third and snaps it to the nearest standard value. It shows the difference from the exact value, and shows values outside the scale in red.
- **Average metering.** A center-weighted average of a 5 × 5 grid on the main camera.
- **Spot metering.** A 1°, 2° or 4° spot on the 5× telephoto camera. Tap the preview to move the spot, and zoom the preview to aim. In low light, spot mode changes to a crop of the main camera.
- **Hold.** Keep a reading while you point the camera somewhere else. The Camera Control button and the volume buttons also hold or release the reading.
- **Warnings.** The app shows "Too bright" or "Too dark" when the reading is not accurate.
- **Exposure compensation** of ±3 stops.
- **Settings:** calibration offset (±2 EV in 0.1 steps), spot size, and step size (1/3, 1/2 or 1 stop).

## Requirements

- Xcode 16 or later
- An iPhone with iOS 18 or later. The simulator has no camera, so the meter does not work there.
- An Apple ID. A free account ("Personal Team") is sufficient.

## Run from Xcode

1. Clone the repository and open the project:

   ```bash
   gh repo clone shu0202/Lightmeter
   ```

   ```bash
   open Lightmeter/Lightmeter.xcodeproj
   ```

2. Select the **Lightmeter** target, then **Signing & Capabilities**. Select your team. If Xcode shows a bundle ID error, change the bundle ID to a unique value, for example `com.<yourname>.lightmeter`.
3. Connect your iPhone and turn on Developer Mode (Settings → Privacy & Security → Developer Mode).
4. Select your iPhone as the run destination and press **⌘R**.

## Run the tests

The unit tests check the exposure formulas and the stop scales. They do not need a device.

```bash
xcodebuild test -project Lightmeter.xcodeproj -scheme Lightmeter -destination 'platform=iOS Simulator,name=iPhone 16 Pro'
```

## Install with SideStore

With a free Apple ID, you can install the app with [SideStore](https://sidestore.io) and refresh it there.

1. Build an unsigned `.ipa`:

   ```bash
   scripts/build-ipa.sh
   ```

   The file goes to `build/Lightmeter.ipa`.
2. Copy the `.ipa` to the iPhone and add it in SideStore. SideStore signs it with your Apple ID.
3. A free Apple ID signs the app for 7 days only. Make a Shortcuts automation that refreshes SideStore each day.

## Calibration

Each iPhone is a little different. Calibrate the app one time:

1. Meter a grey card with Lightmeter and with a light meter or camera meter you trust.
2. Open **Settings** (gear button) and set the difference as the calibration offset.

As a quick check, a sunny day is approximately EV 15, and a bright room is approximately EV 7–8.

## How it works

The app reads the ISO, shutter time, aperture and exposure offset that the camera selected, and calculates the scene exposure value at ISO 100:

```
EV100 = log2(N² / t) − log2(ISO / 100) + exposureTargetOffset
```

For average and spot metering, it compares the linear luminance of the region with the full frame:

```
EV_region = EV100 + log2(Y_region / Y_frame)
```

Then it solves for the value that is not locked. For more detail, see [PLAN.md](PLAN.md).

## Project structure

```
Lightmeter/
  LightmeterApp.swift
  MeterModel.swift            App state and settings
  Camera/
    CameraController.swift    Capture session, camera selection, EV reading
    FrameAnalyzer.swift       Luminance per zone and per spot
  Metering/
    Exposure.swift            EV formulas, solve for the third value
    StopScale.swift           Standard stop values, snapping
    MeteringMode.swift        Average / spot, spot angles
  UI/
    MeterView.swift           Main screen
    CameraPreview.swift       Camera preview layer
    ValueColumn.swift         Value picker with lock button
    SettingsView.swift
LightmeterTests/
  ExposureTests.swift
scripts/
  build-ipa.sh                Builds an unsigned .ipa for sideloading
```

## Planned

- Zone System mode on top of spot metering
- Average of many spot readings
- ND filters, reciprocity failure, presets per camera, and a log of readings
