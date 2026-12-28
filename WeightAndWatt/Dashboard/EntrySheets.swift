import SwiftUI

struct WeighInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""
    @State private var question: String?
    @FocusState private var typing: Bool
    var unit: WeightUnit = .lb
    /// A question to ask before saving, when the weight looks like a typo.
    var check: (Double) -> String? = { _ in nil }
    /// Receives the weight in pounds, whatever unit it was typed in.
    let onSubmit: (Double) -> Void

    private var enteredPounds: Double? {
        NumberEntry.decimal(text).flatMap { $0 > 0 ? unit.toPounds($0) : nil }
    }

    var body: some View {
        ZStack {
            SunWash()
            VStack(alignment: .leading, spacing: 16) {
                Text("Weigh-in")
                    .sectionLabel()
                ZStack {
                    ScalePlatform()
                    TextField(unit == .kg ? "80.9" : "178.4", text: $text)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .focused($typing)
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
                        guard let lb = enteredPounds else { return }
                        if let ask = check(lb) { question = ask } else { submit(lb) }
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(enteredPounds == nil ? Palette.inkSecondary.opacity(0.5) : Palette.green)
                    .disabled(enteredPounds == nil)
                }
            }
            .foregroundStyle(Palette.ink)
            .padding(20)
        }
        .onAppear { typing = true }
        .weighInQuestion($question) { if let lb = enteredPounds { submit(lb) } }
    }

    private func submit(_ lb: Double) {
        Haptics.confirm()
        onSubmit(lb)
        dismiss()
    }
}

extension View {
    func weighInQuestion(_ question: Binding<String?>, save: @escaping () -> Void) -> some View {
        alert("Is that weight right?",
              isPresented: Binding(get: { question.wrappedValue != nil }, set: { if !$0 { question.wrappedValue = nil } }),
              presenting: question.wrappedValue) { _ in
            Button("Save it", action: save)
            Button("Fix it", role: .cancel) {}
        } message: { Text($0) }
    }
}

struct CaloriesSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    let yesterdayCalories: Int?
    let avgLast7: Int?
    let unit: EnergyUnit
    /// Receives the day's total in kcal, whatever unit it was typed in.
    let onSubmit: (Int) -> Void

    /// `current`, `yesterdayCalories` and `avgLast7` are kcal. The field and chips show `unit`.
    init(current: Int, yesterdayCalories: Int? = nil, avgLast7: Int? = nil, unit: EnergyUnit = .kcal,
         onSubmit: @escaping (Int) -> Void) {
        self._text = State(initialValue: current > 0 ? "\(unit.fromKcal(current))" : "")
        self.yesterdayCalories = yesterdayCalories.map(unit.fromKcal)
        self.avgLast7 = avgLast7.map(unit.fromKcal)
        self.unit = unit
        self.onSubmit = onSubmit
    }

    private var quickAddSteps: [Int] { unit == .kJ ? [500, 1000, 2000] : [100, 250, 500] }

    var body: some View {
        ZStack(alignment: .top) {
            SunWash()
            VStack(alignment: .leading, spacing: 16) {
                Text(unit == .kJ ? "Energy eaten today, kJ" : "Calories eaten today")
                    .sectionLabel()
                TextField(unit == .kJ ? "8100" : "1940", text: $text)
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
                        if let v = Int(text) { Haptics.confirm(); onSubmit(unit.toKcal(v)) }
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
                ForEach(quickAddSteps, id: \.self) { delta in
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
