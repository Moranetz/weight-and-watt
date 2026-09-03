import SwiftUI

struct WeighInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""
    let onSubmit: (Double) -> Void

    var body: some View {
        ZStack {
            SunWash()
            VStack(alignment: .leading, spacing: 16) {
                Text("Weigh-in")
                    .sectionLabel()
                ZStack {
                    ScalePlatform()
                    TextField("178.4", text: $text)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .font(.system(size: 38, weight: .regular, design: .serif).monospacedDigit())
                        .foregroundStyle(Palette.ink)
                }
                .frame(height: 76)
                .padding(.vertical, 4)
                Hairline()
                HStack {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.inkSecondary)
                    Spacer()
                    Button("Save") {
                        if let v = Double(text) { Haptics.confirm(); onSubmit(v) }
                        dismiss()
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Double(text) == nil ? Palette.inkSecondary.opacity(0.5) : Palette.green)
                    .disabled(Double(text) == nil)
                }
            }
            .foregroundStyle(Palette.ink)
            .padding(20)
        }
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
        ZStack(alignment: .top) {
            SunWash()
            VStack(alignment: .leading, spacing: 16) {
                Text("Calories eaten today")
                    .sectionLabel()
                TextField("1940", text: $text)
                    .keyboardType(.numberPad)
                    .font(.system(size: 44, weight: .regular, design: .serif).monospacedDigit())
                    .foregroundStyle(Palette.brassInk)
                quickAddRow
                Hairline()
                HStack {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.inkSecondary)
                    Spacer()
                    Button("Save") {
                        if let v = Int(text) { Haptics.confirm(); onSubmit(v) }
                        dismiss()
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Int(text) == nil ? Palette.inkSecondary.opacity(0.5) : Palette.green)
                    .disabled(Int(text) == nil)
                }
            }
            .foregroundStyle(Palette.ink)
            .padding(20)
            .padding(.top, 14)
            .background(LedgerBackground(ruleCount: 1))
            .padding(.horizontal, 12)
            .padding(.top, 8)
        }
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
                .background(Capsule().fill(Palette.greenField))
                .foregroundStyle(Palette.green)
        }
        .buttonStyle(.plain)
    }
}
