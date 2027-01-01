import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var health: HealthStore
    @State private var page = 0

    var body: some View {
        ZStack {
            BlueField().ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer(minLength: 40)
                content
                Spacer()
                pager
                primaryButton
                    .padding(.bottom, 32)
            }
        }
        .foregroundStyle(Palette.onField)
        .preferredColorScheme(.light)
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
            BathroomScale(top: "+4 LB", bottom: "MOSTLY WATER", pretzel: true)
                .frame(maxWidth: 300)
                .accessibilityHidden(true)
            Text("Weight & Watt")
                .font(Theme.slab(38))
                .multilineTextAlignment(.center)
            Text("Find out what you really burn in a day, from what you eat and which way the scale goes.")
                .font(Theme.text(18))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)
        }
    }

    private var stepGoalPicker: some View {
        VStack(spacing: 24) {
            Text("Step goal")
                .font(Theme.slab(28))
            Text("\(settings.stepGoal.formatted())")
                .font(Theme.slab(64))
            HStack(spacing: 24) {
                Button { Haptics.soft(); settings.stepGoal = max(2000, settings.stepGoal - 500) } label: {
                    Image(systemName: "minus").font(.system(size: 20, weight: .bold)).foregroundStyle(Palette.ink).frame(width: 64, height: 56)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Palette.gold))
                }
                Button { Haptics.soft(); settings.stepGoal = min(20000, settings.stepGoal + 500) } label: {
                    Image(systemName: "plus").font(.system(size: 20, weight: .bold)).foregroundStyle(Palette.ink).frame(width: 64, height: 56)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Palette.gold))
                }
            }
            .buttonStyle(.plain)
            Text("Pick a number you can reach on most days.")
                .font(Theme.text(16))
                .foregroundStyle(Palette.onField)
        }
    }

    private var deficitPicker: some View {
        VStack(spacing: 24) {
            Text("Eat this much less than you burn")
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
                .font(Theme.slab(28))
            HStack(alignment: .lastTextBaseline) {
                Text("\(settings.energyUnit.fromKcal(settings.dailyDeficitTarget))")
                    .font(Theme.slab(64))
                Text(settings.energyUnit.label)
                    .font(Theme.text(17, .regular)).foregroundStyle(Palette.onField)
            }
            HStack(spacing: 24) {
                Button { Haptics.soft(); settings.dailyDeficitTarget = max(0, settings.dailyDeficitTarget - 50) } label: {
                    Image(systemName: "minus").font(.system(size: 20, weight: .bold)).foregroundStyle(Palette.ink).frame(width: 64, height: 56)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Palette.gold))
                }
                Button { Haptics.soft(); settings.dailyDeficitTarget = min(1000, settings.dailyDeficitTarget + 50) } label: {
                    Image(systemName: "plus").font(.system(size: 20, weight: .bold)).foregroundStyle(Palette.ink).frame(width: 64, height: 56)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Palette.gold))
                }
            }
            .buttonStyle(.plain)
            Text("0 keeps your weight where it is. 250 is about half a pound a week, 500 about a pound.")
                .font(Theme.text(16))
                .foregroundStyle(Palette.onField)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }

    private var connect: some View {
        VStack(spacing: 16) {
            Image(systemName: "heart.fill")
                .font(.system(size: 56))
                .foregroundStyle(Palette.red)
            Text("Connect Apple Health")
                .font(Theme.slab(28))
            Text("Weight & Watt reads steps, weight, and dietary energy. It writes weigh-ins and meals you log here back to Health.")
                .font(Theme.text(17))
                .foregroundStyle(Palette.onField)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button {
                Haptics.tap()
                settings.demoMode = true
                finish()
            } label: {
                Text("Look around with sample data").underline().font(Theme.text(16, .semibold)).frame(minHeight: 44)
            }
            .padding(.top, 12)
        }
    }

    private var pager: some View {
        HStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { i in
                Circle()
                    .fill(i == page ? Palette.gold : Palette.onField.opacity(0.4))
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
        }
        .buttonStyle(GoldButton())
        .padding(.horizontal, 28)
    }

    private func finish() {
        settings.onboardingComplete = true
    }
}
