import SwiftUI

struct UndoAction: Identifiable, Equatable {
    let id = UUID()
    let label: String
    let undo: () -> Void

    static func == (lhs: UndoAction, rhs: UndoAction) -> Bool { lhs.id == rhs.id }
}

struct UndoBanner: View {
    let action: UndoAction
    let onDismiss: () -> Void
    @State private var visible = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Palette.ink)
            Text(action.label)
                .font(Theme.text(14, .medium))
            Spacer()
            Button {
                Haptics.tap()
                action.undo()
                onDismiss()
            } label: {
                Text("Undo").underline()
                    .font(Theme.text(14, .semibold))
                    .foregroundStyle(Palette.ink)
            }
            .buttonStyle(.plain)
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(Theme.text(12, .medium))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.gold)
                .shadow(color: Palette.fieldDeep, radius: 0, x: 3, y: 4)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .opacity(visible ? 1 : 0)
        .offset(y: visible ? 0 : 30)
        .onAppear {
            withAnimation(.spring(duration: 0.35)) { visible = true }
            Task {
                try? await Task.sleep(for: .seconds(5))
                withAnimation(.easeOut(duration: 0.25)) { visible = false }
                try? await Task.sleep(for: .milliseconds(280))
                onDismiss()
            }
        }
    }
}
