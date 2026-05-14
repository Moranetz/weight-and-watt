import SwiftUI

struct ErrorBanner: View {
    let message: String
    let onRetry: (() -> Void)?
    let onDismiss: () -> Void
    @State private var visible = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.system(size: 13))
                .lineLimit(2)
            Spacer(minLength: 8)
            if let onRetry {
                Button {
                    Haptics.tap()
                    onRetry()
                    onDismiss()
                } label: {
                    Text("Retry")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
            }
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(.tertiarySystemBackground))
                .shadow(color: Color.black.opacity(0.15), radius: 12, y: 4)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .opacity(visible ? 1 : 0)
        .offset(y: visible ? 0 : 30)
        .onAppear {
            withAnimation(.spring(duration: 0.35)) { visible = true }
            Haptics.warn()
        }
    }
}
