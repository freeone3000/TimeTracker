import SwiftUI

/// The hourly rate as tappable text that turns into a field when tapped.
///
/// The rate lives in `UserDefaults` via `@AppStorage`, so it persists across
/// launches and every view observing it updates together.
struct HourlyRateField: View {
    @AppStorage(HourlyRate.storageKey) private var hourlyRate = HourlyRate.defaultValue

    @State private var draft = ""
    @State private var isEditing = false
    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if isEditing {
                TextField("Rate", text: $draft)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 92)
                    .focused($isFocused)
                    .submitLabel(.done)
                    .onSubmit(commit)
                    // A decimal pad has no return key, so give it an explicit Done.
                    .toolbar {
                        ToolbarItemGroup(placement: .keyboard) {
                            Spacer()
                            Button("Done", action: commit)
                        }
                    }
                    // Tapping elsewhere dismisses the keyboard; keep the edit.
                    .onChange(of: isFocused) { _, focused in
                        if !focused { commit() }
                    }
            } else {
                Button(action: beginEditing) {
                    Text(HourlyRate.text(hourlyRate))
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .accessibilityLabel("Hourly rate, \(HourlyRate.text(hourlyRate))")
                .accessibilityHint("Double tap to change the hourly rate")
            }
        }
    }

    private func beginEditing() {
        draft = HourlyRate.editableText(hourlyRate)
        isEditing = true
        isFocused = true
    }

    /// Keeps the previous rate if the input cannot be read as a number.
    private func commit() {
        if let parsed = HourlyRate.parse(draft) {
            hourlyRate = parsed
        }
        isEditing = false
        isFocused = false
    }
}

#Preview {
    HourlyRateField()
}
