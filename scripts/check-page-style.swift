// Run from the repository root:
// swiftc -swift-version 6 Sources/QuickChat/Features/QuickChat/QuickChatPageStyle.swift Sources/QuickChat/Features/QuickChat/PageHooks.swift scripts/PageVisualCheck.swift scripts/check-page-style.swift -o /tmp/quickchat-page-style-check
// /tmp/quickchat-page-style-check
//
// Checks the page style against a small page that has the same hooks as chatgpt.com: the
// empty chat first, then the conversation layout that the page switches to (without loading)
// after the first message. It also checks that PageHooks names every hook of the style, and
// that safe mode starts when the style hides the composer or the messages, and only then.
// scripts/check-page-hooks.swift checks the real page every day.
import AppKit
import WebKit

/// Keeps the parts that each page reports as gone (the page script's "missingParts" message).
@MainActor
final class PageMessageLog: NSObject, WKScriptMessageHandler {
    var missingParts: [ObjectIdentifier: [String]] = [:]

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], body["type"] as? String == "missingParts",
              let page = message.webView else { return }
        missingParts[ObjectIdentifier(page)] = body["parts"] as? [String] ?? []
    }
}

@main
@MainActor
enum PageStyleCheck {
    static func main() {
        // The scroll bars that macOS shows with a mouse connected: the thin scroll bar must
        // replace them too.
        UserDefaults.standard.setVolatileDomain(
            UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain).merging(["AppleShowScrollBars": "Always"]) { a, _ in a },
            forName: UserDefaults.argumentDomain)
        NSApplication.shared.setActivationPolicy(.accessory)
        Task {
            do { try await check() }
            catch { print("FAIL: \(error)"); exit(1) }
        }
        NSApplication.shared.run()
    }

    static let fixture = """
        <!doctype html><html data-theme="dark" style="color-scheme:dark; --font-ui-size:16px; --text-base:16px; --text-sm:14px; --text-page-body:15px; --page-font-scale:1.0714"><head><style>
        :root { --color-surface:#0e0e0e; --thread-composer-bottom-inset:24px; }
        * { box-sizing:border-box; } html, body { margin:0; height:100%; background:#0e0e0e; color:#fff; }
        .bg-surface { background-color:var(--color-surface); }
        main { position:relative; height:100vh; display:flex; flex-direction:column; background:#0e0e0e; }
        header { position:fixed; inset:0 0 auto 0; height:52px; display:flex; z-index:30; pointer-events:none; }
        header button { width:36px; height:36px; pointer-events:auto; }
        [data-app-shell-header-slot="start"] > div > div { display:flex; gap:8px; padding:8px; }
        [data-app-shell-main-titlebar] { flex:1; display:flex; justify-content:flex-end; padding:8px; }
        .root { --composer-layout-surface-background:#212121; --composer-layout-surface-shadow:inset 0 0 1px #fff3;
                --composer-border-radius:28px; --color-background-composer-primary:#2c67c5; --color-text-composer-primary:#fff; }
        [data-composer-body] { position:relative; height:88px; background-color:var(--composer-layout-surface-background);
                               box-shadow:var(--composer-layout-surface-shadow); border-radius:var(--composer-border-radius); }
        .send { position:absolute; right:8px; bottom:8px; width:36px; height:36px; border-radius:50%;
                background-color:var(--color-background-composer-primary); color:var(--color-text-composer-primary); }
        [role="main"] { flex:1; display:flex; flex-direction:column; padding:76px 16px 24px; }
        #page { flex:1; min-height:0; display:flex; flex-direction:column; }
        #hero { flex:1; } .contents { display:contents; }
        #thread { position:relative; flex:1; min-height:0; }
        [data-app-action-timeline-scroll] { --thread-content-top-inset:32px; height:100%; overflow-y:auto; padding-top:32px; display:flex; flex-direction:column; }
        .content { min-height:100%; flex-shrink:0; display:flex; flex-direction:column; }
        .content p { height:40px; margin:0; }
        .spacer { position:sticky; bottom:0; flex-shrink:0; height:calc(var(--thread-scroll-padding-bottom) - 1rem); }
        .footer { position:absolute; inset:auto 0 0 0; }
        .footer::before { content:""; position:absolute; inset:0; background-image:linear-gradient(transparent, #0e0e0e); }
        .footer::after { content:""; position:absolute; inset:auto 0 0 0; height:24px; background-color:#0e0e0e; }
        [data-thread-scroll-footer]::after { content:""; display:block; height:var(--thread-composer-bottom-inset); }
        [data-thread-scroll-footer] > [aria-hidden] { position:absolute; inset:0; }
        [data-pip-obstacle] { position:relative; padding:0 16px; }
        /* Like ChatGPT's phone composer: at least 2 lines, and padding around the text. */
        :root { --spacing:4px; --min-height-composer:26px; }
        form[data-chatgpt-composer] { --min-rows-composer-home:2; --padding-composer-input:15px 18px 16px; --padding-composer-stacked-input-block:15px 16px; }
        .home-input { padding:var(--padding-composer-input); min-height:calc(26px * var(--min-rows-composer-home)); }
        .stacked-input { padding-block:var(--padding-composer-stacked-input-block); }
        .stacked-input > div { --composer-editor-min-height:52px; min-height:var(--composer-editor-min-height); }
        .thread-composer-column { display:contents; }
        .thread-composer-column:has([data-composer-match-home-size]) { display:grid; grid-template-columns:auto minmax(0,1fr) auto; }
        .thread-composer-column:has([data-composer-match-home-size])::before,
        .thread-composer-column:has([data-composer-match-home-size])::after { content:""; width:24px; overflow:hidden; }
        #scroll-down { position:absolute; left:50%; bottom:100%; width:32px; height:32px; }
        .disclaimer { visibility:var(--thread-composer-disclaimer-visibility, inherit); }
        [role="menu"] { position:fixed; top:200px; left:100px; width:100px; height:40px; }
        .fade-host { --app-shell-content-fade:linear-gradient(to bottom, currentColor 24%, transparent); --app-shell-content-fade-height:80px; }
        .content-fade { position:absolute; inset:0 0 auto 0; z-index:20; pointer-events:none; color:#0e0e0e;
                        height:var(--app-shell-content-fade-height, 16px); background-image:var(--app-shell-content-fade, linear-gradient(to bottom, currentColor, transparent)); }
        </style></head><body><div data-app-shell-active-page="true"><main data-app-shell-main-surface class="fade-host">
        <div aria-hidden="true" class="content-fade"></div>
        <header data-app-shell-titlebar>
          <div data-app-shell-header-slot="start"><div><div>
            <div class="bg-surface"><div><button id="sidebar-button" aria-controls="sidebar">S</button></div></div>
            <div class="bg-surface"><div><button id="header-new-chat">N</button></div></div>
          </div></div></div>
          <div data-app-shell-main-titlebar><span id="title">Title</span><button id="temporary">T</button></div>
        </header>
        <div id="page"></div>
        </main></div><div role="menu" class="bg-surface">Menu</div>
        <div><div id="ask-toolbar" style="position:fixed; top:100px; transform:translateX(0%) translateY(-100%)"><div role="presentation"><button>Ask</button><div aria-hidden="true"></div></div></div></div>
        <div data-floating-chat-annotation-layer><div style="position:absolute; top:100px"><div id="selection-toolbar" role="presentation" data-overlay-owner="o1" class="pointer-events-auto flex w-fit max-w-full overflow-hidden rounded-lg border shadow-lg"><button>Ask ChatGPT</button><div aria-hidden="true"></div></div></div></div>
        <div data-overlay-owner="o2" data-slot="popover-content" role="dialog" id="popover" class="pointer-events-auto w-fit overflow-hidden"><div role="presentation"><button>Option</button></div></div>
        <div data-radix-popper-content-wrapper id="format-toolbar"><div role="dialog"><div role="presentation"><button aria-label="Link">L</button></div></div></div>
        <div data-radix-popper-content-wrapper id="model-menu"><div role="menu"><div role="group">Model</div></div></div>
        <template id="home"><div role="main">
          <div id="hero"><h1 id="greeting">Any greeting</h1><p>Any description</p></div>
          <div id="composer-block"><div data-home-feed-composer class="contents">
            <form data-chatgpt-composer data-composer-placement="home"><div class="root"><div data-composer-body>
              <div class="home-input"></div><div class="stacked-input"><div></div></div><div data-rich-text-layout style="max-height:40px; overflow-y:auto"><div contenteditable="true"></div></div><div data-composer-expansion-control><button class="expand" data-composer-expand-toggle>E</button></div><button class="send">↑</button></div></div></form>
          </div><div id="notice">Any notice</div></div>
        </div></template>
        <template id="conversation"><div id="thread">
          <div data-app-action-timeline-scroll>
            <div class="content"><div id="code" style="overflow-y:auto; height:40px"><div style="height:200px">code</div></div><div id="messages"></div>
              <div><div class="disclaimer" id="disclaimer" data-markdown-copy="exclude">Any disclaimer</div></div><div class="spacer" aria-hidden="true"></div></div>
            <div class="footer"><div data-thread-scroll-footer>
              <div aria-hidden="true" class="bg-surface"></div>
              <div data-pip-obstacle="thread-footer-leading"><button id="scroll-down" class="bg-surface">↓</button></div>
              <div class="thread-composer-column"><div data-pip-obstacle="thread-footer" data-thread-composer-backdrop="true">
                <form data-chatgpt-composer data-composer-placement="thread" data-composer-match-home-size><div class="root"><div data-composer-body>
                  <div class="home-input"></div><div class="stacked-input"><div></div></div><div data-rich-text-layout style="max-height:40px; overflow-y:auto"><div contenteditable="true"></div></div><div data-composer-expansion-control><button class="expand" data-composer-expand-toggle>E</button></div><button class="send">↑</button></div></div></form></div></div>
            </div></div>
          </div>
        </div></template>
        <script>
        // Like ChatGPT: render a page from a template and track the composer area's height.
        window.show = (name, messages = 40) => {
            document.querySelector('#page').replaceChildren(document.querySelector('#' + name).content.cloneNode(true));
            const scroller = document.querySelector('[data-app-action-timeline-scroll]');
            if (!scroller) return;
            document.querySelector('#messages').innerHTML = '<p>Message</p>'.repeat(messages);
            const footer = document.querySelector('[data-thread-scroll-footer]');
            new ResizeObserver(() => scroller.style.setProperty('--thread-scroll-padding-bottom', footer.offsetHeight + 16 + 'px')).observe(footer);
        };
        show('home');
        </script></body></html>
        """

    static let checks = """
        (() => {
            const $ = selector => document.querySelector(selector);
            const style = selector => getComputedStyle($(selector));
            const alpha = color => {
                const context = document.createElement('canvas').getContext('2d');
                context.fillStyle = color;
                context.fillRect(0, 0, 1, 1);
                return context.getImageData(0, 0, 1, 1).data[3];
            };
            const shown = element => element.checkVisibility({ visibilityProperty: true, opacityProperty: true });
            const composer = [...document.querySelectorAll('[data-composer-body]')].find(shown);
            const rect = composer.getBoundingClientRect();
            const send = composer.querySelector('.send');
            const result = {
                'page surfaces are transparent': ['html', 'body', 'main'].every(s => alpha(style(s).backgroundColor) === 0),
                'page sidebar button is not drawn and sits under the panel one': !shown($('#sidebar-button')) && $('#sidebar-button').getBoundingClientRect().x === 8,
                'text uses the system font smoothing': getComputedStyle(composer).webkitFontSmoothing === 'auto',
                'scrolling does not stretch at the ends': getComputedStyle(document.documentElement).overscrollBehaviorY === 'none',
                'header has no other page buttons': !shown($('#header-new-chat')) && !shown($('#temporary')) && !shown($('#title')),
                'header buttons have no fill': alpha(getComputedStyle($('#sidebar-button').closest('.bg-surface')).backgroundColor) === 0,
                'composer is translucent': alpha(getComputedStyle(composer).backgroundColor) > 0 && alpha(getComputedStyle(composer).backgroundColor) < 40,
                'composer has one 1-point border': getComputedStyle(composer).boxShadow.includes('inset') && getComputedStyle(composer).borderTopWidth === '0px',
                'composer corners are concentric with the window': getComputedStyle(composer).borderTopLeftRadius === '12px',
                'composer insets are 8 points': rect.left === 8 && innerWidth - rect.right === 8 && innerHeight - rect.bottom === 8,
                'primary button is white with a black icon': getComputedStyle(send).backgroundColor === 'rgb(255, 255, 255)' && getComputedStyle(send).color === 'rgb(0, 0, 0)',
                'menus keep their fill': alpha(style('[role="menu"]').backgroundColor) === 255,
                'composer has no Expand control of its own': !shown(composer.querySelector('[data-composer-expand-toggle]')),
                'composer has 1 line, 14 points above the text and 6 below': (() => { const home = getComputedStyle(composer.querySelector('.home-input')), stacked = getComputedStyle(composer.querySelector('.stacked-input')), editor = getComputedStyle(composer.querySelector('.stacked-input > div'));
                    return home.minHeight === '26px' && home.paddingTop === '14px' && home.paddingBottom === '6px' && home.paddingLeft === '18px' && stacked.paddingTop === '14px' && stacked.paddingBottom === '6px' && editor.minHeight === '26px'; })(),
                'composer text does not stretch at its ends': getComputedStyle(composer.querySelector('[data-rich-text-layout]')).overscrollBehaviorY === 'none',
                'selection toolbars are hidden, menus are not': !shown($('#ask-toolbar')) && !shown($('#selection-toolbar')) && !shown($('#format-toolbar')) && shown($('#model-menu')) && shown($('#popover'))
            };
            if ($('#hero')) {
                result['greeting and notices are hidden'] = !shown($('#hero')) && !shown($('#greeting')) && !shown($('#notice'));
            } else {
                const scroller = $('[data-app-action-timeline-scroll]');
                const content = scroller.firstElementChild;
                result['messages end at the composer top'] = Math.abs(scroller.getBoundingClientRect().bottom - rect.top) < 1;
                result['messages fade above the composer'] = getComputedStyle(content).maskImage.includes('gradient');
                result['a code block passes the scroll on at its ends'] = getComputedStyle($('#code')).overscrollBehaviorY === 'auto';
                const select = e => getComputedStyle(e).webkitUserSelect || getComputedStyle(e).userSelect;
                result['only message text, the composer and fields can be selected'] = select(document.body) === 'none' &&
                    select($('#messages p')) === 'text' && select($('#scroll-down')) === 'none' &&
                    select(composer.querySelector('[contenteditable="true"]')) === 'text' && select($('#sidebar-button')) === 'none';
                result['message list has a thin scroll bar while it can scroll'] =
                    scroller.offsetWidth - scroller.clientWidth === (scroller.scrollHeight > scroller.clientHeight ? 10 : 0);
                result['scroll-to-bottom button keeps its fill'] = alpha(style('#scroll-down').backgroundColor) === 255;
                if (scroller.scrollHeight <= scroller.clientHeight) {
                    result['mask starts at the top of the visible area'] = getComputedStyle(content).maskPosition.endsWith('-32px');
                }
                const value = (e, name) => getComputedStyle(e).getPropertyValue(name).trim();
                result['message text is 14 points'] = value(content, '--font-text-md-size') === '14px';
                result['message headings are 14/16 of the page sizes'] = value(content, '--font-heading-md-size') === '14px' && value(content, '--font-heading-2xl-size') === '21px';
                result['your messages are 14 points'] = getComputedStyle(content).fontSize === '14px';
                result['the interface text is 14 points'] = value(document.documentElement, '--font-ui-size') === '14px' &&
                    value(document.documentElement, '--text-base') === '14px' && value(document.documentElement, '--text-sm') === '12px' && value(document.documentElement, '--text-page-body') === '14px';
                result['disclaimer is hidden and takes no space'] = $('#disclaimer').getClientRects().length === 0;
                result['opaque composer backdrop is hidden'] = !shown($('[data-thread-scroll-footer] > [aria-hidden]'));
                result['the fade under the title bar draws nothing'] = getComputedStyle($('.content-fade')).backgroundImage === 'none';
                result['the footer draws no backdrop'] = ['::before', '::after'].every(p => { const s = getComputedStyle($('.footer'), p); return alpha(s.backgroundColor) === 0 && s.backgroundImage === 'none'; });
            }
            return result;
        })();
        """

    static func check() async throws {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let messageLog = PageMessageLog()
        configuration.userContentController.add(messageLog, name: "quickChat")
        configuration.userContentController.addUserScript(WKUserScript(
            source: QuickChatPageStyle.script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 440, height: 540), configuration: configuration)
        PageVisualCheck.prepare(web)
        let window = NSWindow(contentRect: web.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = web
        window.orderFront(nil)
        web.loadHTMLString(fixture, baseURL: URL(string: "https://chatgpt.com/"))
        var ready = false
        for _ in 0..<200 where !ready {
            ready = (try? await web.evaluateJavaScript("document.readyState === 'complete' && document.adoptedStyleSheets.some(s => [...s.cssRules].some(r => r.name === '--quick-chat-title-bar-shown'))")) as? Bool == true
            try await Task.sleep(for: .milliseconds(25))
        }
        guard ready else { print("FAIL: fixture did not load"); exit(1) }
        var failures = 0
        let states = ["empty chat": "", "conversation (after the first message)": "show('conversation')",
                      "short conversation (it cannot scroll)": "show('conversation', 1)"]
        for state in ["empty chat", "conversation (after the first message)", "short conversation (it cannot scroll)"] {
            if !states[state]!.isEmpty {
                _ = try await web.evaluateJavaScript(states[state]!)
                try await Task.sleep(for: .milliseconds(200))
            }
            let result = try await web.evaluateJavaScript(checks) as! [String: Bool]
            for name in result.keys.sorted() {
                print("\(result[name]! ? "PASS" : "FAIL") \(state): \(name)")
                if !result[name]! { failures += 1 }
            }
        }
        // The screen checks of the daily page check (scripts/PageVisualCheck.swift): the styled page
        // draws nothing in the panel's empty areas, and a new title bar button and a band behind
        // the composer are found, with the elements that draw them.
        // The test page's own menus stay out of these checks. Like ChatGPT, the messages start
        // below the title bar.
        let screenState = """
            document.head.insertAdjacentHTML('beforeend', '<style id="screen-test">[role="menu"], [data-radix-popper-content-wrapper], #ask-toolbar, #popover { display:none !important; } [data-app-action-timeline-scroll] { --thread-content-top-inset:52px; padding-top:52px; }</style>');
            """
        for (state, script) in [("empty chat", "show('home')"), ("conversation", "show('conversation')")] {
            _ = try await web.evaluateJavaScript(script + ";" + screenState)
            try await Task.sleep(for: .milliseconds(300))
            let findings = await PageVisualCheck.check(web, prefix: "check", folder: nil).findings
            let pass = findings.isEmpty
            print("\(pass ? "PASS" : "FAIL") screen: the \(state) draws nothing in the empty areas\(pass ? "" : " (\(findings.map { "\($0.area.id): \($0.drawnPixels) pixels, \($0.painters)" }))")")
            if !pass { failures += 1 }
        }
        _ = try await web.evaluateJavaScript("""
            document.body.insertAdjacentHTML('beforeend', '<div id="new-title-button" style="position:fixed; top:10px; left:120px; width:30px; height:30px; background:#888"></div>');
            document.querySelector('.footer').insertAdjacentHTML('beforeend', '<div id="band" style="position:absolute; inset:auto 0 0 0; height:60px; background:#0e0e0e; z-index:-1"></div>');
            """)
        try await Task.sleep(for: .milliseconds(300))
        let findings = await PageVisualCheck.check(web, prefix: "check", folder: nil).findings
        let found = Dictionary(findings.map { ($0.area.id, $0.painters.joined(separator: "\n")) }, uniquingKeysWith: { a, _ in a })
        for (area, element) in [("title-bar", "new-title-button"), ("below-composer", "band")] {
            let pass = found[area]?.contains(element) == true
            print("\(pass ? "PASS" : "FAIL") screen: finds what draws in the area \(area) (\(element))\(pass ? "" : " (\(found))")")
            if !pass { failures += 1 }
        }
        _ = try await web.evaluateJavaScript("document.querySelectorAll('#new-title-button, #band, #screen-test').forEach(e => e.remove())")

        // The mask covers the visible part of the message list in each of these cases.
        _ = try await web.evaluateJavaScript("show('conversation')")
        try await Task.sleep(for: .milliseconds(200))
        let maskCases = try await web.callAsyncJavaScript("""
            const frames = () => new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)));
            const scroller = document.querySelector('[data-app-action-timeline-scroll]');
            const aligned = () => {
                const content = scroller.firstElementChild, style = getComputedStyle(content);
                const y = parseFloat(style.maskPosition.split(' ')[1]), height = parseFloat(style.maskSize.split(' ')[1]);
                const top = scroller.getBoundingClientRect().top + scroller.clientTop - content.getBoundingClientRect().top;
                return Math.abs(y - top) < 1 && Math.abs(height - scroller.clientHeight) < 1;
            };
            const result = {};
            scroller.scrollTop = (scroller.scrollHeight - scroller.clientHeight) / 2; await frames();
            result['after a scroll'] = scroller.scrollTop > 0 && aligned();
            const extra = document.createElement('p'); extra.style.height = '600px';
            scroller.firstElementChild.prepend(extra); await frames();
            result['after the content grows with no scroll'] = aligned();
            scroller.firstElementChild.replaceWith(scroller.firstElementChild.cloneNode(true)); await frames();
            result['after the page renders the list again'] = aligned();
            scroller.firstElementChild.style.cssText = ''; await frames();
            result['after the page changes the inline style of the list'] = aligned();
            scroller.firstElementChild.querySelector('p').remove(); scroller.scrollTop = 0; await frames();
            return result;
            """, arguments: [:], in: nil, contentWorld: .page) as! [String: Bool]
        for name in maskCases.keys.sorted() {
            print("\(maskCases[name]! ? "PASS" : "FAIL") the mask covers the visible messages \(name)")
            if !maskCases[name]! { failures += 1 }
        }

        // WebKit can keep the standard scroll bar of a scroll area that it made before the style
        // applied (its track shows as a gray strip). The page script makes WebKit build the
        // thin one again.
        _ = try await web.evaluateJavaScript("show('conversation')")
        try await Task.sleep(for: .milliseconds(200))
        let stale = try await web.callAsyncJavaScript("""
            const frames = () => new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)));
            const scroller = document.querySelector('[data-app-action-timeline-scroll]');
            const bar = () => scroller.offsetWidth - scroller.clientWidth;
            const sheets = [...document.adoptedStyleSheets];
            document.adoptedStyleSheets = [];
            scroller.style.display = 'none'; scroller.offsetWidth; scroller.style.display = ''; scroller.offsetWidth;
            document.adoptedStyleSheets = sheets;
            const before = bar();
            scroller.scrollTop = 80;
            scroller.firstElementChild.append(document.createElement('p'));
            await frames(); await frames();
            const result = { 'the test has a standard scroll bar': before > 10, 'the thin scroll bar comes back': bar() === 10, 'the scroll position stays': scroller.scrollTop === 80 };
            scroller.firstElementChild.lastElementChild.remove(); scroller.scrollTop = 0;
            return result;
            """, arguments: [:], in: nil, contentWorld: .page) as! [String: Bool]
        for name in stale.keys.sorted() {
            print("\(stale[name]! ? "PASS" : "FAIL") a stale scroll bar: \(name)")
            if !stale[name]! { failures += 1 }
        }

        // A press on the background moves the panel; a press on content or a control does not.
        _ = try await web.evaluateJavaScript("show('conversation')")
        try await Task.sleep(for: .milliseconds(200))
        let presses = try await web.callAsyncJavaScript("""
            const posts = [];
            window.webkit = { messageHandlers: { quickChat: { postMessage: m => { if (m.type !== 'state') posts.push(m.type); } } } };
            document.querySelector('#messages').insertAdjacentHTML('afterbegin',
                '<div id="user-row"><div data-user-message-bubble id="bubble">Question</div></div>' +
                '<div data-dil-response id="answer"><p id="answer-text">Answer</p></div>');
            const press = (element, detail = 1, y = 300) => {
                posts.length = 0;
                element.dispatchEvent(new MouseEvent('mousedown', { bubbles: true, cancelable: true, button: 0, detail, clientX: 10, clientY: y }));
                return posts.join(',') || 'none';
            };
            const $ = s => document.querySelector(s);
            const composer = [...document.querySelectorAll('[data-composer-body]')].find(e => e.checkVisibility());
            const range = document.createRange(); range.selectNodeContents($('#answer-text')); getSelection().addRange(range);
            const result = {
                'beside your message': press($('#user-row')) === 'drag',
                'between messages': press($('#messages')) === 'drag',
                'in the composer around its field': press(composer) === 'drag',
                'on the title bar': press($('header'), 1, 20) === 'drag',
                'double press on the title bar zooms': press($('header'), 2, 20) === 'zoom',
                'double press on the background only drags': press($('#user-row'), 2) === 'drag',
                'not on your message': press($('#bubble')) === 'none',
                'not on an answer, also beside its text': press($('#answer')) === 'none' && press($('#answer-text')) === 'none',
                'not on message text': press($('#messages p:last-child')) === 'none',
                'not on the composer field or a button': press(composer.querySelector('[contenteditable]')) === 'none' && press(composer.querySelector('.send')) === 'none',
                'not on a menu outside the page': press($('[role="menu"]')) === 'none'
            };
            press($('#user-row'));
            result['a press on the background ends a text selection'] = getSelection().toString() === '';
            delete window.webkit;
            return result;
            """, arguments: [:], in: nil, contentWorld: .page) as! [String: Bool]
        for name in presses.keys.sorted() {
            print("\(presses[name]! ? "PASS" : "FAIL") a press moves the panel: \(name)")
            if !presses[name]! { failures += 1 }
        }

        // Focus rings: none, also after Tab. The check window is not the key window, so :focus
        // does not match here: it reads the rule for focused elements, and checks on elements
        // that the ring color is transparent and that a border drawn as an outline stays.
        let rings = try await web.callAsyncJavaScript("""
            const rules = document.adoptedStyleSheets.flatMap(s => [...s.cssRules]);
            const important = (rule, name, value) => rule.style.getPropertyValue(name).replace(/\\s+/g, ' ').trim() === value && rule.style.getPropertyPriority(name) === 'important';
            const focus = rules.find(r => r.selectorText?.includes('[class*="focus-within:"]:focus-within'));
            const parts = focus?.selectorText.split(',').map(part => part.trim()) ?? [];
            const result = {};
            result['no outline and no Tailwind ring on the focused element, its ::before and its ::after'] = !!focus &&
                [':focus', ':focus::before', ':focus::after'].every(part => parts.includes(part)) &&
                focus.style.outlineStyle === 'none' && ['--tw-ring-shadow', '--tw-ring-offset-shadow', '--tw-inset-ring-shadow'].every(name => important(focus, name, '0 0 #0000'));
            result['no ring on a parent (focus-within:), in a group (group-focus) or after a peer (peer-focus)'] = !!focus &&
                parts.some(part => part.includes('[class*="group-focus"]')) && parts.some(part => part.includes('[class*="peer-focus"]'));
            const test = document.createElement('div');
            test.innerHTML = '<div style="box-shadow: 0 0 0 2px var(--color-ring); outline: 2px solid var(--color-ring)"></div><div style="outline: 1px solid rgb(255, 0, 0)"></div>';
            document.body.append(test);
            const [ringed, card] = test.children;
            result['the ring color is transparent'] = getComputedStyle(ringed).boxShadow.startsWith('rgba(0, 0, 0, 0)') && getComputedStyle(ringed).outlineColor === 'rgba(0, 0, 0, 0)';
            result['a border drawn as an outline stays'] = getComputedStyle(card).outlineStyle === 'solid' && getComputedStyle(card).outlineColor === 'rgb(255, 0, 0)';
            test.remove();
            document.body.dispatchEvent(new KeyboardEvent('keydown', { key: 'Tab', bubbles: true }));
            result['Tab does not turn rings on'] = !document.documentElement.hasAttribute('data-quick-chat-keyboard') && !rules.some(r => r.selectorText?.includes('quick-chat-keyboard'));
            return result;
            """, arguments: [:], in: nil, contentWorld: .page) as? [String: Bool] ?? [:]
        for (name, pass) in rings.sorted(by: { $0.key < $1.key }) {
            print("\(pass ? "PASS" : "FAIL") focus rings: \(name)")
            if !pass { failures += 1 }
        }
        if rings.isEmpty { print("FAIL focus rings: the check did not run"); failures += 1 }
        // The sidebar's arrow keys, on a sidebar that the check adds for a moment (docked: no dialog).
        let sidebarKeys = try await web.callAsyncJavaScript("""
            const nav = document.createElement('nav');
            nav.style.cssText = 'position:fixed; left:0; top:60px; width:200px; z-index:5';
            nav.innerHTML = `<div data-sidebar-navigation-root>
                <div data-sidebar-cycle-item role="group"><a data-interactive-row-link href="#one">One</a></div>
                <div data-sidebar-cycle-item role="group" aria-current="page"><a data-interactive-row-link href="#two">Two</a></div>
                <div data-sidebar-cycle-item role="group"><a data-interactive-row-link href="#three">Three</a></div></div>`;
            document.body.append(nav);
            const links = [...nav.querySelectorAll('a')];
            const key = name => { const event = new KeyboardEvent('keydown', { key: name, bubbles: true, cancelable: true }); (document.activeElement ?? document.body).dispatchEvent(event); return event.defaultPrevented; };
            const focused = () => links.indexOf(document.activeElement);
            const result = {};
            document.activeElement?.blur?.();
            result['without a press in the sidebar, the arrows stay with the page'] = !key('ArrowDown') && focused() === -1;
            nav.querySelector('[data-sidebar-navigation-root]').dispatchEvent(new PointerEvent('pointerdown', { bubbles: true }));
            result['after a press in the sidebar, ↓ selects the row after the open conversation'] = key('ArrowDown') && focused() === 2;
            result['↓ stays on the last row'] = key('ArrowDown') && focused() === 2;
            result['↑ moves up'] = key('ArrowUp') && key('ArrowUp') && focused() === 0;
            // The check window is not the key window, so :focus does not match here: read the rule.
            result['the selected row has the hover color'] = document.adoptedStyleSheets.flatMap(s => [...s.cssRules]).some(r =>
                r.selectorText?.includes('[data-sidebar-cycle-item]:has(a[data-interactive-row-link]:focus)') &&
                r.style.backgroundColor.includes('--color-background-secondary-ghost-hover'));
            result['Space opens the selected conversation'] = key(' ') && location.hash === '#one' && focused() === 0;
            history.replaceState(null, '', location.pathname);
            key('a');
            document.activeElement?.blur?.();
            result['Space in another place stays with the page'] = !key(' ');
            result['after typing, the arrows stay with the page'] = !key('ArrowDown') && focused() === -1;
            nav.remove();
            return result;
            """, arguments: [:], in: nil, contentWorld: .page) as? [String: Bool] ?? [:]
        for (name, pass) in sidebarKeys.sorted(by: { $0.key < $1.key }) {
            print("\(pass ? "PASS" : "FAIL") sidebar keys: \(name)")
            if !pass { failures += 1 }
        }
        if sidebarKeys.isEmpty { print("FAIL sidebar keys: the check did not run"); failures += 1 }

        // Light mode: the primary button turns black with a white icon.
        let lightButton = try await web.evaluateJavaScript("""
            (() => {
                document.documentElement.style.colorScheme = 'light';
                const send = [...document.querySelectorAll('.send')].find(e => e.checkVisibility());
                const ok = getComputedStyle(send).backgroundColor === 'rgb(0, 0, 0)' && getComputedStyle(send).color === 'rgb(255, 255, 255)';
                document.documentElement.style.colorScheme = 'dark';
                return ok;
            })()
            """) as? Bool == true
        print("\(lightButton ? "PASS" : "FAIL") light mode: the primary button is black with a white icon")
        if !lightButton { failures += 1 }

        // Saved encryption keys: the script deletes ChatGPT's key database and refuses new keys,
        // so that WebKit never needs its keychain key. (The test stores no key: that would use
        // the keychain.)
        let noKeys = try await web.callAsyncJavaScript("""
            const open = (name, store) => new Promise(resolve => { const r = indexedDB.open(name, 1); r.onupgradeneeded = () => r.result.createObjectStore(store); r.onsuccess = () => resolve(r.result); });
            (await open("spaces-browse-octane-keys-v1", "keys")).close();
            eval(script);
            await new Promise(resolve => setTimeout(resolve, 300));
            const gone = !(await indexedDB.databases()).some(d => d.name === "spaces-browse-octane-keys-v1");
            const key = await crypto.subtle.importKey("raw", new Uint8Array(32), "HKDF", false, ["deriveKey"]);
            const db = await open("quick-chat-key-test", "s");
            const transaction = db.transaction("s", "readwrite"), store = transaction.objectStore("s");
            const refused = value => { try { store.put(value, "k"); return false; } catch (e) { return e.name === "DataCloneError"; } };
            const result = gone && refused(key) && refused({ key });
            store.put({ text: "other data" }, "t");
            const saved = await new Promise(resolve => { transaction.oncomplete = () => resolve(true); transaction.onabort = () => resolve(false); });
            db.close(); indexedDB.deleteDatabase("quick-chat-key-test");
            return result && saved;
            """, arguments: ["script": QuickChatPageStyle.noSavedKeysScript], in: nil, contentWorld: .page) as? Bool == true
        print("\(noKeys ? "PASS" : "FAIL") saved keys: the key database is deleted, new keys are refused, other data is saved")
        if !noKeys { failures += 1 }

        // Saved drafts: the script removes only the draft entries, once per session.
        let draftsCleared = try await web.callAsyncJavaScript("""
            const db = await new Promise(resolve => { const r = indexedDB.open("codex-browser-host", 1); r.onupgradeneeded = () => r.result.createObjectStore("records"); r.onsuccess = () => resolve(r.result); });
            await new Promise(resolve => { const tx = db.transaction("records", "readwrite"); tx.objectStore("records").put({ "composer-prompt-drafts-v2": { text: "draft" }, "chatgpt-conversation-prompt-drafts-v2": { c1: "draft" }, "chatgpt-sidebar-state-v2": { open: true } }, "codex.browser.persistedAtomState"); tx.oncomplete = resolve; });
            db.close();
            localStorage.setItem("oai/apps/conversationDrafts", "draft");
            sessionStorage.removeItem("quick-chat-drafts-cleared");
            eval(script);
            await new Promise(resolve => setTimeout(resolve, 300));
            const read = await new Promise(resolve => { const r = indexedDB.open("codex-browser-host"); r.onsuccess = () => { const q = r.result.transaction("records").objectStore("records").get("codex.browser.persistedAtomState"); q.onsuccess = () => { r.result.close(); resolve(q.result); }; }; });
            const once = sessionStorage.getItem("quick-chat-drafts-cleared") === "1";
            return Object.keys(read).join(",") === "chatgpt-sidebar-state-v2" && localStorage.getItem("oai/apps/conversationDrafts") === null && once;
            """, arguments: ["script": QuickChatPageStyle.clearDraftsScript], in: nil, contentWorld: .page) as? Bool == true
        print("\(draftsCleared ? "PASS" : "FAIL") a clean start removes only the saved drafts, once per session")
        if !draftsCleared { failures += 1 }

        _ = try await web.evaluateJavaScript("document.documentElement.dataset.quickChatPointer = 'outside'")
        try await Task.sleep(for: .milliseconds(400))
        let hidden = try await web.evaluateJavaScript("""
            getComputedStyle(document.querySelector('header')).opacity === '0' &&
            getComputedStyle(document.querySelector('header')).getPropertyValue('--quick-chat-title-bar-shown').trim() === '0'
            """) as? Bool == true
        print("\(hidden ? "PASS" : "FAIL") pointer outside the panel: the title bar is hidden and messages may use its space")
        if !hidden { failures += 1 }
        let shownAtOnce = try await web.callAsyncJavaScript("""
            document.documentElement.dataset.quickChatPointer = 'inside';
            await new Promise(resolve => requestAnimationFrame(resolve));
            return getComputedStyle(document.querySelector('header')).opacity === '1' &&
                getComputedStyle(document.querySelector('header')).getPropertyValue('--quick-chat-title-bar-shown').trim() === '1';
            """, arguments: [:], in: nil, contentWorld: .page) as? Bool == true
        print("\(shownAtOnce ? "PASS" : "FAIL") pointer back over the panel: the title bar shows at once, without a fade")
        if !shownAtOnce { failures += 1 }
        let onTop = try await web.callAsyncJavaScript("""
            const header = document.querySelector('header');
            const scroller = document.querySelector('[data-app-action-timeline-scroll]');
            scroller.scrollTop = 0;
            const hit = document.elementFromPoint(innerWidth / 2, 20);
            const wheel = new WheelEvent('wheel', { bubbles: true, cancelable: true, clientX: innerWidth / 2, clientY: 20, deltaY: 40 });
            hit.dispatchEvent(wheel);
            return [header.contains(hit) ? 'header' : hit?.tagName ?? 'none', getComputedStyle(hit).cursor, scroller.scrollTop, wheel.defaultPrevented];
            """, arguments: [:], in: nil, contentWorld: .page) as? [Any] ?? []
        let titleBarOnTop = onTop.count == 4 && onTop[0] as? String == "header" && onTop[1] as? String == "default"
        print("\(titleBarOnTop ? "PASS" : "FAIL") the title bar takes the pointer and shows the normal pointer over text under it \(titleBarOnTop ? "" : "(\(onTop))")")
        if !titleBarOnTop { failures += 1 }
        let wheelThrough = onTop.count == 4 && onTop[2] as? Double == 40 && onTop[3] as? Bool == true
        print("\(wheelThrough ? "PASS" : "FAIL") the scroll wheel on the title bar scrolls the messages under it \(wheelThrough ? "" : "(\(onTop))")")
        if !wheelThrough { failures += 1 }
        _ = try await web.evaluateJavaScript("document.documentElement.dataset.quickChatPointer = 'outside'")
        try await Task.sleep(for: .milliseconds(60))
        let fadesOut = try await web.evaluateJavaScript("(v => v > 0 && v < 1)(+getComputedStyle(document.querySelector('header')).getPropertyValue('--quick-chat-title-bar-shown'))") as? Bool == true
        print("\(fadesOut ? "PASS" : "FAIL") pointer outside the panel again: the title bar fades out")
        if !fadesOut { failures += 1 }
        try await Task.sleep(for: .milliseconds(300))
        // The normal page did not start safe mode (its checks ran 1.5 and 5 seconds after load,
        // and a problem is confirmed 2 seconds later).
        try await Task.sleep(for: .seconds(3))
        let styleOn = try await web.evaluateJavaScript("!document.documentElement.hasAttribute('data-quick-chat-safe-mode') && document.adoptedStyleSheets.some(s => !s.disabled && [...s.cssRules].some(r => r.name === '--quick-chat-title-bar-shown'))") as? Bool == true
        print("\(styleOn ? "PASS" : "FAIL") safe mode: the style stays on for a page that it does not harm")
        if !styleOn { failures += 1 }
        window.orderOut(nil)

        // Safe mode: a page change that puts the composer next to its wrapper (so the style hides
        // it) turns the style off, and the composer shows again.
        let changed = WKWebView(frame: NSRect(x: 0, y: 0, width: 440, height: 540), configuration: configuration)
        let changedWindow = NSWindow(contentRect: changed.frame, styleMask: .borderless, backing: .buffered, defer: false)
        changedWindow.contentView = changed
        changedWindow.orderFront(nil)
        changed.loadHTMLString("""
            <!doctype html><html><body><div data-app-shell-active-page="true"><main data-app-shell-main-surface>
            <header data-app-shell-titlebar></header>
            <div role="main"><div><div data-home-feed-composer></div>
            <form data-chatgpt-composer><div data-composer-body><div contenteditable="true">Draft</div></div></form></div></div>
            </main></div></body></html>
            """, baseURL: URL(string: "https://chatgpt.com/"))
        // A page that the style breaks for a moment only (while it loads): 2.5 seconds after it
        // loads, it moves its composer into the right place. Safe mode must stay off.
        let brief = WKWebView(frame: NSRect(x: 0, y: 0, width: 440, height: 540), configuration: configuration)
        let briefWindow = NSWindow(contentRect: brief.frame, styleMask: .borderless, backing: .buffered, defer: false)
        briefWindow.contentView = brief
        briefWindow.orderFront(nil)
        brief.loadHTMLString("""
            <!doctype html><html><body><div data-app-shell-active-page="true"><main data-app-shell-main-surface>
            <header data-app-shell-titlebar></header>
            <div role="main"><div><div data-home-feed-composer></div>
            <form data-chatgpt-composer><div data-composer-body><div contenteditable="true">Draft</div></div></form></div></div>
            </main></div>
            <script>addEventListener("load", () => setTimeout(() => document.querySelector("[data-home-feed-composer]").append(document.querySelector("form")), 2500));</script>
            </body></html>
            """, baseURL: URL(string: "https://chatgpt.com/"))
        // The first check runs 1.5 seconds after load; it confirms a problem 2 seconds later.
        try await Task.sleep(for: .seconds(5))
        let safe = try await changed.evaluateJavaScript("""
            (() => {
                const editor = document.querySelector('[contenteditable="true"]');
                const style = document.adoptedStyleSheets.find(s => [...s.cssRules].some(r => r.name === '--quick-chat-title-bar-shown'));
                return document.documentElement.dataset.quickChatSafeMode === 'composer' && !!style && style.disabled &&
                    editor.checkVisibility({ opacityProperty: true, visibilityProperty: true });
            })()
            """) as? Bool == true
        print("\(safe ? "PASS" : "FAIL") safe mode: the style turns itself off when it hides the composer")
        if !safe { failures += 1 }
        changedWindow.orderOut(nil)
        let briefState = try await brief.evaluateJavaScript("[document.documentElement.dataset.quickChatSafeMode ?? '', document.querySelector('[contenteditable]').checkVisibility({ opacityProperty: true, visibilityProperty: true })]") as? [Any] ?? []
        let briefOK = briefState.first as? String == "" && briefState.last as? Bool == true
        print("\(briefOK ? "PASS" : "FAIL") safe mode: a composer that is hidden for a moment only (while the page loads) does not start it \(briefOK ? "" : "(\(briefState))")")
        if !briefOK { failures += 1 }
        briefWindow.orderOut(nil)

        // A chat page without a part that the style uses (here the title bar) keeps the style on:
        // only the rules for that part stop. The page reports the part 5 seconds after it loads,
        // for the panel's log. A page that is not a chat page reports nothing.
        let parts = "<div data-app-shell-active-page=\"true\"><main data-app-shell-main-surface><form data-chatgpt-composer><div contenteditable=\"true\" style=\"width:200px\">Draft</div></form></main></div>"
        var partPages: [WKWebView] = []
        for path in ["/", "/gpts"] {
            let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 440, height: 540), configuration: configuration)
            let pageWindow = NSWindow(contentRect: page.frame, styleMask: .borderless, backing: .buffered, defer: false)
            pageWindow.contentView = page
            pageWindow.orderFront(nil)
            page.loadHTMLString("<!doctype html><html><body>\(parts)</body></html>", baseURL: URL(string: "https://chatgpt.com\(path)"))
            partPages.append(page)
        }
        try await Task.sleep(for: .seconds(9))
        let reasons = [try await partPages[0].evaluateJavaScript("document.documentElement.dataset.quickChatSafeMode ?? ''") as? String,
                       try await partPages[1].evaluateJavaScript("document.documentElement.dataset.quickChatSafeMode ?? ''") as? String]
        let reported = partPages.map { messageLog.missingParts[ObjectIdentifier($0)] }
        let missingFound = reasons == ["", ""] && reported[0] == ["title bar"] && reported[1] == nil
        print("\(missingFound ? "PASS" : "FAIL") safe mode: a chat page without the title bar keeps the style on and reports the part, and another page reports nothing \(missingFound ? "" : "(\(reasons), \(reported))")")
        if !missingFound { failures += 1 }
        for page in partPages { page.window?.orderOut(nil) }

        // Safe mode and the messages. A new temporary chat has one short message and a long
        // notice below it. The style hides the notice and the title bar's text on purpose, so
        // safe mode stays off. A page change that makes the style hide the messages (here, the
        // empty chat's rule hides them) starts safe mode.
        let notice = String(repeating: "Temporary chats do not show in history. ", count: 5)
        let answer = String(repeating: "The sea is wide and deep. ", count: 12)
        let conversations = [
            """
            <div data-app-shell-active-page="true"><main data-app-shell-main-surface>
            <header data-app-shell-titlebar><div data-app-shell-header-slot="start"></div><div>ChatGPT 5 Thinking, temporary chat</div></header>
            <div data-app-action-timeline-scroll><div><div><div data-user-message-bubble>Write 3 short paragraphs about the sea.</div></div>
            <div><div data-markdown-copy="exclude">\(notice)</div></div><div></div></div></div>
            <form data-chatgpt-composer><div contenteditable="true" style="width:200px"></div></form>
            </main></div>
            """,
            """
            <div data-app-shell-active-page="true"><main data-app-shell-main-surface>
            <header data-app-shell-titlebar></header>
            <div role="main"><div data-app-action-timeline-scroll><div><div>\(answer)</div></div></div><div data-home-feed-composer>
            <form data-chatgpt-composer><div contenteditable="true" style="width:200px"></div></form></div></div>
            </main></div>
            """,
        ]
        var conversationPages: [WKWebView] = []
        for body in conversations {
            let page = WKWebView(frame: NSRect(x: 0, y: 0, width: 440, height: 540), configuration: configuration)
            let pageWindow = NSWindow(contentRect: page.frame, styleMask: .borderless, backing: .buffered, defer: false)
            pageWindow.contentView = page
            pageWindow.orderFront(nil)
            page.loadHTMLString("<!doctype html><html><body>\(body)</body></html>", baseURL: URL(string: "https://chatgpt.com/c/test?temporary-chat=true"))
            conversationPages.append(page)
        }
        try await Task.sleep(for: .seconds(9))
        let messageReasons = [try await conversationPages[0].evaluateJavaScript("document.documentElement.dataset.quickChatSafeMode ?? ''") as? String,
                              try await conversationPages[1].evaluateJavaScript("document.documentElement.dataset.quickChatSafeMode ?? ''") as? String]
        let temporaryOK = messageReasons[0] == ""
        print("\(temporaryOK ? "PASS" : "FAIL") safe mode: a new temporary chat (a short message and a long notice) does not start it \(temporaryOK ? "" : "(\(messageReasons[0] ?? "nil"))")")
        if !temporaryOK { failures += 1 }
        let hiddenFound = messageReasons[1] == "messages"
        print("\(hiddenFound ? "PASS" : "FAIL") safe mode: a style that hides the messages starts it \(hiddenFound ? "" : "(\(messageReasons[1] ?? "nil"))")")
        if !hiddenFound { failures += 1 }
        // A move to another page turns the style on again, and checks the new page again. This
        // page still hides its messages, so safe mode starts again 1.5 + 2 seconds later.
        let stateScript = "[document.documentElement.dataset.quickChatSafeMode ?? '', document.adoptedStyleSheets.some(s => !s.disabled && [...s.cssRules].some(r => r.name === '--quick-chat-title-bar-shown'))]"
        _ = try await conversationPages[1].evaluateJavaScript("history.pushState(null, '', '/c/other'); document.body.append(document.createElement('div')); 0")
        try await Task.sleep(for: .milliseconds(500))
        let afterMove = try await conversationPages[1].evaluateJavaScript(stateScript) as? [Any] ?? []
        try await Task.sleep(for: .seconds(4))
        let later = try await conversationPages[1].evaluateJavaScript(stateScript) as? [Any] ?? []
        let moveOK = afterMove.first as? String == "" && afterMove.last as? Bool == true
            && later.first as? String == "messages" && later.last as? Bool == false
        print("\(moveOK ? "PASS" : "FAIL") safe mode: a move to another page turns the style on and checks again \(moveOK ? "" : "(\(afterMove), \(later))")")
        if !moveOK { failures += 1 }
        for page in conversationPages { page.window?.orderOut(nil) }

        // PageHooks names every data attribute and CSS variable of the page that the style and
        // the panel's scripts use, so the daily page check covers them. Attributes that only
        // start a new page report (data-state, data-theme) need no check.
        let used = [QuickChatPageStyle.css, QuickChatPageStyle.script, QuickChatPageStyle.newChatScript,
                    QuickChatPageStyle.toggleSidebarScript, QuickChatPageStyle.temporaryChatButtons,
                    QuickChatPageStyle.focusComposerScript].joined(separator: "\n")
        let checked = PageHooks.Page.allCases.map(PageHooks.checkScript(for:)).joined(separator: "\n")
        let pattern = try NSRegularExpression(pattern: #"(?<![\w-])(data-[a-z0-9-]+|--[a-z][a-z0-9-]+)"#)
        let names = Set(pattern.matches(in: used, range: NSRange(used.startIndex..., in: used)).map { String(used[Range($0.range, in: used)!]) })
            .filter { !$0.hasPrefix("data-quick-chat") && !$0.hasPrefix("--quick-chat") && !["data-state", "data-theme"].contains($0) }
        let missing = names.filter { !checked.contains($0) }.sorted()
        print("\(missing.isEmpty ? "PASS" : "FAIL") PageHooks checks every page hook that the style uses\(missing.isEmpty ? "" : " (missing: \(missing.joined(separator: ", ")))")")
        if !missing.isEmpty { failures += 1 }

        print("\(failures) failed checks")
        exit(failures == 0 ? 0 : 1)
    }
}
