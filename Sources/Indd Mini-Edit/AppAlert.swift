//
//  AppAlert.swift
//  Indd Mini-Edit
//
//  左揃えの自前アラート（浮紙の UkigamiAlert から、単純アラートの部分だけを移植。寸法と見た目は同じ）。
//  NSAlert は本文が中央揃えになり、配置も OS が切り替えるので使わない（HANDOFF §5）。
//

import AppKit

@MainActor
enum AppAlert {

    enum Style {
        case warning   // 黄色の三角
        case info      // 青の「i」
    }

    private static let width: CGFloat = 448
    private static let padTop: CGFloat = 24
    private static let padBottom: CGFloat = 20
    private static let padSide: CGFloat = 24
    private static let iconColumn: CGFloat = 40
    private static let iconTextGap: CGFloat = 18
    private static let titleBodyGap: CGFloat = 8
    private static let buttonsTopGap: CGFloat = 20
    private static let buttonGap: CGFloat = 10
    /// ボタンの見た目の最小幅（frame は alignmentRectInsets のぶん大きい）。
    private static let minButtonWidth: CGFloat = 78

    /// アプリモーダルで表示し、押されたボタンの番号（0始まり）を返す。
    /// `buttons[0]` が return で押せる右端のボタン。Esc は末尾のボタン。
    static func run(title: String, message: String, buttons: [String], style: Style) -> Int {
        let panel = makePanel(title: title, message: message, buttons: buttons, style: style)
        panel.center()
        let response = NSApp.runModal(for: panel)
        panel.orderOut(nil)
        return response.rawValue
    }

    private static func makePanel(title: String, message: String, buttons: [String], style: Style) -> NSPanel {
        let textX = padSide + iconColumn + iconTextGap
        let textWidth = width - textX - padSide
        let titleLabel = makeLabel(title, font: .boldSystemFont(ofSize: 14), width: textWidth, selectable: false)
        let bodyLabel = makeLabel(message, font: .systemFont(ofSize: 13), width: textWidth, selectable: true)
        let textHeight = titleLabel.frame.height + titleBodyGap + bodyLabel.frame.height

        let buttonViews = buttons.enumerated().map { index, name in
            let button = NSButton(title: name, target: nil, action: #selector(AlertPanel.buttonClicked(_:)))
            button.bezelStyle = .rounded
            button.tag = index
            if index == 0 { button.keyEquivalent = "\r" }
            var size = button.fittingSize
            let insets = button.alignmentRectInsets
            size.width = max(size.width, minButtonWidth + insets.left + insets.right)
            button.setFrameSize(size)
            return button
        }
        // 余白と間隔は、ボタンの見た目の端で測る。
        let insets = buttonViews.first?.alignmentRectInsets ?? NSEdgeInsets()
        let buttonHeight = (buttonViews.map(\.frame.height).max() ?? 0) - insets.top - insets.bottom
        let height = padTop + max(iconColumn, textHeight) + buttonsTopGap + buttonHeight + padBottom

        let panel = AlertPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                               styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        panel.title = title   // 表示はしない（VoiceOver 用）
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        // 入力バー（.floating・全操作スペース）より手前に出し、InDesign をクリックしても隠れないようにする。
        panel.level = .modalPanel
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.escapeIndex = buttons.count - 1
        guard let content = panel.contentView else { return panel }

        content.addSubview(makeIcon(style, columnTop: height - padTop))
        titleLabel.setFrameOrigin(NSPoint(x: textX, y: height - padTop - titleLabel.frame.height))
        content.addSubview(titleLabel)
        bodyLabel.setFrameOrigin(NSPoint(x: textX, y: height - padTop - textHeight))
        content.addSubview(bodyLabel)

        var right = width - padSide
        for button in buttonViews {
            button.target = panel
            let x = right + insets.right - button.frame.width
            button.setFrameOrigin(NSPoint(x: x, y: padBottom - insets.bottom))
            content.addSubview(button)
            right = x + insets.left - buttonGap
        }
        return panel
    }

    /// 列幅より少し大きく、上へはみ出して描く（浮紙で確定した寸法。「i」は三角より重く見えるので小さくする）。
    private static func makeIcon(_ style: Style, columnTop: CGFloat) -> NSView {
        let name: String, colors: [NSColor], size: CGFloat
        switch style {
        case .warning: (name, colors, size) = ("exclamationmark.triangle.fill", [.black, .systemYellow], 52)
        case .info: (name, colors, size) = ("info.circle.fill", [.white, .systemBlue], 46)
        }
        let config = NSImage.SymbolConfiguration(pointSize: 28, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: colors))
        let view = NSImageView()
        view.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
        view.imageScaling = .scaleProportionallyUpOrDown
        let inset = (52 - size) / 2
        view.frame = NSRect(x: padSide + inset, y: columnTop - 52 + 11 + inset, width: size, height: size)
        return view
    }

    private static func makeLabel(_ text: String, font: NSFont, width: CGFloat, selectable: Bool) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.isSelectable = selectable
        label.alignment = .left
        label.font = font
        label.textColor = .labelColor
        label.preferredMaxLayoutWidth = width
        label.setFrameSize(NSSize(width: width, height: label.fittingSize.height))
        return label
    }

    private final class AlertPanel: NSPanel {
        var escapeIndex = 0

        @objc func buttonClicked(_ sender: NSButton) { finish(sender.tag) }
        override func cancelOperation(_ sender: Any?) { finish(escapeIndex) }

        private func finish(_ index: Int) {
            NSApp.stopModal(withCode: NSApplication.ModalResponse(rawValue: index))
        }
    }
}
