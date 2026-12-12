import SwiftUI

struct SettingsView: View {
    @Bindable var model: MeterModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(value: $model.calibration, in: -2...2, step: 0.1) {
                        HStack {
                            Text("Calibration")
                            Spacer()
                            Text(String(format: "%+.1f EV", model.calibration))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("Meter a grey card with this app and with a light meter you trust. Set the difference here.")
                }

                Section("Metering") {
                    Picker("Spot size", selection: $model.spotAngle) {
                        ForEach(SpotAngle.allCases) { angle in
                            Text(angle.title).tag(angle)
                        }
                    }
                    Picker("Steps", selection: $model.increment) {
                        ForEach(StopIncrement.allCases) { increment in
                            Text(increment.title).tag(increment)
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
