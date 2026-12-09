#if os(macOS)
import SwiftUI
import RAMCore

/// The frosted card with the selected memory chart and its optional breakdown.
struct WidgetView: View {
    @ObservedObject var model: WidgetModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let size = Layout.windowSize(appearance: model.appearance, isBreakdownExpanded: model.isBreakdownExpanded)
        card
            .frame(width: Layout.cardWidth, height: size.height - 2 * Layout.shadowMargin, alignment: .top)
            .background {
                RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .shadow(color: .black.opacity(0.12), radius: 16, x: 0, y: 6)
            }
            .overlay {
                // The edge brightens when the card can be dragged with Option.
                RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(model.isMovable ? 0.28 : 0.07),
                                  lineWidth: model.isMovable ? 1 : 0.5)
            }
            .animation(.easeInOut(duration: 0.2), value: model.isMovable)
            .padding(Layout.shadowMargin)
            .frame(width: size.width, height: size.height, alignment: .top)
    }

    private var card: some View {
        VStack(spacing: 0) {
            header
                .padding(.bottom, Layout.headerSpacing)

            Group {
                if let snapshot = model.snapshot {
                    summary(for: snapshot)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: Layout.summaryHeight(appearance: model.appearance))
            .padding(.bottom, Layout.summarySpacing)

            // PanelController places the native button here so it can accept the first click.
            Color.clear
                .frame(height: Layout.disclosureHeight)
                .overlay(alignment: .top) { CardRule() }
                .accessibilityHidden(true)

            if model.isBreakdownExpanded, let snapshot = model.snapshot {
                AppList(apps: snapshot.apps, appearance: model.appearance,
                        tint: Palette.color(for: snapshot.pressure.colorRole))
                    .padding(.top, Layout.breakdownSpacing)
            }

            if model.appearance.showsFooterStats, let snapshot = model.snapshot {
                FooterStats(summary: snapshot.summary)
                    .padding(.top, 6)
                    .frame(height: Layout.footerHeight)
                    .overlay(alignment: .top) { CardRule().padding(.top, 4) }
            }
        }
        .padding(Layout.cardPadding)
        .animation(reduceMotion ? nil : Animation.spring(response: 0.55, dampingFraction: 0.86), value: model.snapshot)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "memorychip")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.color(for: .calm))
                .frame(width: 22, height: 22)
                .background(Palette.color(for: .calm).opacity(0.14), in: RoundedRectangle(cornerRadius: 6))
                .accessibilityHidden(true)
            Text("RAMDeck")
                .font(.rounded(14, .semibold))
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 60)
        .frame(height: Layout.headerHeight)
    }

    @ViewBuilder private func summary(for snapshot: MemorySnapshot) -> some View {
        switch model.appearance.chartStyle {
        case .ring:
            RingGauge(summary: snapshot.summary, pressure: snapshot.pressure)
        case .stacked:
            StackedMemoryChart(summary: snapshot.summary, apps: snapshot.apps)
        case .ranked:
            RankedMemoryChart(summary: snapshot.summary, pressure: snapshot.pressure)
        }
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

            HStack(spacing: 10) {
                Text(summary.usedMemoryText)
                    .font(.rounded(11, .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                PressureIndicator(pressure: pressure)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(ByteFormatter.gigabytes(fromBytes: summary.available)) available. \(summary.usedMemoryText). \(pressure.accessibilityLabel).")
    }
}

// MARK: - App list

struct AppList: View {
    let apps: RankedApps
    let appearance: WidgetAppearance
    let tint: Color

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(apps.top.enumerated()), id: \.element.id) { index, group in
                row(icon: .group(group.kind), name: group.displayName, detail: nil,
                    bytes: group.footprintBytes,
                    segmentColor: Palette.appSegment(at: index),
                    isLast: index == apps.top.count - 1 && apps.other == nil)
            }
            if let other = apps.other {
                row(icon: .other, name: "Other",
                    detail: other.appCount == 1 ? "1 app" : "\(other.appCount) apps",
                    bytes: other.footprintBytes, segmentColor: Palette.otherSegment, isLast: true)
            } else if apps.top.isEmpty {
                Text("No app memory reported")
                    .font(.rounded(12))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: Layout.rowHeight(appearance: appearance))
            }
        }
    }

    private func row(icon: AppRow.Icon, name: String, detail: String?, bytes: UInt64,
                     segmentColor: Color, isLast: Bool) -> some View {
        AppRow(icon: icon, name: name, detail: detail, bytes: bytes,
               fraction: apps.barFraction(for: bytes), tint: tint, segmentColor: segmentColor,
               style: appearance.chartStyle, isLast: isLast)
            .frame(height: Layout.rowHeight(appearance: appearance))
            .transition(.opacity)
    }
}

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
    let segmentColor: Color
    let style: WidgetChartStyle
    let isLast: Bool

    var body: some View {
        Group {
            switch style {
            case .ring:
                ringRow
            case .stacked:
                stackedRow
            case .ranked:
                rankedRow
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name, detail, byteLabel].compactMap { $0 }.joined(separator: ", "))
    }

    private var byteLabel: String { ByteFormatter.string(fromBytes: bytes) }

    private var barTint: Color {
        if case .other = icon { return .secondary }
        return tint
    }

    private var ringRow: some View {
        HStack(spacing: 10) {
            RowIcon(icon: icon)
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    nameLabel(size: 13)
                    Spacer(minLength: 8)
                    usageLabel(weight: .medium)
                        .foregroundStyle(.secondary)
                }
                CapsuleBar(fraction: fraction, tint: barTint)
            }
        }
    }

    private var stackedRow: some View {
        HStack(spacing: 8) {
            ChartSwatch(tint: segmentColor)
            nameLabel(size: 12)
            Spacer(minLength: 6)
            usageLabel(weight: .medium)
                .foregroundStyle(.secondary)
        }
    }

    private var rankedRow: some View {
        HStack(spacing: 8) {
            Text(byteLabel)
                .font(.rounded(12, .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 52, alignment: .leading)
            nameLabel(size: 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            CapsuleBar(fraction: fraction, tint: barTint)
                .frame(width: 60)
        }
        .frame(maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            if !isLast { CardRule(opacity: 0.06) }
        }
    }

    private func nameLabel(size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(name)
                .font(.rounded(size, .medium))
            if let detail {
                Text(detail)
                    .font(.rounded(10))
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .lineLimit(1)
    }

    private func usageLabel(weight: Font.Weight) -> some View {
        Text(byteLabel)
            .font(.rounded(12, weight))
            .monospacedDigit()
            .fixedSize()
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
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.07))
                if fraction > 0 {
                    Capsule()
                        .fill(tint.opacity(0.72))
                        // Keep a visible mark for the smallest nonzero footprints.
                        .frame(width: min(proxy.size.width, max(proxy.size.height, proxy.size.width * fraction)))
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct CardRule: View {
    var opacity: Double = 0.12

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(opacity))
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

// MARK: - Footer

/// Swap (only when in use), compressed and cached memory, small and secondary.
struct FooterStats: View {
    let summary: MemorySummary

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            if summary.showsSwap {
                stat("Swap", summary.swapUsed)
                statDivider
            }
            stat("Compressed", summary.compressed)
            statDivider
            stat("Cached", summary.cached)
        }
    }

    private var statDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(width: 1, height: 22)
            .accessibilityHidden(true)
    }

    private func stat(_ label: String, _ bytes: UInt64) -> some View {
        VStack(spacing: 1) {
            Text(ByteFormatter.string(fromBytes: bytes))
                .font(.rounded(12, .semibold))
                .monospacedDigit()
            Text(label)
                .font(.rounded(10.5, .medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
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
