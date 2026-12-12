# Lightmeter — Plan

A native iOS light meter for film photography. It uses the iPhone camera to measure the light. It installs with a free Apple ID and refreshes with SideStore.

## Scope of version 1

1. **Exposure calculator.** The three values are ISO, aperture (f-number) and shutter speed. The user sets 2 values. The app calculates the third value.
2. **Two metering modes.**
   - **Average metering** (center-weighted): the app divides the frame into a grid of zones and calculates a weighted average.
   - **Spot metering**: the app measures only a small circle (1°, 2° or 4°). The user taps the preview to move the circle, and can zoom the preview to aim.

Not in version 1: Zone System mode, incident metering, reciprocity failure, flash metering, presets per camera. See "Decisions after research" at the end.

## Target device: iPhone 16 Pro

| Camera | Equivalent focal length | Aperture | Horizontal view | Use in the app |
|---|---|---|---|---|
| Main ("Fusion", 48 MP) | 24 mm | f/1.78 | ≈ 74° | Average metering. Spot fallback in low light. |
| Telephoto (5×, 12 MP) | 120 mm | f/2.8 | ≈ 17° | Spot metering. A 1° spot is ≈ 6 % of the frame width. |
| Ultra wide (48 MP) | 13 mm | f/2.2 | ≈ 108° | Not used. |

- The 16 Pro has the **Camera Control** button. With `AVCaptureEventInteraction` (iOS 17.2+), the Camera Control button and the volume buttons can take a reading (HOLD).
- The telephoto lens has a smaller aperture and a smaller sensor, so it is less accurate in the dark. When the telephoto image is too dark (high ISO, much noise), the spot mode changes to the main camera and measures a crop. The screen shows which camera is active.
- The app reads `lensAperture` from the active camera. It does not use a fixed number.

## Tech decisions

| Item | Decision |
|---|---|
| Language / UI | Swift, SwiftUI |
| Minimum iOS | 18 |
| Camera | AVFoundation. Main camera (`builtInWideAngleCamera`) for average, telephoto (`builtInTelephotoCamera`) for spot. On phones without a telephoto, spot uses a crop of the main camera. |
| Project file | Xcode project, made in Xcode (File > New > Project > App) |
| Signing | Free Apple ID ("Personal Team") |
| Distribution | `.ipa` file, installed and refreshed with SideStore |
| Extensions | None (so the app uses only 1 App ID) |

## How the meter works

### 1. Exposure value from the camera

The camera runs in continuous auto-exposure. For each frame, read these values from `AVCaptureDevice`:

- `iso` — the ISO the camera selected
- `exposureDuration` — the shutter time `t` in seconds
- `lensAperture` — the f-number `N` (fixed on iPhone, for example f/1.78)
- `exposureTargetOffset` — how far the current exposure is from the camera's target, in stops

Calculate the scene exposure value at ISO 100:

```
EV100 = log2(N² / t) − log2(ISO / 100) + exposureTargetOffset
```

### 2. Region brightness (for average and spot)

The camera's auto-exposure meters the full frame. To meter a region, read the pixels of each video frame (`AVCaptureVideoDataOutput`, BGRA):

1. Convert each pixel to luminance: `Y = 0.2126 R + 0.7152 G + 0.0722 B`.
2. Remove the sRGB gamma to get linear values.
3. Compare the region to the frame average and adjust the EV:

```
EV_region = EV100 + log2(Y_region / Y_frame)
```

If the region has too many clipped pixels (near 0 or 255), show a warning ("too bright" / "too dark") because the reading is not accurate.

### 3. Average metering

- Divide the frame into a 5 × 5 grid.
- Calculate the linear luminance of each zone.
- Use a center-weighted average. Example weights: center zone 3, inner ring 2, outer ring 1.
- Optional later: ignore the brightest zone (often the sky or a light source).

### 4. Spot metering

- Spot mode uses the 5× telephoto camera (≈ 17° view).
- The spot is a circle of 1°, 2° or 4° (default 2°). On the telephoto, 1° ≈ 6 % of the frame width. Measure only the pixels inside this circle.
- The user taps the preview to move the circle. A digital zoom (1×–3×) in the preview helps to aim.
- In low light, change to the main camera and measure a crop of the same angle (see "Target device").
- Show the spot reading with a "hold" button, so the user can measure, then point the camera somewhere else.

### 5. Exposure calculator

Start from the measured `EV100` plus the user's exposure compensation (±3 stops, steps of 1/3).

The user locks 2 of the 3 values. The app calculates the third:

```
EV_ISO = EV100 + log2(ISO / 100)

Shutter:  t   = N² / 2^EV_ISO
Aperture: N   = √(t · 2^EV_ISO)
ISO:      ISO = 100 · N² / (t · 2^EV100)
```

- Snap the result to the nearest standard value in 1/3 stops.
- Show the difference between the exact value and the snapped value (for example "+0.2 EV").
- If the result is outside the scale (for example, faster than 1/8000 s or wider than f/1.0), show it in red.

Standard scales (1/3 stops):

- **ISO:** 25, 32, 40, 50, 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200, 6400
- **Aperture:** f/1, 1.1, 1.2, 1.4, 1.6, 1.8, 2, 2.2, 2.5, 2.8, 3.2, 3.5, 4, 4.5, 5, 5.6, 6.3, 7.1, 8, 9, 10, 11, 13, 14, 16, 18, 20, 22, 32
- **Shutter:** 30 s … 1 s, 1/2 … 1/8000 (also "B" for times longer than 30 s, shown as a number of seconds)

### 6. Calibration

Each iPhone is a little different. Add a calibration offset in settings (±2 EV, steps of 0.1). Set it one time: compare the app with a real light meter or a camera's built-in meter on a grey card.

## Screen layout

```
┌──────────────────────────┐
│  Camera preview          │
│   (grid or spot circle)  │
│                          │
├──────────────────────────┤
│  [ Avg | Spot ]    HOLD  │
│  EV 12.3   comp +0.0     │
├──────────────────────────┤
│  ISO      f/      1/s    │
│  400 🔒   8 🔒    250    │   ← unlocked value = result
│  (wheel)  (wheel) (wheel)│
└──────────────────────────┘
```

- Each value has a lock button. Exactly 2 values are locked at a time. When the user locks a third, the oldest lock opens.
- The calculated value has a different color.
- Settings (gear button): calibration offset, spot size, ISO/aperture/shutter limits.

## Code structure

```
Lightmeter/
  LightmeterApp.swift
  Camera/
    CameraController.swift     // AVCaptureSession, device settings, frame output
    FrameAnalyzer.swift        // luminance per zone and per spot
  Metering/
    Exposure.swift             // EV formulas, solve for the third value
    StopScale.swift            // standard 1/3-stop values, snapping
    MeteringMode.swift         // average / spot
  UI/
    MeterView.swift            // main screen
    CameraPreview.swift        // UIViewRepresentable for the preview layer
    ValueWheel.swift           // picker with lock button
    SettingsView.swift
  Tests/
    ExposureTests.swift        // formula and snapping tests
```

## Steps

### Step 0 — Project setup
- [ ] Make a new Xcode project "Lightmeter" in this folder (SwiftUI, iOS 18).
- [ ] Set the bundle ID, for example `com.<yourname>.lightmeter`.
- [ ] Select your Personal Team under Signing & Capabilities.
- [ ] Add `NSCameraUsageDescription` to Info.plist.
- [ ] Lock the orientation to portrait.

### Step 1 — Exposure math (no camera)
- [ ] `StopScale`: standard values and snapping.
- [ ] `Exposure`: EV formulas and "solve for the third value".
- [ ] Unit tests. Example: EV 15 (sunny 16), ISO 100, f/16 → 1/125 s.

### Step 2 — Camera and EV reading
- [ ] `CameraController`: start the session, ask for camera permission.
- [ ] Read ISO, duration, aperture and target offset. Calculate `EV100`.
- [ ] Change between the main camera (average) and the telephoto camera (spot).
- [ ] Show the camera preview and the live EV number.
- [ ] Camera Control and volume buttons take a reading (`AVCaptureEventInteraction`).

### Step 3 — Average and spot metering
- [ ] `FrameAnalyzer`: linear luminance per 5 × 5 zone and for the spot circle.
- [ ] Average mode: center-weighted average.
- [ ] Spot mode: telephoto camera, tap to move, 1°/2°/4° angle, preview zoom 1×–3×, hold button, clipping warning.
- [ ] Low-light fallback from the telephoto to a crop of the main camera.
- [ ] Smooth the reading (average over approximately 0.5 s) so the number does not jump.

### Step 4 — Calculator UI
- [ ] Three wheels with lock buttons.
- [ ] Show the calculated value, the snap difference and the out-of-range color.
- [ ] Exposure compensation control.

### Step 5 — Settings and calibration
- [ ] Calibration offset, spot size, value limits.
- [ ] Save settings with `@AppStorage`.

### Step 6 — Test on the iPhone
- [ ] Run from Xcode on the iPhone (Developer Mode on).
- [ ] Compare with a known scene: sunny day ≈ EV 15, bright room ≈ EV 7–8.
- [ ] Set the calibration offset.

### Step 7 — Package and install with SideStore
- [ ] Build for "Any iOS Device (arm64)" in Release.
- [ ] Put `Lightmeter.app` in a `Payload/` folder, zip it, change the extension to `.ipa`.
- [ ] Add the `.ipa` in SideStore.
- [ ] Make a Shortcuts automation to refresh SideStore every day.

## Research: other apps

| App | What it does | Ideas for us |
|---|---|---|
| **myLightMeter PRO** (David Quiles, 4.99 USD) | Reflected and incident metering. Av and Tv priority, auto ISO, or lock aperture + shutter to get ISO. 1/3, 1/2 or 1 stop steps. Tap to spot meter in Pro mode, with a zoomed view. Average of many readings. ND filters, reciprocity, presets, sessions with notes and photos. "Classic" analog dial UI and "Pro" data UI. Warning lights for unreliable readings. | Our "lock 2, get 1" is the same idea. Add selectable step size, a low-light warning and "average of readings". |
| **mySPOTMETER** (same developer) | Spot meter only. 1°, 2° and 4° spot angles. Reads shadows, highlights and middle grey to show scene contrast. Volume button takes a reading. | Selectable spot angle. High/low readings and contrast range. Volume button for the reading. |
| **Spot Meter Pro** | 2° spot on the wide camera, 1° on the telephoto. Zone System dial: move the middle-grey reading to the zone you want. "Tone Picker" mode. Calibration ±1 EV in 0.1 steps. Custom ranges. Log of readings. | Zone System as a mode on top of spot. Calibration in 0.1 steps. |
| **CalcuLight** | Zone overlay that shows the zone (0–X) of the current reading. | Show the zone of each spot reading. |
| **Pocket Light Meter** | Reflected metering, spot with a zoomed view, saves notes and location, reciprocity. | Zoomed preview to aim the spot. |
| **Lumu** (app + hardware) | Without the hardware, the smallest spot is about 10°. | The camera lens limits a true small spot. Use zoom to aim. |

### What the apps have in common
- None of them advertises evaluative / matrix metering. They use **average (full frame)** and **spot**.
- The **Zone System** is always an extra on top of **spot** metering.
- A small true spot (1°) uses the **telephoto** camera. On the wide camera, apps use a **zoomed preview** to aim.

## Decisions after research

1. **Metering modes.** Version 1: **Average** (center-weighted, from the 5 × 5 grid) and **Spot**. Version 2: **Zone System** on top of spot.
   - Zone System: place a spot reading on a zone (0–X, Zone V = middle grey) to set the exposure. Then show the zone of each next spot reading, plus the high/low readings and the contrast range in stops.
2. **Camera.** The target is an **iPhone 16 Pro**, so version 1 uses the **main** camera for average and the **5× telephoto** for spot. This gives a true 1° spot. In low light, spot changes to a crop of the main camera.

### Additions to version 1
- Spot angle: 1°, 2° or 4° (default 2°).
- Step size: 1/3, 1/2 or 1 stop.
- Calibration: ±2 EV in 0.1 steps (already in the plan).
- Low-light / clipping warning light.
- Telephoto camera for spot.
- Camera Control and volume buttons take a reading.

### Later (version 2+)
- Zone System mode.
- Average of many spot readings.
- ND filters, reciprocity failure, presets per camera, log of readings with notes.

## Sources
- [myLightMeter PRO — App Store](https://apps.apple.com/us/app/mylightmeter-pro/id583922375)
- [Spot Meter Pro — App Store](https://apps.apple.com/us/app/spot-meter-pro/id1558581037)
- [mySPOTMETER](https://mwm.ai/apps/myspotmeter/6789911475)
- [CalcuLight — App Store](https://apps.apple.com/ee/app/calculight/id6758964459)
- [The Best Light Meter Apps (PhotoWorkout)](https://www.photoworkout.com/best-light-meter-apps)
- [Best Light Meter App (Shotkit)](https://shotkit.com/best-light-meter-app/)
