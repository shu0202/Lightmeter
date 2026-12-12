import AVKit
import SwiftUI

enum Theme {
    static let accent = Color(red: 0.94, green: 0.71, blue: 0.29)
    static let danger = Color(red: 1, green: 0.42, blue: 0.42)
}

struct MeterView: View {
    @State private var model = MeterModel()
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 12) {
            preview
            controls
            readout
            HStack(spacing: 8) {
                ForEach(ExposureParameter.allCases) { parameter in
                    column(for: parameter)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .background(Color.black.ignoresSafeArea())
        .task { model.start() }
        .onCameraCaptureEvent { event in
            // Camera Control and the volume buttons hold or release the reading.
            if event.phase == .ended { model.toggleHold() }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(model: model)
        }
    }

    // MARK: - Preview

    private var preview: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                CameraPreview(session: model.camera.session, configurationID: model.camera.configurationID) { devicePoint, viewPoint in
                    guard model.mode == .spot else { return }
                    model.setSpot(devicePoint: devicePoint, viewPoint: viewPoint)
                }

                if model.mode == .average {
                    ZoneGrid()
                        .allowsHitTesting(false)
                } else {
                    spotCircle(in: geometry.size)
                        .allowsHitTesting(false)
                }

                chips
                    .padding(8)

                if model.camera.status == .denied || model.camera.status == .unavailable {
                    cameraMessage
                }
            }
        }
        .frame(height: 300)
        .background(Color.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    /// The spot drawn at its real size. The buffer's long side runs along the preview height.
    private func spotCircle(in size: CGSize) -> some View {
        let bufferLong = 1280.0, bufferShort = 720.0
        let scale = max(size.width / bufferShort, size.height / bufferLong)
        let diameter = max(12, 2 * model.camera.spotRadius * bufferLong * scale)
        return Circle()
            .stroke(Theme.accent, lineWidth: 1.5)
            .frame(width: diameter, height: diameter)
            .position(x: model.spotViewPoint.x * size.width, y: model.spotViewPoint.y * size.height)
    }

    private var chips: some View {
        HStack(spacing: 6) {
            Chip(text: lensLabel)
            if model.mode == .spot {
                Chip(text: model.spotAngle.title)
            }
            if model.camera.isLowLightFallback {
                Chip(text: "Low light", systemImage: "moon")
            }
            Spacer()
            if let warning = model.camera.warning {
                Chip(text: warning.title, systemImage: "exclamationmark.triangle", tint: Theme.accent)
            }
        }
    }

    private var lensLabel: String {
        let zoom = Int(model.camera.effectiveZoom.rounded())
        switch model.camera.lens {
        case .main: return zoom > 1 ? "Main \(zoom)× crop" : "Main 1×"
        case .telephoto: return "Tele \(zoom)×"
        }
    }

    private var cameraMessage: some View {
        VStack(spacing: 12) {
            Text(model.camera.status == .denied ? "Camera access is off" : "No camera found")
                .font(.headline)
            if model.camera.status == .denied {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.7))
    }

    // MARK: - Controls

    private var controls: some View {
        HStack(spacing: 8) {
            Picker("Metering", selection: $model.mode) {
                ForEach(MeteringMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if model.mode == .spot {
                Button {
                    model.cycleSpotZoom()
                } label: {
                    Text("\(Int(model.spotZoom))×")
                        .font(.subheadline.monospacedDigit())
                        .frame(minWidth: 28)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Preview zoom \(Int(model.spotZoom)) times")
            }

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Settings")
        }
        .tint(.white)
    }

    private var readout: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("EV")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(model.measuredEV.map { String(format: "%.1f", $0) } ?? "—")
                .font(.system(size: 40, weight: .medium).monospacedDigit())
                .foregroundStyle(model.isHeld ? Theme.accent : .white)
                .contentTransition(.numericText())

            Spacer()

            HStack(spacing: 2) {
                Button { model.adjustCompensation(by: -1) } label: {
                    Image(systemName: "minus").frame(width: 28, height: 28)
                }
                .accessibilityLabel("Less exposure")
                VStack(spacing: 0) {
                    Text("comp").font(.caption2).foregroundStyle(.secondary)
                    Text(String(format: "%+.1f", model.compensation))
                        .font(.subheadline.monospacedDigit())
                }
                Button { model.adjustCompensation(by: 1) } label: {
                    Image(systemName: "plus").frame(width: 28, height: 28)
                }
                .accessibilityLabel("More exposure")
            }
            .tint(.white)

            Button {
                model.toggleHold()
            } label: {
                Label(model.isHeld ? "Held" : "Hold", systemImage: model.isHeld ? "lock.fill" : "lock.open")
                    .font(.subheadline)
            }
            .buttonStyle(.bordered)
            .tint(model.isHeld ? Theme.accent : .white)
        }
        .padding(.horizontal, 4)
    }

    private func column(for parameter: ExposureParameter) -> some View {
        let isLocked = model.calculator.locks.contains(parameter)
        return ValueColumn(
            parameter: parameter,
            values: model.calculator.values(for: parameter),
            isLocked: isLocked,
            selection: Binding(
                get: { model.calculator.index(for: parameter) },
                set: { model.calculator.setIndex($0, for: parameter) }
            ),
            result: isLocked ? nil : model.result,
            onToggleLock: { model.toggleLock(parameter) }
        )
    }
}

private struct Chip: View {
    let text: String
    var systemImage: String?
    var tint: Color = .white

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
            }
            Text(text)
        }
        .font(.caption2)
        .foregroundStyle(tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
    }
}

/// The 5 × 5 metering grid. Brighter lines mark the zones with more weight.
private struct ZoneGrid: View {
    var body: some View {
        GeometryReader { geometry in
            let n = FrameAnalyzer.gridSize
            let cellWidth = geometry.size.width / CGFloat(n)
            let cellHeight = geometry.size.height / CGFloat(n)
            ZStack {
                Path { path in
                    for i in 1..<n {
                        path.move(to: CGPoint(x: CGFloat(i) * cellWidth, y: 0))
                        path.addLine(to: CGPoint(x: CGFloat(i) * cellWidth, y: geometry.size.height))
                        path.move(to: CGPoint(x: 0, y: CGFloat(i) * cellHeight))
                        path.addLine(to: CGPoint(x: geometry.size.width, y: CGFloat(i) * cellHeight))
                    }
                }
                .stroke(Color.white.opacity(0.15), lineWidth: 0.5)

                Rectangle()
                    .stroke(Color.white.opacity(0.3), lineWidth: 0.5)
                    .frame(width: cellWidth * 3, height: cellHeight * 3)
                Rectangle()
                    .stroke(Color.white.opacity(0.55), lineWidth: 0.5)
                    .frame(width: cellWidth, height: cellHeight)
            }
        }
    }
}
