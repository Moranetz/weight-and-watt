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
        ZStack(alignment: .top) {
            BlueField()
            ScrollView { VStack(alignment: .leading, spacing: 16) {
                Text("What does the scale say, in \(unit == .kg ? "kilograms" : "pounds")?")
                    .sectionLabel()
                TextField(unit == .kg ? "80.9" : "178.4", text: $text, prompt: Text(unit == .kg ? "80.9" : "178.4").foregroundColor(Palette.inkFaint))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .focused($typing)
                    .font(Theme.text(42, .bold))
                    .foregroundStyle(Palette.red)
                    .frame(minHeight: 76)
                    .background(Palette.paperLit, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.crustDeep, lineWidth: 4))
                HStack {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.inkSecondary)
                    Spacer()
                    Button("Save") {
                        guard let lb = enteredPounds else { return }
                        if let ask = check(lb) { question = ask } else { submit(lb) }
                    }
                    .font(Theme.text(17, .semibold))
                    .foregroundStyle(enteredPounds == nil ? Palette.inkSecondary.opacity(0.5) : Palette.green)
                    .disabled(enteredPounds == nil)
                }
            }
            .foregroundStyle(Palette.ink)
            .padding(18)
            .paperCard()
            .padding(16) }
            .scrollBounceBehavior(.basedOnSize)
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
            BlueField()
            ScrollView { VStack(alignment: .leading, spacing: 16) {
                Text(unit == .kJ ? "Energy eaten today, kJ" : "Calories eaten today")
                    .sectionLabel()
                TextField(unit == .kJ ? "8100" : "1940", text: $text)
                    .keyboardType(.numberPad)
                    .font(Theme.slab(44))
                    .foregroundStyle(Palette.ink)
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
                    .font(Theme.text(17, .semibold))
                    .foregroundStyle(Int(text) == nil ? Palette.inkSecondary.opacity(0.5) : Palette.green)
                    .disabled(Int(text) == nil)
                }
            }
            .foregroundStyle(Palette.ink)
            .padding(18)
            .paperCard()
            .padding(16) }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var quickAddRow: some View {
        ViewThatFits(in: .horizontal) {
            VStack(alignment: .leading, spacing: 8) { HStack(spacing: 8) { addChips }; HStack(spacing: 8) { usualChips } }
            VStack(alignment: .leading, spacing: 8) { addChips; usualChips }
        }
    }

    @ViewBuilder private var addChips: some View {
        ForEach(quickAddSteps, id: \.self) { delta in
            chip("+\(delta)") {
                Haptics.soft()
                text = "\((Int(text) ?? 0) + delta)"
            }
        }
    }

    @ViewBuilder private var usualChips: some View {
        if let yest = yesterdayCalories, yest > 0 {
            chip("Yesterday \(yest)") { Haptics.soft(); text = "\(yest)" }
        }
        if let avg = avgLast7, avg > 0 {
            chip("Usual day \(avg)") { Haptics.soft(); text = "\(avg)" }
        }
    }

    private func chip(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .lineLimit(1).fixedSize()
                .font(Theme.text(13, .medium))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .frame(minHeight: 44)
                .background(Capsule().fill(Palette.gold))
                .foregroundStyle(Palette.ink)
        }
        .buttonStyle(.plain)
    }
}
