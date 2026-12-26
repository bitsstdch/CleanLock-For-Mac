import AppKit
import SwiftUI
import Carbon.HIToolbox

/// A borderless key window has no text field or clickable dismissal control.
private final class ShieldWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(screen: NSScreen, state: CountdownState) {
        super.init(contentRect: screen.frame, styleMask: [.borderless],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = true
        hasShadow = false
        backgroundColor = .black
        animationBehavior = .none
        isMovable = false
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        if #available(macOS 27.3, *) { disablesDirectTouchSystemGestures = true }
        let host = NSHostingView(rootView: Shield(model: state))
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.allowedTouchTypes = [.direct, .indirect]
        contentView = host
        setFrame(screen.frame, display: false)
        host.layoutSubtreeIfNeeded()
    }
}

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model = PanelState()
    private let filter = InputFilter()
    private var panel: NSWindow!
    private var shields: [ShieldWindow] = []
    private var countdown: CountdownState?
    private var timer: Timer?
    private var lastPermissionCheck = ContinuousClock.now
    private var previousOptions: NSApplication.PresentationOptions = []
    private var disconnected = false
    private var hotKeyToken: UnsafeMutableRawPointer?
    private var activity: NSObjectProtocol?
    private var frames: [NSRect] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let appMenu = NSMenu(title: "清洁锁")
        let item = NSMenuItem()
        menu.addItem(item)
        item.submenu = appMenu
        appMenu.addItem(withTitle: "退出清洁锁", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = menu
        panel = NSWindow(contentRect: NSRect(origin: .zero, size: Panel.size),
                         styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        panel.delegate = self
        panel.title = "清洁锁"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.tabbingMode = .disallowed
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        model.begin = { [weak self] scope in self?.begin(scope) }
        model.settings = { [weak self] in self?.showSettings() }
        model.reveal = {
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        }
        let view = NSHostingView(rootView: Panel(model: model))
        view.sizingOptions = []
        view.safeAreaRegions = []
        panel.contentView = view
        panel.center()
        refreshAuthorization()
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.didWakeNotification] {
            workspace.addObserver(self, selector: #selector(interrupt), name: name, object: nil)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        refreshAuthorization()
    }

    func applicationDidResignActive(_ notification: Notification) {
        finish(.interrupted)
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if !frames.isEmpty && frames != NSScreen.screens.map(\.frame) {
            finish(.interrupted)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if countdown == nil { panel?.makeKeyAndOrderFront(nil) }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === panel { NSApp.terminate(nil) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        finish(.interrupted, quitting: true)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    @objc private func interrupt(_ notification: Notification) {
        finish(.interrupted)
    }

    private func refreshAuthorization() {
        guard countdown == nil else { return }
        model.authorized = CGPreflightPostEventAccess()
        if model.authorized && model.page == .permission { model.page = .home }
    }

    private func showSettings() {
        guard !CGRequestPostEventAccess() else { refreshAuthorization(); return }
        // Use Launch Services, without a shell or an undocumented pane identifier.
        let workspace = NSWorkspace.shared
        if let url = workspace.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
            workspace.openApplication(at: url, configuration: .init(), completionHandler: nil)
        }
    }

    private func begin(_ scope: Scope) {
        guard NSApp.isActive, countdown == nil, !model.isCoolingDown else { return }
        if scope == .global {
            refreshAuthorization()
            guard model.authorized else { model.page = .permission; return }
            guard !IsSecureEventInputEnabled() else {
                failure("检测到安全输入。请先退出密码输入状态，再试一次。")
                return
            }
        }
        let screens = NSScreen.screens
        guard !screens.isEmpty else { failure("无法找到可用屏幕。"); return }
        let state = CountdownState(seconds: model.seconds, scope: scope)
        let windows = screens.map { ShieldWindow(screen: $0, state: state) }
        guard NSApp.isActive else { return }
        guard filter.start(scope: scope, seconds: model.seconds) else {
            refreshAuthorization()
            failure("未能拦截输入。请检查全局权限并重新打开清洁锁，或使用免授权全屏模式。")
            return
        }
        countdown = state
        frames = screens.map(\.frame)
        shields = windows
        previousOptions = NSApp.presentationOptions
        var options: NSApplication.PresentationOptions = [
            .hideDock, .hideMenuBar, .disableProcessSwitching, .disableCursorLocationAssistance
        ]
        if #available(macOS 27.0, *) { options.insert(.disableScreenCornerInteractions) }
        NSApp.presentationOptions = options
        if scope == .global { hotKeyToken = PushSymbolicHotKeyMode(OptionBits(kHIHotKeyModeAllDisabled)) }
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleDisplaySleepDisabled], reason: "显示清洁倒计时")
        let keyIndex = screens.firstIndex(where: { $0 == panel.screen }) ?? 0
        for window in shields { window.orderFrontRegardless() }
        windows[keyIndex].makeKeyAndOrderFront(nil)
        disconnected = CGAssociateMouseAndMouseCursorPosition(0) == .success
        NSCursor.hide()
        lastPermissionCheck = .now
        let tick = Timer(timeInterval: 0.05, target: self, selector: #selector(updateCountdown),
                         userInfo: nil, repeats: true)
        tick.tolerance = 0.01
        timer = tick
        RunLoop.main.add(tick, forMode: .common)
        updateCountdown()
    }

    private func failure(_ reason: String) {
        let alert = NSAlert()
        alert.messageText = "清洁模式未启动"
        alert.informativeText = reason
        alert.addButton(withTitle: "知道了")
        alert.addButton(withTitle: "查看全屏模式")
        if alert.runModal() == .alertSecondButtonReturn { model.page = .limited }
    }

    @objc private func updateCountdown() {
        let now = ContinuousClock.now
        guard let state = countdown, let session = filter.poll(at: now) else {
            finish(.interrupted)
            return
        }
        if let reason = session.result { finish(reason); return }
        if session.scope == .global && now - lastPermissionCheck >= .seconds(1) {
            lastPermissionCheck = now
            if !CGPreflightPostEventAccess() || IsSecureEventInputEnabled() {
                finish(.interrupted)
                return
            }
        }
        if !NSApp.isActive || !shields.allSatisfy(\.isVisible) {
            finish(.interrupted)
            return
        }
        state.left = session.remaining(at: now)
        if state.presses != session.presses { state.presses = session.presses }
    }

    private func finish(_ reason: Finish, quitting: Bool = false) {
        guard countdown != nil else { return }
        countdown = nil
        frames = []
        timer?.invalidate()
        timer = nil
        filter.stop()
        if let hotKeyToken { PopSymbolicHotKeyMode(hotKeyToken) }
        hotKeyToken = nil
        if disconnected { _ = CGAssociateMouseAndMouseCursorPosition(1) }
        disconnected = false
        NSCursor.unhide()
        NSApp.presentationOptions = previousOptions
        for window in shields { window.orderOut(nil) }
        shields.removeAll()
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        guard !quitting else { return }
        model.page = .home
        model.isCoolingDown = true
        model.message = reason == .interrupted ? "清洁已中断，输入已恢复" : "已解锁，输入已恢复"
        refreshAuthorization()
        if NSApp.isActive { panel.makeKeyAndOrderFront(nil) }
        // Do not let a click or auto-repeating space immediately re-arm protection.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.model.isCoolingDown = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.model.message = ""
        }
    }
}

@main
@MainActor
enum CleanPauseApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppController()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}
