import SwiftUI

struct DayDetailSheet: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    let day: DailySnapshot
    let isToday: Bool
    let onSaveWeight: (Double, Date) -> Void
    let onSaveCalories: (Int, Date) -> Void
    let onDeleteWeight: (Date) -> Void
    let onDeleteCalories: (Date) -> Void
    /// A question to ask before saving, when the weight looks like a typo.
    var checkWeight: (Double) -> String? = { _ in nil }
    var onSaveProtein: ((Double, Date) -> Void)? = nil
    var onDeleteProtein: ((Date) -> Void)? = nil

    @State private var weightText: String = ""
    @State private var calorieText: String = ""
    @State private var proteinText: String = ""
    @State private var question: String?
    @FocusState private var focused: Field?

    enum Field { case weight, calories, protein }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    header
                    VStack(spacing: 0) {
                    field(label: "Weight",
                          unit: settings.weightUnit.label,
                          text: $weightText,
                          focus: .weight,
                          original: originalWeightText,
                          onDelete: day.weightLb != nil ? { onDeleteWeight(day.date); dismiss() } : nil)
                    Hairline().padding(.leading, Theme.gutter)
                    field(label: "Calories",
                          unit: settings.energyUnit.label,
                          text: $calorieText,
                          focus: .calories,
                          original: originalCalorieText,
                          onDelete: day.caloriesEaten != nil ? { onDeleteCalories(day.date); dismiss() } : nil)
                    if settings.showMacros {
                        Hairline().padding(.leading, Theme.gutter)
                        field(label: "Protein",
                              unit: "g",
                              text: $proteinText,
                              focus: .protein,
                              original: originalProteinText,
                              onDelete: (day.proteinG != nil && onDeleteProtein != nil) ? { onDeleteProtein?(day.date); dismiss() } : nil)
                    }
                    Hairline().padding(.leading, Theme.gutter)
                    readOnlyRow("Steps", value: day.steps.map { "\($0.formatted())" } ?? "—")
                    Hairline().padding(.leading, Theme.gutter)
                    readOnlyRow("Active", value: day.activeEnergyKcal.map { "\(settings.energyUnit.fromKcal($0)) \(settings.energyUnit.label)" } ?? "—")
                    }
                    .paperCard()
                    .padding(.horizontal, Theme.gutter)
                    sourceFooter
                }
            }
            .background(BlueField())
            .foregroundStyle(Palette.ink)
            .toolbarBackground(Palette.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                        .foregroundStyle(Palette.inkSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        if let lb = newWeight, let ask = checkWeight(lb) { question = ask } else { save() }
                    }
                        .font(Theme.text(17, .semibold))
                        .foregroundStyle(isDirty ? Palette.green : Palette.inkSecondary.opacity(0.5))
                        .disabled(!isDirty)
                }
            }
        }
        .onAppear {
            weightText = originalWeightText
            calorieText = originalCalorieText
            proteinText = originalProteinText
        }
        .weighInQuestion($question) { save() }
        .presentationDetents([.medium, .large])
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(day.date, format: .dateTime.weekday(.wide).month(.wide).day())
                .font(Theme.slab(24))
            Text(isToday ? "Today" : relativeLabel)
                .font(Theme.secondaryFont)
                .foregroundStyle(Palette.onFieldSoft)
        }
        .foregroundStyle(Palette.onField)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 16)
    }

    private var relativeLabel: String {
        let cal = Calendar.current
        let nowBucket = cal.dayBucket(for: Date(), cutoffHour: settings.dayCutoffHour)
        let days = cal.dateComponents([.day], from: day.date, to: nowBucket).day ?? 0
        if days == 0 { return "Today" }
        if days == 1 { return "Yesterday" }
        return "\(days) days ago"
    }

    @ViewBuilder
    private func field(label: String, unit: String, text: Binding<String>, focus: Field, original: String, onDelete: (() -> Void)?) -> some View {
        HStack {
            Text(label)
                .font(Theme.labelFont)
                .foregroundStyle(Palette.inkSecondary)
            Spacer()
            TextField(placeholder(forUnit: unit), text: text)
                .keyboardType(focus == .weight ? .decimalPad : .numberPad)
                .multilineTextAlignment(.trailing)
                .font(Theme.valueFont)
                .focused($focused, equals: focus)
                .frame(width: 110)
            Text(unit)
                .font(Theme.secondaryFont)
                .foregroundStyle(Palette.inkSecondary)
                .fixedSize()
            if let onDelete {
                Button(action: { Haptics.warn(); onDelete() }) {
                    Image(systemName: "trash")
                        .foregroundStyle(Palette.rust)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete \(label.lowercased())")
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .padding(.horizontal, Theme.gutter)
        .frame(minHeight: 64)
    }

    /// The calorie field's placeholder ("1940") was leaking into the protein field too,
    /// since both used `unit != "lb"/"kg"` as the same branch — a protein row showing
    /// "1940 g" reads as a real, already-logged value on an otherwise empty day.
    private func placeholder(forUnit unit: String) -> String {
        switch unit {
        case "lb", "kg": return "180.5"
        case "g": return "150"
        default: return "1940"
        }
    }

    private func readOnlyRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(Theme.labelFont)
                .foregroundStyle(Palette.inkSecondary)
            Spacer()
            Text(value)
                .font(Theme.valueFont)
                .foregroundStyle(Palette.inkSecondary)
        }
        .padding(.horizontal, Theme.gutter)
        .frame(minHeight: 56)
    }

    private var sourceFooter: some View {
        Text(settings.demoMode ? "Sample data. Your changes stay in the app." : "Changes are saved to Apple Health on this day.")
            .font(Theme.text(12, .regular))
            .foregroundStyle(Palette.onField)
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 24)
    }

    private var originalWeightText: String {
        guard let lb = day.weightLb else { return "" }
        return String(format: "%.1f", settings.weightUnit.fromPounds(lb))
    }

    private var originalCalorieText: String {
        guard let kcal = day.caloriesEaten else { return "" }
        return "\(settings.energyUnit.fromKcal(kcal))"
    }

    private var originalProteinText: String {
        guard let g = day.proteinG else { return "" }
        return "\(Int(g))"
    }

    private var isDirty: Bool {
        weightText != originalWeightText
        || calorieText != originalCalorieText
        || proteinText != originalProteinText
    }

    /// The typed weight in pounds, when it was changed.
    private var newWeight: Double? {
        guard weightText != originalWeightText, let v = NumberEntry.decimal(weightText), v > 0 else { return nil }
        return settings.weightUnit.toPounds(v)
    }

    // The callbacks receive the day itself. Where the entry is stamped inside that day is
    // decided by whoever writes it, which knows the day-cutoff setting.
    private func save() {
        Haptics.confirm()
        if let lb = newWeight { onSaveWeight(lb, day.date) }
        if calorieText != originalCalorieText, let v = Int(calorieText) {
            onSaveCalories(settings.energyUnit.toKcal(v), day.date)
        }
        if proteinText != originalProteinText, let v = NumberEntry.decimal(proteinText), let onSaveProtein {
            onSaveProtein(v, day.date)
        }
        dismiss()
    }
}
