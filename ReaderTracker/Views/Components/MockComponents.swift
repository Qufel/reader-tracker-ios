import SwiftUI

struct SectionHeader: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.subheadline)
            }
        }
    }
}

struct StatusBadge: View {
    let status: ProgressStatus
    var format: Format = .print

    var body: some View {
        let (title, color) = statusPresentation
        Text(title)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .foregroundStyle(color)
            .background(color.opacity(0.12), in: Capsule())
    }

    private var statusPresentation: (String, Color) {
        switch status {
        case .want: return (format == .print ? "Want to read" : "Want to listen", AppColors.secondary)
        case .inProgress: return (format == .print ? "Reading" : "Listening",
                                  format == .print ? AppColors.primary : AppColors.secondary)
        case .finished: return ("Finished", AppColors.primary)
        }
    }
}

struct FormatBadge: View {
    let format: Format

    var body: some View {
        Text(format == .print ? "Book" : "Audiobook")
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundStyle(color)
            .background(color.opacity(0.12), in: Capsule())
    }

    private var color: Color {
        format == .print ? AppColors.primary : AppColors.secondary
    }
}

struct MockEmptyState: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 38))
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

struct MockStatCard: View {
    let title: String
    let value: String
    let icon: String
    var tint: Color = AppColors.primary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(tint)
            Text(value).font(.title2.bold())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }
}
