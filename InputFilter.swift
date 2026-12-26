import AppKit
import Carbon.HIToolbox

/// Installed only for the duration of an explicit cleaning session.
/// The Quartz sources and the AppKit monitor are both on the main run loop.
final class InputFilter {
    private struct Tap {
        let port: CFMachPort
        let source: CFRunLoopSource
    }

    static let keyboard: NSEvent.EventTypeMask = [.keyDown, .keyUp]
    static let pointer: NSEvent.EventTypeMask = [
        .mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDragged,
        .rightMouseDown, .rightMouseUp, .rightMouseDragged,
        .otherMouseDown, .otherMouseUp, .otherMouseDragged, .scrollWheel,
        .tabletPoint, .tabletProximity, .pressure
    ]
    static let additional: NSEvent.EventTypeMask = [
        .flagsChanged, .systemDefined, .gesture, .magnify, .smartMagnify,
        .rotate, .swipe, .directTouch, .changeMode,
        NSEvent.EventTypeMask(rawValue: 1 << NSEvent.EventType.quickLook.rawValue)
    ]
    static let local: NSEvent.EventTypeMask = [
        keyboard, pointer, additional, .mouseEntered, .mouseExited
    ]

    private var taps: [Tap] = []
    private var localMonitor: Any?
    private(set) var session: CleaningSession?
    private var safetyTimer: DispatchWorkItem?

    @MainActor
    func start(scope: Scope, seconds: Int) -> Bool {
        guard session == nil else { return false }
        if scope == .global {
            // macOS can silently strip denied event classes from a combined mask.
            // Keep keyboard and pointer separate so a mouse-only filter cannot pass.
            guard CGPreflightPostEventAccess(), !IsSecureEventInputEnabled(),
                  attach(Self.keyboard), attach(Self.pointer.union(Self.additional)),
                  healthy else {
                stop()
                return false
            }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: Self.local) { [weak self] event in
            guard let self, self.session != nil else { return event }
            if event.type == .keyUp {
                self.session?.keyReleased(isEscape: event.keyCode == UInt16(kVK_Escape))
            }
            return nil
        }
        guard localMonitor != nil else { stop(); return false }
        session = CleaningSession(scope: scope, seconds: seconds)

        if scope == .global {
            // Independent deadline in case the UI run loop stalls. Only capture this
            // session's ports, never the controller or a future session.
            let ports = taps.map(\.port)
            let job = DispatchWorkItem {
                for port in ports where CFMachPortIsValid(port) {
                    CGEvent.tapEnable(tap: port, enable: false)
                }
            }
            safetyTimer = job
            DispatchQueue.global(qos: .userInitiated).asyncAfter(
                deadline: .now() + .seconds(seconds) + .milliseconds(200), execute: job)
        }
        return true
    }

    private var healthy: Bool {
        taps.count == 2 && taps.allSatisfy {
            CFMachPortIsValid($0.port) && CGEvent.tapIsEnabled(tap: $0.port)
        }
    }

    /// Never synthesize or forward input. Only use the release of Esc for early exit.
    func shouldDiscard(_ type: CGEventType, _ event: CGEvent,
                       at now: ContinuousClock.Instant = .now) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            session?.interrupt()
            return false
        }
        guard let deadline = session?.deadline, now < deadline else { return false }
        if type == .keyUp {
            let esc = event.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_Escape)
            session?.keyReleased(isEscape: esc, at: now)
        }
        return true
    }

    private func attach(_ mask: NSEvent.EventTypeMask) -> Bool {
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(mask.rawValue),
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let owner = Unmanaged<InputFilter>.fromOpaque(context).takeUnretainedValue()
                return owner.shouldDiscard(type, event) ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }

        guard let source = CFMachPortCreateRunLoopSource(nil, port, 0) else {
            CFMachPortInvalidate(port)
            return false
        }
        taps.append(Tap(port: port, source: source))
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return CGEvent.tapIsEnabled(tap: port)
    }

    @MainActor
    func poll(at now: ContinuousClock.Instant) -> CleaningSession? {
        session?.check(at: now)
        if session?.scope == .global && !healthy { session?.interrupt() }
        return session
    }

    @MainActor
    func stop() {
        safetyTimer?.cancel()
        safetyTimer = nil
        session = nil
        for tap in taps {
            CGEvent.tapEnable(tap: tap.port, enable: false)
            CFRunLoopRemoveSource(CFRunLoopGetMain(), tap.source, .commonModes)
            CFRunLoopSourceInvalidate(tap.source)
            CFMachPortInvalidate(tap.port)
        }
        taps.removeAll()
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        localMonitor = nil
    }
}
