#if os(macOS)
import SwiftUI
import RAMCore

/// The whole widget: a frosted card with the ring, the app list and a quiet footer.
struct WidgetView: View {
    @ObservedObject var model: WidgetModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        card
            .padding(Layout.shadowMargin)
            .frame(width: Layout.windowSize.width, height: Layout.windowSize.height, alignment: .top)
    }

    private var card: some View {
        VStack(spacing: 20) {
            if let snapshot = model.snapshot {
                RingGauge(summary: snapshot.summary, pressure: snapshot.pressure)
                AppList(apps: snapshot.apps, tint: Palette.color(for: snapshot.pressure.colorRole))
                Divider().opacity(0.5)
                FooterStats(summary: snapshot.summary)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, minHeight: 160)
            }
        }
        .padding(20)
        .frame(width: Layout.cardWidth)
        .background {
            RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.12), radius: 16, x: 0, y: 6)
        }
        .overlay {
            // A hairline edge, brighter while the card can be dragged (Option held).
            RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous)
                .strokeBorder(Color.primary.opacity(model.isMovable ? 0.28 : 0.07),
                              lineWidth: model.isMovable ? 1 : 0.5)
        }
        .fontDesign(.rounded)
        .animation(reduceMotion ? nil : Animation.spring(response: 0.55, dampingFraction: 0.86), value: model.snapshot)
        .animation(.easeInOut(duration: 0.2), value: model.isMovable)
    }
}

// MARK: - Ring

/// Overall usage as a ring, colored by memory pressure, with what's still available in the middle.
struct RingGauge: View {
    let summary: MemorySummary
    let pressure: PressureLevel

    private let diameter: CGFloat = 148
    private let lineWidth: CGFloat = 12

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: summary.usedFraction)
                    .stroke(Palette.color(for: pressure.colorRole),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text(ByteFormatter.gigabytes(fromBytes: summary.available))
                        .font(.rounded(30, .semibold))
                        .monospacedDigit()
                    Text("available")
                        .font(.rounded(13, .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(lineWidth / 2)   // the stroke is centred on the path; keep it inside the frame
            .frame(width: diameter, height: diameter)

            Text("\(ByteFormatter.gigabytes(fromBytes: summary.used)) of \(ByteFormatter.gigabytes(fromBytes: summary.total)) used")
                .font(.rounded(11, .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(ByteFormatter.gigabytes(fromBytes: summary.available)) available. \(pressure.accessibilityLabel).")
    }
}

// MARK: - App list

struct AppList: View {
    let apps: RankedApps
    let tint: Color

    var body: some View {
        VStack(spacing: 10) {
            ForEach(apps.top) { group in
                AppRow(icon: .group(group.kind), name: group.displayName, detail: nil,
                       bytes: group.footprintBytes,
                       fraction: apps.barFraction(for: group.footprintBytes), tint: tint)
                    .transition(.opacity)
            }
            if let other = apps.other {
                AppRow(icon: .other, name: "Other",
                       detail: other.appCount == 1 ? "1 app" : "\(other.appCount) apps",
                       bytes: other.footprintBytes,
                       fraction: apps.barFraction(for: other.footprintBytes), tint: tint)
                    .transition(.opacity)
            }
        }
    }
}

/// Icon, name, size, and a capsule bar scaled to the largest row.
struct AppRow: View {
    enum Icon {
        case group(AppGroup.Kind)
        case other
    }

    let icon: Icon
    let name: String
    let detail: String?
    let bytes: UInt64
    let fraction: Double
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            RowIcon(icon: icon)
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(name)
                        .font(.rounded(13, .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if let detail {
                        Text(detail)
                            .font(.rounded(11))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    Text(ByteFormatter.string(fromBytes: bytes))
                        .font(.rounded(12, .medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
                CapsuleBar(fraction: fraction, tint: tint)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(ByteFormatter.string(fromBytes: bytes))")
    }
}

struct RowIcon: View {
    let icon: AppRow.Icon

    var body: some View {
        switch icon {
        case .group(.bundle(let path)):
            Image(nsImage: AppIconCache.shared.icon(forBundleAt: path))
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
        case .group(.process):
            symbolTile("terminal")
        case .group(.system):
            symbolTile("gearshape")
        case .other:
            symbolTile("square.grid.2x2")
        }
    }

    /// Non-app rows get a quiet SF Symbol on a soft tile, the same size as an app icon.
    private func symbolTile(_ name: String) -> some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color.primary.opacity(0.07))
            .overlay {
                Image(systemName: name)
                    .font(.rounded(11, .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(1)
    }
}

struct CapsuleBar: View {
    let fraction: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.07))
                Capsule()
                    .fill(tint.opacity(0.6))
                    // Never shorter than a dot, so tiny apps still read as a bar.
                    .frame(width: max(proxy.size.height, proxy.size.width * fraction))
            }
        }
        .frame(height: 5)
    }
}

// MARK: - Footer

/// Swap (only when in use), compressed and cached memory, small and secondary.
struct FooterStats: View {
    let summary: MemorySummary

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if summary.showsSwap {
                stat("Swap", summary.swapUsed)
            }
            stat("Compressed", summary.compressed)
            stat("Cached", summary.cached)
        }
    }

    private func stat(_ label: String, _ bytes: UInt64) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(ByteFormatter.string(fromBytes: bytes))
                .font(.rounded(12, .semibold))
                .monospacedDigit()
            Text(label)
                .font(.rounded(10.5, .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Preview

struct WidgetView_Previews: PreviewProvider {
    static var previews: some View {
        let model = WidgetModel(source: FakeMemorySource.demo())
        model.start()
        return WidgetView(model: model)
    }
}
#endif
