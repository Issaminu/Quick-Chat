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

/// Covers the page when the panel cannot show its chat (ChatGPT changed its page, see safe mode
/// in `QuickChatPageStyle.script`). It has a button to report the change and a button to load
/// the page again. A drag on it moves the panel.
final class PageErrorView: PanelMaterialView {
    var onReport: (() -> Void)?
    var onRetry: (() -> Void)?
    let report = NSButton(title: "Report Issue", target: nil, action: nil)
    let retry = NSButton(title: "Try Again", target: nil, action: nil)
    let detail = NSTextField(wrappingLabelWithString: "")

    override init() {
        super.init()
        isHidden = true
        let icon = NSImageView(image: NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)!)
        icon.symbolConfiguration = .init(pointSize: 28, weight: .regular)
        icon.contentTintColor = .secondaryLabelColor
        let title = NSTextField(labelWithString: "Quick Chat can't show ChatGPT")
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        title.alignment = .center
        detail.font = .systemFont(ofSize: 13)
        detail.textColor = .secondaryLabelColor
        detail.alignment = .center
        report.target = self
        report.action = #selector(reportPressed)
        report.keyEquivalent = "\r"
        report.bezelStyle = .push
        retry.target = self
        retry.action = #selector(retryPressed)
        retry.bezelStyle = .push
        let buttons = NSStackView(views: [retry, report])
        buttons.spacing = 8
        let stack = NSStackView(views: [icon, title, detail, buttons])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.setCustomSpacing(18, after: detail)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 32),
            detail.widthAnchor.constraint(lessThanOrEqualToConstant: 320),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// `reason`: what the page style found (for example "composer" or "missing title bar").
    func show(reason: String) {
        detail.stringValue = "ChatGPT changed its page, and the panel can't show the chat (\(Self.describe(reason))). "
            + "Report it so that Quick Chat can be updated."
        isHidden = false
    }

    func hide() { isHidden = true }

    static func describe(_ reason: String) -> String {
        switch reason {
        case "composer": "the style hid the text field"
        case "messages": "the style hid the messages"
        default: reason
        }
    }

    @objc private func reportPressed() { onReport?() }
    @objc private func retryPressed() { onRetry?() }

    override var acceptsFirstResponder: Bool { true }
    /// Return reports the change (Esc goes on to the panel, which hides).
    override func keyDown(with event: NSEvent) {
        if [36, 76].contains(event.keyCode) { onReport?() } else { super.keyDown(with: event) }
    }
    override func mouseDown(with event: NSEvent) { (window as? QuickChatPanel)?.trackDrag() }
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
