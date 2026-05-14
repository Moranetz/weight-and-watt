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
                    if let v = Double(text) { Haptics.confirm(); onSubmit(v) }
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
    let yesterdayCalories: Int?
    let avgLast7: Int?
    let onSubmit: (Int) -> Void

    init(current: Int, yesterdayCalories: Int? = nil, avgLast7: Int? = nil, onSubmit: @escaping (Int) -> Void) {
        self._text = State(initialValue: current > 0 ? "\(current)" : "")
        self.yesterdayCalories = yesterdayCalories
        self.avgLast7 = avgLast7
        self.onSubmit = onSubmit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Calories eaten today")
                .sectionLabel()
            TextField("1940", text: $text)
                .keyboardType(.numberPad)
                .font(.system(size: 44, weight: .regular, design: .default).monospacedDigit())
            quickAddRow
            Hairline()
            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Save") {
                    if let v = Int(text) { Haptics.confirm(); onSubmit(v) }
                    dismiss()
                }
                .font(.system(size: 17, weight: .semibold))
                .disabled(Int(text) == nil)
            }
        }
        .padding(20)
    }

    private var quickAddRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let yest = yesterdayCalories, yest > 0 {
                    chip("Yesterday \(yest)") { Haptics.soft(); text = "\(yest)" }
                }
                if let avg = avgLast7, avg > 0 {
                    chip("Avg 7d \(avg)") { Haptics.soft(); text = "\(avg)" }
                }
                ForEach([100, 250, 500], id: \.self) { delta in
                    chip("+\(delta)") {
                        Haptics.soft()
                        let base = Int(text) ?? 0
                        text = "\(base + delta)"
                    }
                }
            }
        }
    }

    private func chip(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(Color.primary.opacity(0.06)))
                .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
    }
}
