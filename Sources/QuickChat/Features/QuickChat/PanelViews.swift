import AppKit
import WebKit

/// The panel's web view. The panel does not activate the app, so it is often not the key window
/// when you click it. The first click then goes to the page, as in a key window, so a single
/// press on the title bar starts a drag and a single click works.
final class PanelWebView: WKWebView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The panel's native translucent material. ChatGPT's light colors are made for a white page,
/// so in the light theme a lighter material with a white tint keeps its gray text and icons
/// readable over any window behind the panel. The dark theme shows the material alone.
class PanelMaterialView: NSVisualEffectView {
    private let tint = NSView()
    var isLight = false {
        didSet {
            material = isLight ? .popover : .underWindowBackground
            tint.layer?.backgroundColor = isLight ? NSColor.white.withAlphaComponent(0.7).cgColor : nil
        }
    }

    init() {
        super.init(frame: .zero)
        material = .underWindowBackground
        blendingMode = .behindWindow
        state = .active
        tint.wantsLayer = true
        tint.frame = bounds
        tint.autoresizingMask = [.width, .height]
        addSubview(tint)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}

/// Covers the page with the panel's material and a spinner while a page loads. It stops when
/// the page is ready, or after 15 seconds. A drag on it moves the panel.
final class LoadingView: PanelMaterialView {
    private let spinner = NSProgressIndicator()
    private var timeout: Task<Void, Never>?

    override init() {
        super.init()
        isHidden = true
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(spinner)
        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    var isLoading: Bool { !isHidden }

    func start() {
        alphaValue = 1
        isHidden = false
        spinner.startAnimation(nil)
        timeout?.cancel()
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            if !Task.isCancelled { self?.stop() }
        }
    }

    func stop() {
        timeout?.cancel()
        timeout = nil
        guard isLoading else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.15
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.alphaValue == 0 else { return }
                self.isHidden = true
                self.spinner.stopAnimation(nil)
            }
        })
    }

    override func mouseDown(with event: NSEvent) { (window as? QuickChatPanel)?.trackDrag() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A small notice at the top of the page while the page style is off (safe mode): ChatGPT changed
/// its page, and the style hid the composer or the messages. The page shows without the style
/// and stays usable. The notice has a button to report the change, and a button to close it.
final class PageChangeNotice: NSVisualEffectView {
    var onReport: (() -> Void)?
    let report = NSButton(title: "Report", target: nil, action: nil)
    let dismiss = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close Notice")!
                               .withSymbolConfiguration(.init(pointSize: 11, weight: .medium))!,
                           target: nil, action: nil)
    let text = NSTextField(wrappingLabelWithString: "")

    init() {
        super.init(frame: .zero)
        material = .menu
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.separatorColor.cgColor
        isHidden = true
        setAccessibilityRole(.group)
        setAccessibilityLabel("ChatGPT changed its page")
        let icon = NSImageView(image: NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)!)
        icon.symbolConfiguration = .init(pointSize: 13, weight: .regular)
        icon.contentTintColor = .secondaryLabelColor
        icon.setContentHuggingPriority(.required, for: .horizontal)
        text.font = .systemFont(ofSize: 12)
        text.textColor = .secondaryLabelColor
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        report.target = self
        report.action = #selector(reportPressed)
        report.bezelStyle = .push
        report.controlSize = .small
        report.setContentHuggingPriority(.required, for: .horizontal)
        dismiss.target = self
        dismiss.action = #selector(dismissPressed)
        dismiss.isBordered = false
        dismiss.contentTintColor = .secondaryLabelColor
        dismiss.toolTip = "Close Notice"
        dismiss.setContentHuggingPriority(.required, for: .horizontal)
        let stack = NSStackView(views: [icon, text, report, dismiss])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = NSColor.separatorColor.cgColor
        }
    }

    /// `reason`: what the page style found ("composer" or "messages").
    func show(reason: String) {
        text.stringValue = "ChatGPT changed its page, and the style \(Self.describe(reason)). "
            + "Quick Chat shows the page without its style."
        isHidden = false
    }

    func hide() { isHidden = true }

    static func describe(_ reason: String) -> String {
        switch reason {
        case "composer": "hid the text field"
        case "messages": "hid the messages"
        default: "found a problem (\(reason))"
        }
    }

    @objc private func reportPressed() { onReport?() }
    @objc private func dismissPressed() { hide() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The panel's material over the page while the panel changes its size. It takes no clicks.
final class ResizeCover: PanelMaterialView {
    override init() {
        super.init()
        alphaValue = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Reports when the pointer enters or leaves the panel.
final class PointerWatcher: NSObject {
    private let onChange: (Bool) -> Void

    init(onChange: @escaping (Bool) -> Void) { self.onChange = onChange }

    // The names that a tracking area calls on its owner.
    @objc(mouseEntered:) func mouseEntered(with event: NSEvent) { onChange(true) }
    @objc(mouseExited:) func mouseExited(with event: NSEvent) { onChange(false) }
}
