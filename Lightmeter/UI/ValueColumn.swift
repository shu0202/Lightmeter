import SwiftUI

/// One of ISO, aperture and shutter. A locked value shows a wheel. The calculated value shows the result.
struct ValueColumn: View {
    let parameter: ExposureParameter
    let values: [StopValue]
    let isLocked: Bool
    @Binding var selection: Int
    /// The calculation result, when this column is the calculated one.
    let result: ExposureResult?
    /// Locks the calculated value, or unlocks a locked one so it becomes the calculated value.
    let onToggleLock: () -> Void

    var body: some View {
        VStack(spacing: 4) {
            Text(parameter.title)
                .font(.caption)
                .foregroundStyle(isLocked ? Color.secondary : Theme.accent)

            Group {
                if isLocked {
                    Picker(parameter.title, selection: $selection) {
                        ForEach(values.indices, id: \.self) { index in
                            Text(values[index].label)
                                .font(.title3.monospacedDigit())
                                .tag(index)
                        }
                    }
                    .pickerStyle(.wheel)
                } else {
                    resultView
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onToggleLock)
                }
            }
            .frame(height: 120)
            .frame(maxWidth: .infinity)
            .compositingGroup()
            .clipped()

            Button(action: onToggleLock) {
                // Values you set can change, so they show an open lock. The calculated value cannot.
                Image(systemName: isLocked ? "lock.open" : "lock.fill")
                    .font(.body)
                    .foregroundStyle(isLocked ? Theme.accent : Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .accessibilityLabel(isLocked ? "Calculate \(parameter.title)" : "Set \(parameter.title)")
        }
        .padding(.vertical, 8)
        .background(isLocked ? Color.white.opacity(0.06) : Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder private var resultView: some View {
        if let result {
            VStack(spacing: 6) {
                Text(result.isOutOfRange
                     ? StopScale.exactLabel(for: parameter, value: result.exactValue)
                     : values[result.index].label)
                    .font(.title.weight(.medium).monospacedDigit())
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(result.isOutOfRange ? Theme.danger : Theme.accent)
                if result.isOutOfRange {
                    Text("Out of range")
                        .font(.caption2)
                        .foregroundStyle(Theme.danger)
                } else if abs(result.offset) >= 0.05 {
                    Text(String(format: "%+.1f EV", result.offset))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            Text("—")
                .font(.title.weight(.medium))
                .foregroundStyle(.secondary)
        }
    }
}
