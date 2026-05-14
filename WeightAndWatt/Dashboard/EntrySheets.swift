import SwiftUI

struct WeighInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""
    let onSubmit: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Weigh-in")
                .sectionLabel()
            TextField("178.4", text: $text)
                .keyboardType(.decimalPad)
                .font(.system(size: 44, weight: .regular, design: .default).monospacedDigit())
            Hairline()
            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Save") {
                    if let v = Double(text) { onSubmit(v) }
                    dismiss()
                }
                .font(.system(size: 17, weight: .semibold))
                .disabled(Double(text) == nil)
            }
        }
        .padding(20)
    }
}

struct CaloriesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    let onSubmit: (Int) -> Void

    init(current: Int, onSubmit: @escaping (Int) -> Void) {
        self._text = State(initialValue: current > 0 ? "\(current)" : "")
        self.onSubmit = onSubmit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Calories eaten today")
                .sectionLabel()
            TextField("1940", text: $text)
                .keyboardType(.numberPad)
                .font(.system(size: 44, weight: .regular, design: .default).monospacedDigit())
            Hairline()
            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Save") {
                    if let v = Int(text) { onSubmit(v) }
                    dismiss()
                }
                .font(.system(size: 17, weight: .semibold))
                .disabled(Int(text) == nil)
            }
        }
        .padding(20)
    }
}
