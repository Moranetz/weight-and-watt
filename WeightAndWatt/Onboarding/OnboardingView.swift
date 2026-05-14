import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var health: HealthStore
    @State private var page = 0

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer(minLength: 40)
                content
                Spacer()
                pager
                primaryButton
                    .padding(.bottom, 32)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case 0: welcome
        case 1: stepGoalPicker
        case 2: deficitPicker
        default: connect
        }
    }

    private var welcome: some View {
        VStack(spacing: 16) {
            Text("Weight & Watt")
                .font(.system(size: 56, weight: .light, design: .serif))
            Text("A maintenance number that updates itself.")
                .font(.system(size: 17))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Text("Eaten calories ± your weight trend = your real TDEE. Read from Apple Health, written back when you log.")
                .font(.system(size: 14))
                .foregroundStyle(.secondary.opacity(0.8))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
                .padding(.top, 8)
        }
    }

    private var stepGoalPicker: some View {
        VStack(spacing: 24) {
            Text("Step goal")
                .font(.system(size: 28, weight: .light, design: .serif))
            Text("\(settings.stepGoal.formatted())")
                .font(.system(size: 64, weight: .light, design: .serif).monospacedDigit())
            HStack(spacing: 24) {
                Button { Haptics.soft(); settings.stepGoal = max(2000, settings.stepGoal - 500) } label: {
                    Image(systemName: "minus").font(.system(size: 18)).frame(width: 56, height: 56)
                        .background(Circle().fill(Color.primary.opacity(0.06)))
                }
                Button { Haptics.soft(); settings.stepGoal = min(20000, settings.stepGoal + 500) } label: {
                    Image(systemName: "plus").font(.system(size: 18)).frame(width: 56, height: 56)
                        .background(Circle().fill(Color.primary.opacity(0.06)))
                }
            }
            .buttonStyle(.plain)
            Text("WHO recommends 7–10k.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }

    private var deficitPicker: some View {
        VStack(spacing: 24) {
            Text("Daily deficit")
                .font(.system(size: 28, weight: .light, design: .serif))
            HStack(alignment: .lastTextBaseline) {
                Text("\(settings.dailyDeficitTarget)")
                    .font(.system(size: 64, weight: .light, design: .serif).monospacedDigit())
                Text(settings.energyUnit.label)
                    .font(.system(size: 17)).foregroundStyle(.secondary)
            }
            HStack(spacing: 24) {
                Button { Haptics.soft(); settings.dailyDeficitTarget = max(0, settings.dailyDeficitTarget - 50) } label: {
                    Image(systemName: "minus").font(.system(size: 18)).frame(width: 56, height: 56)
                        .background(Circle().fill(Color.primary.opacity(0.06)))
                }
                Button { Haptics.soft(); settings.dailyDeficitTarget = min(1000, settings.dailyDeficitTarget + 50) } label: {
                    Image(systemName: "plus").font(.system(size: 18)).frame(width: 56, height: 56)
                        .background(Circle().fill(Color.primary.opacity(0.06)))
                }
            }
            .buttonStyle(.plain)
            Text("0 = maintenance. 240 ≈ 0.5 lb/wk loss. 500 ≈ 1 lb/wk.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }

    private var connect: some View {
        VStack(spacing: 16) {
            Image(systemName: "heart.text.square.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.pink)
            Text("Connect Apple Health")
                .font(.system(size: 28, weight: .light, design: .serif))
            Text("Weight & Watt reads steps, weight, and dietary energy. It writes weigh-ins and meals you log here back to Health.")
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button("Skip for now (use demo)") {
                Haptics.tap()
                settings.demoMode = true
                finish()
            }
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .padding(.top, 12)
        }
    }

    private var pager: some View {
        HStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { i in
                Circle()
                    .fill(i == page ? Color.primary.opacity(0.7) : Color.primary.opacity(0.15))
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.bottom, 24)
    }

    private var primaryButton: some View {
        Button {
            Haptics.tap()
            if page < 3 {
                withAnimation(.snappy) { page += 1 }
            } else {
                Task {
                    settings.demoMode = false
                    await health.requestAuthorization()
                    finish()
                }
            }
        } label: {
            Text(page < 3 ? "Continue" : "Connect")
                .font(.system(size: 16, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    Capsule().fill(Color.accentColor)
                )
                .foregroundStyle(Color.white)
                .padding(.horizontal, 32)
        }
        .buttonStyle(.plain)
    }

    private func finish() {
        settings.onboardingComplete = true
    }
}
