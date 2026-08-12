import AppKit
import CodexTrafficLightCore

final class TrafficLightPanelController: NSObject {
    var onVisibilityChanged: ((Bool) -> Void)?

    private let panel: NSPanel
    private let codexTrafficLightView: TrafficLightView
    private let claudeTrafficLightView: TrafficLightView
    private let cursorTrafficLightView: TrafficLightView
    private let defaultsKey = "trafficLightPanelOrigin"
    private let visibleSourcesDefaultsKey = "visibleTrafficLightSources"
    private let groupSize = NSSize(width: 39, height: 94)
    private let gap: CGFloat = 4

    private(set) var visibleSources: Set<TrafficLightSource>

    var isVisible: Bool { panel.isVisible }

    init(
        onAcknowledgeCodexError: @escaping () -> Void,
        onAcknowledgeClaudeError: @escaping () -> Void,
        onAcknowledgeCursorError: @escaping () -> Void
    ) {
        if let stored = UserDefaults.standard.array(forKey: visibleSourcesDefaultsKey) as? [String] {
            visibleSources = Set(stored.compactMap(TrafficLightSource.init(rawValue:)))
        } else {
            visibleSources = Set(TrafficLightSource.allCases)
        }
        let size = NSSize(width: groupSize.width * 3 + gap * 2, height: groupSize.height)
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        codexTrafficLightView = TrafficLightView(
            frame: NSRect(origin: .zero, size: groupSize),
            orientation: .vertical,
            sourceLabel: "Codex"
        )
        claudeTrafficLightView = TrafficLightView(
            frame: NSRect(
                origin: NSPoint(x: groupSize.width + gap, y: 0),
                size: groupSize
            ),
            orientation: .vertical,
            sourceLabel: "Claude"
        )
        cursorTrafficLightView = TrafficLightView(
            frame: NSRect(
                origin: NSPoint(x: (groupSize.width + gap) * 2, y: 0),
                size: groupSize
            ),
            orientation: .vertical,
            sourceLabel: "Cursor"
        )
        super.init()

        codexTrafficLightView.onAcknowledgeError = onAcknowledgeCodexError
        claudeTrafficLightView.onAcknowledgeError = onAcknowledgeClaudeError
        cursorTrafficLightView.onAcknowledgeError = onAcknowledgeCursorError
        let contentView = NSView(frame: NSRect(origin: .zero, size: size))
        contentView.addSubview(codexTrafficLightView)
        contentView.addSubview(claudeTrafficLightView)
        contentView.addSubview(cursorTrafficLightView)
        panel.contentView = contentView
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.becomesKeyOnlyIfNeeded = true
        layoutVisibleSources(preserveRightEdge: false)
        restorePosition()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(panelDidMove),
            name: NSWindow.didMoveNotification,
            object: panel
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func update(
        codexState: TrafficLightState,
        claudeState: TrafficLightState,
        cursorState: TrafficLightState
    ) {
        codexTrafficLightView.state = codexState
        claudeTrafficLightView.state = claudeState
        cursorTrafficLightView.state = cursorState
    }

    func show() {
        panel.orderFrontRegardless()
        onVisibilityChanged?(true)
    }

    func hide() {
        panel.orderOut(nil)
        onVisibilityChanged?(false)
    }

    func toggle() {
        if isVisible {
            hide()
        } else if !visibleSources.isEmpty {
            show()
        }
    }

    func setSource(_ source: TrafficLightSource, visible: Bool) {
        if visible {
            visibleSources.insert(source)
        } else {
            visibleSources.remove(source)
        }
        UserDefaults.standard.set(
            TrafficLightSource.allCases
                .filter(visibleSources.contains)
                .map(\.rawValue),
            forKey: visibleSourcesDefaultsKey
        )
        layoutVisibleSources(preserveRightEdge: true)

        if visibleSources.isEmpty {
            hide()
        } else if visible {
            show()
        }
    }

    @objc private func panelDidMove() {
        UserDefaults.standard.set(NSStringFromPoint(panel.frame.origin), forKey: defaultsKey)
    }

    private func restorePosition() {
        let origin: NSPoint
        if let stored = UserDefaults.standard.string(forKey: defaultsKey) {
            origin = NSPointFromString(stored)
        } else if let screen = NSScreen.main {
            origin = NSPoint(
                x: screen.visibleFrame.maxX - panel.frame.width - 24,
                y: screen.visibleFrame.maxY - panel.frame.height - 24
            )
        } else {
            origin = NSPoint(x: 80, y: 80)
        }

        var frame = NSRect(origin: origin, size: panel.frame.size)
        if let screen = NSScreen.screens.first(where: { $0.visibleFrame.intersects(frame) }) {
            frame.origin.x = min(
                max(frame.origin.x, screen.visibleFrame.minX),
                screen.visibleFrame.maxX - frame.width
            )
            frame.origin.y = min(
                max(frame.origin.y, screen.visibleFrame.minY),
                screen.visibleFrame.maxY - frame.height
            )
        } else if let screen = NSScreen.main {
            frame.origin = NSPoint(
                x: screen.visibleFrame.maxX - frame.width - 24,
                y: screen.visibleFrame.maxY - frame.height - 24
            )
        }
        panel.setFrame(frame, display: false)
    }

    private func layoutVisibleSources(preserveRightEdge: Bool) {
        let views: [(TrafficLightSource, TrafficLightView)] = [
            (.codex, codexTrafficLightView),
            (.claude, claudeTrafficLightView),
            (.cursor, cursorTrafficLightView),
        ]
        let visibleViews = views.filter { visibleSources.contains($0.0) }
        for (_, view) in views {
            view.isHidden = true
        }
        for (index, item) in visibleViews.enumerated() {
            item.1.frame = NSRect(
                origin: NSPoint(x: CGFloat(index) * (groupSize.width + gap), y: 0),
                size: groupSize
            )
            item.1.isHidden = false
        }

        let count = CGFloat(visibleViews.count)
        let width = count == 0 ? groupSize.width : groupSize.width * count + gap * (count - 1)
        var frame = panel.frame
        if preserveRightEdge {
            frame.origin.x = frame.maxX - width
        }
        frame.size = NSSize(width: width, height: groupSize.height)
        if let screen = NSScreen.screens.first(where: { $0.visibleFrame.intersects(panel.frame) })
            ?? NSScreen.main {
            frame.origin.x = min(
                max(frame.origin.x, screen.visibleFrame.minX),
                screen.visibleFrame.maxX - frame.width
            )
            frame.origin.y = min(
                max(frame.origin.y, screen.visibleFrame.minY),
                screen.visibleFrame.maxY - frame.height
            )
        }
        panel.setFrame(frame, display: true)
    }
}
