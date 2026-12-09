#if os(macOS)
import RAMCore
import SwiftUI

struct StackedMemoryChart: View {
    let summary: MemorySummary
    let apps: RankedApps

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 8) {
                MemoryHeadline(available: summary.available, caption: "available")
                Spacer(minLength: 0)
                Text(summary.usedMemoryText)
                    .font(.rounded(11, .medium))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.bottom, 10)

            compositionBar
            scale
                .padding(.top, 4)
                .padding(.bottom, 7)
            legend
        }
    }

    private var compositionBar: some View {
        let segments = MemoryComposition(summary: summary, apps: apps).segments
        let description = segments.map { segment in
            "\(segmentName(segment.kind)), \(ByteFormatter.string(fromBytes: segment.bytes))"
        }.joined(separator: ". ")

        return GeometryReader { geometry in
            HStack(spacing: 0) {
                ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                    let width = geometry.size.width * segment.fraction
                    Rectangle()
                        .fill(segmentColor(segment.kind))
                        .frame(width: width)
                        .overlay(alignment: .leading) {
                            if index > 0 {
                                Rectangle()
                                    .fill(.black.opacity(0.23))
                                    .frame(width: min(width, 1))
                            }
                        }
                        .help("\(segmentName(segment.kind)) · \(ByteFormatter.string(fromBytes: segment.bytes))")
                }
            }
        }
        .frame(height: 18)
        .background(Color.primary.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Estimated memory composition")
        .accessibilityValue(description)
        .accessibilityHint("App footprints can overlap.")
    }

    private var scale: some View {
        HStack(spacing: 0) {
            scaleTick("0", alignment: .leading)
            scaleTick(gigabyteNumber(summary.total / 2), alignment: .center)
            scaleTick("\(gigabyteNumber(summary.total)) GB", alignment: .trailing)
        }
        .accessibilityHidden(true)
    }

    private func scaleTick(_ text: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Rectangle()
                .fill(Color.primary.opacity(0.24))
                .frame(width: 1, height: 4)
            Text(text)
                .font(.rounded(10))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 12) {
                legendItem("Shown apps", tint: Palette.appSegment(at: 0))
                legendItem("Other apps", tint: Palette.otherSegment)
            }
            HStack(spacing: 12) {
                legendItem("System & unassigned", tint: Palette.systemSegment)
                legendItem("Available", tint: Palette.availableSegment)
            }
        }
        .help("Estimated composition. App footprints can overlap.")
        .accessibilityHidden(true)
    }

    private func legendItem(_ label: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            ChartSwatch(tint: tint)
            Text(label)
                .font(.rounded(10))
                .foregroundStyle(.secondary)
        }
        .fixedSize()
    }

    private func segmentColor(_ kind: MemorySegment.Kind) -> Color {
        switch kind {
        case .app(let group):
            return Palette.appSegment(at: apps.top.firstIndex { $0.id == group.id } ?? 0)
        case .other: return Palette.otherSegment
        case .systemAndUnassigned: return Palette.systemSegment
        case .available: return Palette.availableSegment
        }
    }

    private func segmentName(_ kind: MemorySegment.Kind) -> String {
        switch kind {
        case .app(let group): return group.displayName
        case .other: return "Other apps"
        case .systemAndUnassigned: return "System and unassigned"
        case .available: return "Available"
        }
    }
}

struct RankedMemoryChart: View {
    let summary: MemorySummary
    let pressure: PressureLevel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 8) {
                MemoryHeadline(available: summary.available, caption: "available")
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(summary.usedMemoryText)
                        .font(.rounded(11, .medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    PressureIndicator(pressure: pressure)
                }
            }
            CapsuleBar(fraction: summary.usedFraction, tint: Palette.color(for: pressure.colorRole), height: 4)
        }
    }
}

private struct MemoryHeadline: View {
    let available: UInt64
    let caption: String

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(gigabyteNumber(available))
                    .font(.rounded(30, .semibold))
                    .monospacedDigit()
                Text("GB")
                    .font(.rounded(17, .semibold))
            }
            Text(caption)
                .font(.rounded(11, .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

struct PressureIndicator: View {
    let pressure: PressureLevel

    private var title: String {
        switch pressure {
        case .normal: return "Normal pressure"
        case .warning: return "Elevated pressure"
        case .critical: return "High pressure"
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(Palette.color(for: pressure.colorRole))
                .frame(width: 5, height: 5)
            Text(title)
                .font(.rounded(10, .medium))
                .foregroundStyle(.secondary)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(pressure.accessibilityLabel)
    }
}

struct ChartSwatch: View {
    let tint: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(tint)
            .frame(width: 8, height: 8)
            .accessibilityHidden(true)
    }
}

extension MemorySummary {
    var usedMemoryText: String {
        "\(gigabyteNumber(used)) of \(gigabyteNumber(total)) GB used"
    }
}

private func gigabyteNumber(_ bytes: UInt64) -> String {
    let value = ByteFormatter.gigabytes(fromBytes: bytes).dropLast(3)
    return value.hasSuffix(".0") ? String(value.dropLast(2)) : String(value)
}
#endif
