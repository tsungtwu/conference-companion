import SwiftUI

// MARK: - Capsule action button (icon + label + optional shortcut hint)

struct CapsuleButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    var shortcut: String? = nil
    var prominent: Bool = false
    var tint: Color = Theme.accent
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(prominent ? Color.white.opacity(0.75) : Theme.text3)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(prominent ? Color.white.opacity(0.18) : Theme.surface3,
                                    in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.s + 2)
            .foregroundStyle(prominent ? Color.white : Theme.text1)
            .background {
                let shape = RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
                if prominent {
                    shape.fill(tint)
                } else {
                    shape.fill(hovering ? Theme.surface3 : Theme.surface2)
                        .overlay(shape.stroke(Theme.border, lineWidth: 1))
                }
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - Empty state

struct EmptyState: View {
    let systemImage: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    var actionTitle: LocalizedStringKey? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: Space.l) {
            Image(systemName: systemImage)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Theme.text3)
            VStack(spacing: Space.xs) {
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.text1)
                Text(message).font(.system(size: 13)).foregroundStyle(Theme.text2)
                    .multilineTextAlignment(.center)
            }
            if let actionTitle, let action {
                CapsuleButton(title: actionTitle, systemImage: "plus", prominent: true, action: action)
            }
        }
        .frame(maxWidth: 360)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.base)
    }
}

// MARK: - Status pill

struct StatusPill: View {
    let text: LocalizedStringKey
    var color: Color = Theme.text3
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, Space.s)
            .padding(.vertical, 3)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }
}

// MARK: - Flow layout (wrapping chips)

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for sv in subviews {
            let size = sv.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth.isFinite ? maxWidth : x, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for sv in subviews {
            let size = sv.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX; y += rowHeight + spacing; rowHeight = 0
            }
            sv.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Label / tag editor

struct LabelEditor: View {
    @Binding var labels: [String]
    var placeholder: LocalizedStringKey = "加標籤…（Enter 新增）"
    @State private var newLabel = ""

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if !labels.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(labels, id: \.self) { label in
                        HStack(spacing: 4) {
                            Text(label).font(.system(size: 11, weight: .medium))
                            Button { labels.removeAll { $0 == label } } label: {
                                Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                            }
                            .buttonStyle(.plain)
                        }
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, Space.s).padding(.vertical, 3)
                        .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                    }
                }
            }
            HStack(spacing: Space.xs) {
                Image(systemName: "tag").font(.system(size: 11)).foregroundStyle(Theme.text3)
                TextField(placeholder, text: $newLabel)
                    .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(Theme.text1)
                    .onSubmit(add)
                if !newLabel.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button(action: add) {
                        Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent)
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Space.s).padding(.vertical, 5)
            .background(Theme.surface1, in: RoundedRectangle(cornerRadius: Radius.control))
            .overlay(RoundedRectangle(cornerRadius: Radius.control).stroke(Theme.border, lineWidth: 1))
        }
    }

    private func add() {
        let t = newLabel.trimmingCharacters(in: .whitespaces)
        newLabel = ""
        guard !t.isEmpty, !labels.contains(t) else { return }
        labels.append(t)
    }
}

/// Compact read-only chips row (for the sidebar).
struct LabelChips: View {
    let labels: [String]
    var body: some View {
        HStack(spacing: 4) {
            ForEach(labels.prefix(3), id: \.self) { label in
                Text(label)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Mono timestamp chip

struct TimeChip: View {
    let seconds: TimeInterval
    var highlighted: Bool = false
    var body: some View {
        Text(TimeFmt.clock(seconds))
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(highlighted ? Theme.accent : Theme.text3)
    }
}
