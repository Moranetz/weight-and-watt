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
                .foregroundStyle(Color.accentColor)
            Text(action.label)
                .font(.system(size: 14, weight: .medium))
            Spacer()
            Button {
                Haptics.tap()
                action.undo()
                onDismiss()
            } label: {
                Text("Undo")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.plain)
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            Capsule().fill(Color(.tertiarySystemBackground))
                .shadow(color: Color.black.opacity(0.15), radius: 12, y: 4)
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
