#if os(macOS)
import AppKit

/// The widget itself provides the live preview for this native settings window.
@MainActor
final class AppearanceSettingsController: NSObject {
    private let window: AppearanceSettingsPanel
    private let chart = NSSegmentedControl()
    private let count = NSPopUpButton(frame: .zero, pullsDown: false)
    private let footer = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let onChange: (WidgetAppearance) -> Void

    private let chartStyles = WidgetChartStyle.allCases

    init(onChange: @escaping (WidgetAppearance) -> Void) {
        self.onChange = onChange
        window = AppearanceSettingsPanel(contentRect: NSRect(x: 0, y: 0, width: 548, height: 318),
                                         styleMask: [.titled, .closable, .nonactivatingPanel],
                                         backing: .buffered, defer: false)
        super.init()

        window.title = "RAMDeck Settings"
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.becomesKeyOnlyIfNeeded = false
        window.collectionBehavior = .moveToActiveSpace
        configureControls()
        configureContent()
        window.initialFirstResponder = chart
    }

    func show(appearance: WidgetAppearance, alongside widget: NSWindow) {
        chart.selectedSegment = chartStyles.firstIndex(of: appearance.chartStyle) ?? 0
        count.selectItem(withTitle: String(appearance.appCount))
        footer.state = appearance.showsFooterStats ? .on : .off
        if !window.isVisible { placeWindow(alongside: widget) }
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        if window.isVisible { window.close() }
    }

    private func configureControls() {
        chart.segmentCount = chartStyles.count
        chart.trackingMode = .selectOne
        chart.segmentStyle = .rounded
        chart.segmentDistribution = .fillEqually
        chart.setAccessibilityIdentifier("appearance-chart-style")
        chart.setAccessibilityLabel("Chart style")
        for (index, style) in chartStyles.enumerated() {
            let title: String
            switch style {
            case .ring: title = "Ring"
            case .stacked: title = "Stacked Bar"
            case .ranked: title = "Compact Ranked Bars"
            }
            chart.setLabel(title, forSegment: index)
            chart.setImage(chartImage(for: style), forSegment: index)
        }

        count.addItems(withTitles: WidgetAppearance.appCountRange.map { String($0) })
        count.setAccessibilityIdentifier("appearance-app-count")
        count.setAccessibilityLabel("Apps to show")

        footer.setAccessibilityIdentifier("appearance-footer-stats")
        footer.setAccessibilityLabel("Show footer stats")

        let controls: [NSControl] = [chart, count, footer]
        for control in controls {
            control.target = self
            control.action = #selector(appearanceChanged)
        }
    }

    @objc private func appearanceChanged() {
        guard chartStyles.indices.contains(chart.selectedSegment),
              let selectedCount = count.titleOfSelectedItem.flatMap({ Int($0) }) else { return }
        onChange(WidgetAppearance(chartStyle: chartStyles[chart.selectedSegment],
                                  appCount: selectedCount, showsFooterStats: footer.state == .on))
    }

    private func configureContent() {
        let content = NSView()
        window.contentView = content
        let heading = label("Appearance", size: 28, weight: .bold)
        let intro = label("Choose how memory appears on your desktop.", size: 13, color: .secondaryLabelColor)
        let chartLabel = label("Chart style", size: 13, weight: .semibold)
        let appRow = optionRow("Apps to show", detail: "Remaining apps are grouped under Other.", control: count)
        let footerRow = optionRow("Show footer stats", detail: "Swap, compressed, and cached memory.", control: footer)
        let chartDivider = NSBox()
        chartDivider.boxType = .separator
        let appsDivider = NSBox()
        appsDivider.boxType = .separator

        let stack = NSStackView(views: [heading, intro, chartLabel, chart, chartDivider, appRow, appsDivider, footerRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.setCustomSpacing(5, after: heading)
        stack.setCustomSpacing(23, after: intro)
        stack.setCustomSpacing(8, after: chartLabel)
        stack.setCustomSpacing(20, after: chart)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 26),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -26),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            count.widthAnchor.constraint(greaterThanOrEqualToConstant: 62),
            chart.widthAnchor.constraint(equalTo: stack.widthAnchor),
            chartDivider.widthAnchor.constraint(equalTo: stack.widthAnchor),
            chartDivider.heightAnchor.constraint(equalToConstant: 1),
            appsDivider.widthAnchor.constraint(equalTo: stack.widthAnchor),
            appsDivider.heightAnchor.constraint(equalToConstant: 1),
            appRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            footerRow.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
    }

    private func optionRow(_ title: String, detail: String, control: NSControl) -> NSView {
        let text = NSStackView(views: [label(title, size: 13, weight: .semibold),
                                       label(detail, size: 12, color: .secondaryLabelColor)])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 3
        control.setContentHuggingPriority(.required, for: .horizontal)

        let row = NSStackView(views: [text, control])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 16
        return row
    }

    private func label(_ title: String, size: CGFloat, weight: NSFont.Weight = .regular,
                       color: NSColor = .labelColor) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        return label
    }

    private func placeWindow(alongside widget: NSWindow) {
        guard let screen = widget.screen ?? NSScreen.main else {
            window.center()
            return
        }
        let visible = screen.visibleFrame.insetBy(dx: 8, dy: 8)
        let card = widget.frame.insetBy(dx: Layout.shadowMargin, dy: Layout.shadowMargin)
        let size = window.frame.size
        let left = card.minX - size.width - 16
        let right = card.maxX + 16
        let spaceOnLeft = card.minX - visible.minX
        let spaceOnRight = visible.maxX - card.maxX
        let adjacent = spaceOnLeft >= spaceOnRight ? left : right
        let x = max(visible.minX, min(adjacent, visible.maxX - size.width))
        let y = max(visible.minY, min(card.maxY - size.height, visible.maxY - size.height))
        window.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func chartImage(for style: WidgetChartStyle) -> NSImage {
        NSImage(size: NSSize(width: 22, height: 16), flipped: false) { bounds in
            let tint = NSColor.systemGreen
            switch style {
            case .ring:
                let center = NSPoint(x: bounds.midX, y: bounds.midY)
                let ring = NSBezierPath(ovalIn: NSRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12))
                ring.lineWidth = 2.5
                tint.withAlphaComponent(0.28).setStroke()
                ring.stroke()
                let arc = NSBezierPath()
                arc.appendArc(withCenter: center, radius: 6, startAngle: 90, endAngle: -144, clockwise: true)
                arc.lineWidth = ring.lineWidth
                arc.lineCapStyle = .round
                tint.setStroke()
                arc.stroke()
            case .stacked:
                let bar = NSBezierPath(roundedRect: NSRect(x: 1, y: 4, width: 20, height: 8), xRadius: 2, yRadius: 2)
                bar.addClip()
                tint.setFill()
                NSBezierPath(rect: NSRect(x: 1, y: 4, width: 7, height: 8)).fill()
                tint.withAlphaComponent(0.65).setFill()
                NSBezierPath(rect: NSRect(x: 8, y: 4, width: 6, height: 8)).fill()
                tint.withAlphaComponent(0.35).setFill()
                NSBezierPath(rect: NSRect(x: 14, y: 4, width: 7, height: 8)).fill()
            case .ranked:
                let widths: [CGFloat] = [19, 14, 9]
                for (index, width) in widths.enumerated() {
                    tint.withAlphaComponent(1 - CGFloat(index) * 0.2).setFill()
                    let bar = NSRect(x: 1, y: 12 - CGFloat(index) * 5, width: width, height: 3)
                    NSBezierPath(roundedRect: bar, xRadius: 1.5, yRadius: 1.5).fill()
                }
            }
            return true
        }
    }
}

private final class AppearanceSettingsPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}
#endif
