import AppKit
import SwiftUI
import QuartzCore

struct WindowBehavior {
    var autoHide: Bool
    var pinned: Bool
    var docked = true
    var automaticallyHides: Bool { autoHide && docked && !pinned }
    var floatsAboveApps: Bool { (autoHide && docked) || pinned }
    mutating func prepareManualCollapse() { pinned = false }
}

// Track menus by identity: submenus may begin/end independently of their parent.
struct MenuTrackingState {
    private var menus = Set<ObjectIdentifier>()
    var active: Bool { !menus.isEmpty }
    mutating func begin(_ menu: AnyObject) { menus.insert(ObjectIdentifier(menu)) }
    mutating func end(_ menu: AnyObject) { menus.remove(ObjectIdentifier(menu)) }
}
func testMenuTracking() {
    var tracking = MenuTrackingState()
    let parent = NSObject(), submenu = NSObject(), other = NSObject()
    precondition(!tracking.active)
    tracking.begin(parent); tracking.begin(parent)
    tracking.begin(submenu); tracking.end(parent)
    precondition(tracking.active)
    tracking.end(other)
    precondition(tracking.active)
    tracking.end(submenu)
    precondition(!tracking.active)
    tracking.begin(parent); tracking.begin(submenu); tracking.end(submenu)
    precondition(tracking.active)
    tracking.end(parent)
    precondition(!tracking.active)
}

enum DockEdge: String, CaseIterable { case left, right, top }

struct DragCoordinates {
    static func screenPoint(quartz: NSPoint, primaryTop: CGFloat) -> NSPoint {
        NSPoint(x: quartz.x, y: primaryTop - quartz.y)
    }
    static func screenPoint(_ event: NSEvent) -> NSPoint {
        // Event coordinates stay stable while either window moves; local view coordinates do not.
        if let cg = event.cgEvent, let primary = NSScreen.screens.first {
            return screenPoint(quartz: cg.location, primaryTop: primary.frame.maxY)
        }
        return NSEvent.mouseLocation
    }
}

final class DrawerWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    func focusForInteraction() {
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        makeMain()
    }
    var onUserDragBegin: () -> Void = {}
    var onUserDragEnd: (Bool) -> Void = { _ in }
    private(set) var isUserDragging = false
    private var mouseOrigin = NSPoint.zero
    private var frameOrigin = NSPoint.zero
    var permitsDrawerMotion = false
    override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect {
        permitsDrawerMotion ? rect : super.constrainFrameRect(rect, to: screen)
    }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown { focusForInteraction() }
        if event.type == .leftMouseDown && event.clickCount == 1 {
            let point = event.locationInWindow
            let inControl = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].contains { type in
                guard let button = standardWindowButton(type) else { return false }
                return button.bounds.contains(button.convert(point, from: nil))
            }
            if point.y >= contentLayoutRect.maxY && !inControl {
                mouseOrigin = DragCoordinates.screenPoint(event)
                isUserDragging = true
                onUserDragBegin()
                frameOrigin = frame.origin
                return
            }
        }
        if isUserDragging && event.type == .leftMouseDragged {
            let point = DragCoordinates.screenPoint(event)
            setFrameOrigin(NSPoint(x: frameOrigin.x + point.x - mouseOrigin.x, y: frameOrigin.y + point.y - mouseOrigin.y))
            return
        }
        if isUserDragging && event.type == .leftMouseUp {
            isUserDragging = false
            onUserDragEnd(hypot(frame.minX - frameOrigin.x, frame.minY - frameOrigin.y) > 3)
            return
        }
        super.sendEvent(event)
    }
}

private final class HandlePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }
}

final class WidgetHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { true }
}

struct DrawerGeometry {
    static func floatingFrame(_ frame: NSRect, in visible: NSRect) -> NSRect {
        let width = min(frame.width, visible.width), height = min(frame.height, visible.height)
        return NSRect(x: min(max(frame.minX, visible.minX), visible.maxX - width), y: min(max(frame.minY, visible.minY), visible.maxY - height), width: width, height: height)
    }
    static func handle(for drawer: NSRect, edge: DockEdge) -> NSRect {
        switch edge {
        case .right: return NSRect(x: drawer.maxX, y: drawer.midY - 60, width: 12, height: 120)
        case .left: return NSRect(x: drawer.minX - 12, y: drawer.midY - 60, width: 12, height: 120)
        case .top: return NSRect(x: drawer.midX - 60, y: drawer.maxY, width: 120, height: 12)
        }
    }
    static func drawer(for handle: NSRect, size: NSSize, edge: DockEdge) -> NSRect {
        switch edge {
        case .right: return NSRect(x: handle.minX - size.width, y: handle.midY - size.height / 2, width: size.width, height: size.height)
        case .left: return NSRect(x: handle.maxX, y: handle.midY - size.height / 2, width: size.width, height: size.height)
        case .top: return NSRect(x: handle.midX - size.width / 2, y: handle.minY - size.height, width: size.width, height: size.height)
        }
    }
    static func frames(in visible: NSRect, windowSize: NSSize, anchor: NSPoint? = nil, edge: DockEdge = .right) -> (trigger: NSRect, drawer: NSRect) {
        let width = min(windowSize.width, max(0, visible.width - (edge == .top ? 0 : 12)))
        let height = min(windowSize.height, max(0, visible.height - (edge == .top ? 12 : 0)))
        let point: NSPoint
        if let anchor { point = anchor }
        else {
            switch edge {
            case .right: point = NSPoint(x: visible.maxX - 6, y: visible.midY)
            case .left: point = NSPoint(x: visible.minX + 6, y: visible.midY)
            case .top: point = NSPoint(x: visible.midX, y: visible.maxY - 6)
            }
        }
        let raw: NSRect
        switch edge {
        case .right: raw = NSRect(x: point.x - 6 - width, y: point.y - height / 2, width: width, height: height)
        case .left: raw = NSRect(x: point.x + 6, y: point.y - height / 2, width: width, height: height)
        case .top: raw = NSRect(x: point.x - width / 2, y: point.y - 6 - height, width: width, height: height)
        }
        let minX = visible.minX + (edge == .left ? 12 : 0)
        let maxX = visible.maxX - width - (edge == .right ? 12 : 0)
        let maxY = visible.maxY - height - (edge == .top ? 12 : 0)
        let drawer = NSRect(x: min(max(raw.minX, minX), maxX), y: min(max(raw.minY, visible.minY), maxY), width: width, height: height)
        return (handle(for: drawer, edge: edge), drawer)
    }
    static func dropEdge(frame: NSRect, in visible: NSRect, current: DockEdge) -> DockEdge? {
        let candidates: [(DockEdge, CGFloat)] = [
            (.top, max(0, visible.maxY - frame.maxY)),
            (.right, max(0, visible.maxX - frame.maxX)),
            (.left, max(0, frame.minX - visible.minX))
        ]
        let nearby = candidates.filter { $0.1 <= 28 }
        // Preserve the current side at a corner unless another side is clearly closer.
        if let old = nearby.first(where: { $0.0 == current }), let closest = nearby.min(by: { $0.1 < $1.1 }), old.1 <= closest.1 + 8 { return current }
        return nearby.min(by: { $0.1 < $1.1 })?.0
    }
    static func dropEdge(point: NSPoint, in visible: NSRect, current: DockEdge) -> DockEdge? {
        let candidates: [(DockEdge, CGFloat)] = [(.top, abs(visible.maxY - point.y)), (.right, abs(visible.maxX - point.x)), (.left, abs(point.x - visible.minX))]
        let nearby = candidates.filter { $0.1 <= 28 }
        if let old = nearby.first(where: { $0.0 == current }), let closest = nearby.min(by: { $0.1 < $1.1 }), old.1 <= closest.1 + 8 { return current }
        return nearby.min(by: { $0.1 < $1.1 })?.0
    }
    static func snapped(_ anchor: NSPoint, edge: DockEdge, in visible: NSRect) -> NSPoint {
        switch edge {
        case .right: return NSPoint(x: visible.maxX - 6, y: anchor.y)
        case .left: return NSPoint(x: visible.minX + 6, y: anchor.y)
        case .top: return NSPoint(x: anchor.x, y: visible.maxY - 6)
        }
    }
}

private final class HandleDragView: NSView {
    var begin: () -> Void = {}
    var finish: (Bool) -> Void = { _ in }
    var open: () -> Void = {}
    var dock: (DockEdge) -> Void = { _ in }
    private var mouseOrigin = NSPoint.zero
    private var frameOrigin = NSPoint.zero
    override init(frame rect: NSRect) {
        super.init(frame: rect)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(L("Pipit展示条，可拖动到顶部、左侧或右侧"))
        setAccessibilityHelp(L("拖动调整停靠位置，悬停展开"))
    }
    func refreshLocalization() {
        setAccessibilityLabel(L("Pipit展示条，可拖动到顶部、左侧或右侧"))
        setAccessibilityHelp(L("拖动调整停靠位置，悬停展开"))
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        mouseOrigin = DragCoordinates.screenPoint(event)
        frameOrigin = window.frame.origin
        begin()
    }
    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let point = DragCoordinates.screenPoint(event)
        window.setFrameOrigin(NSPoint(x: frameOrigin.x + point.x - mouseOrigin.x, y: frameOrigin.y + point.y - mouseOrigin.y))
    }
    override func mouseUp(with event: NSEvent) {
        guard let window else { return }
        finish(hypot(window.frame.minX - frameOrigin.x, window.frame.minY - frameOrigin.y) > 3)
    }
    override func accessibilityPerformPress() -> Bool { open(); return true }
    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        for (title, edge) in [(L("停靠到顶部"), DockEdge.top), (L("停靠到左侧"), .left), (L("停靠到右侧"), .right)] {
            let item = menu.addItem(withTitle: title, action: #selector(selectDock(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = edge.rawValue
        }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
    @objc private func selectDock(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let edge = DockEdge(rawValue: raw) { dock(edge) }
    }
}

private struct HandleDragSurface: NSViewRepresentable {
    let begin: () -> Void
    let finish: (Bool) -> Void
    let open: () -> Void
    let dock: (DockEdge) -> Void
    func makeNSView(context: Context) -> HandleDragView { HandleDragView(frame: .zero) }
    func updateNSView(_ view: HandleDragView, context: Context) { view.begin = begin; view.finish = finish; view.open = open; view.dock = dock; view.refreshLocalization() }
}
private final class HandlePresentation: ObservableObject { @Published var edge: DockEdge = .right }
private struct EdgeHandle: View {
    @ObservedObject private var localization = AppLocalization.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var presentation: HandlePresentation
    @State private var hovering = false
    let open: () -> Void
    let hover: (Bool) -> Void
    let beginDrag: () -> Void
    let finishDrag: (Bool) -> Void
    let dock: (DockEdge) -> Void
    var body: some View {
        let colors = QuotaTheme.colors(scheme)
        let horizontal = presentation.edge == .top
        ZStack {
            RoundedRectangle(cornerRadius: 6).fill(colors.backgroundCard)
            Capsule().fill(colors.accent).frame(width: horizontal ? (hovering ? 54 : 44) : (hovering ? 5 : 4), height: horizontal ? (hovering ? 5 : 4) : (hovering ? 54 : 44))
        }
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(colors.border, lineWidth: 1))
        .overlay(HandleDragSurface(begin: beginDrag, finish: finishDrag, open: open, dock: dock))
        .onHover { inside in
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { hovering = inside }
            hover(inside)
        }
    }
}

final class EdgeDrawerController: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let handle: NSPanel
    private let presentation = HandlePresentation()
    private var ticker: Timer?
    private var screenObserver: NSObjectProtocol?
    private var menuObservers: [NSObjectProtocol] = []
    private var menuTracking = MenuTrackingState()
    private var screenID: NSNumber?
    private var relativeAnchor: NSPoint?
    private var floatingCenter: NSPoint?
    private(set) var edge: DockEdge = .right
    private var movingProgrammatically = false
    private var draggingHandle = false
    private var draggingWindow = false
    var isDragging: Bool { draggingHandle || draggingWindow }
    var canResizeContent: Bool { !isDragging && !transitioning }
    private var lastInside = Date()
    private var keepOpenUntil = Date.distantPast
    private var hoverBegan: Date?
    private var drawerFrame = NSRect.zero
    private var transitioning = false
    private var transitionID = UUID()
    private var waitForPointerExit = false
    private var behavior: WindowBehavior
    var enabled: Bool { behavior.autoHide }
    var usesEdgePresentation: Bool { behavior.autoHide && behavior.docked }
    var pinned: Bool { behavior.pinned }
    private(set) var expanded = false
    var onBehaviorChange: ((WindowBehavior) -> Void)?

    init(window: NSWindow) {
        self.window = window
        let defaults = UserDefaults.standard
        behavior = WindowBehavior(autoHide: defaults.object(forKey: "rightEdgeAutoHide") as? Bool ?? true, pinned: defaults.object(forKey: "windowPinnedOpen") as? Bool ?? false)
        handle = HandlePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        screenID = defaults.object(forKey: "drawerScreenID") as? NSNumber
        if let x = defaults.object(forKey: "drawerAnchorX") as? Double, let y = defaults.object(forKey: "drawerAnchorY") as? Double { relativeAnchor = NSPoint(x: x, y: y) }
        if let x = defaults.object(forKey: "floatingCenterX") as? Double, let y = defaults.object(forKey: "floatingCenterY") as? Double { floatingCenter = NSPoint(x: x, y: y) }
        behavior.docked = defaults.object(forKey: "drawerIsDocked") as? Bool ?? true
        edge = DockEdge(rawValue: defaults.string(forKey: "drawerDockEdge") ?? "") ?? ((defaults.object(forKey: "drawerHandleOnRight") as? Bool ?? true) ? .right : .left)
        presentation.edge = edge
        handle.title = L("Pipit展示条")
        handle.isReleasedWhenClosed = false
        handle.level = .floating
        handle.isOpaque = false
        handle.backgroundColor = .clear
        handle.hasShadow = false
        handle.hidesOnDeactivate = false
        handle.isMovable = false
        handle.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        handle.contentView = NSHostingView(rootView: EdgeHandle(presentation: presentation, open: { [weak self] in self?.reveal(grace: 3, focus: true) }, hover: { [weak self] inside in
            guard let self, !self.expanded, !self.isDragging else { return }
            self.hoverBegan = inside ? (self.hoverBegan ?? Date()) : nil
        }, beginDrag: { [weak self] in self?.beginHandleDrag() }, finishDrag: { [weak self] moved in self?.finishHandleDrag(moved: moved) }, dock: { [weak self] edge in self?.dock(to: edge) }))
        window.delegate = self
        handle.delegate = self
        if let draggable = window as? DrawerWindow {
            draggable.onUserDragBegin = { [weak self] in self?.beginWindowDrag() }
            draggable.onUserDragEnd = { [weak self] moved in self?.finishWindowDrag(moved: moved) }
        }
        if screenID == nil { screenID = screen(containing: NSEvent.mouseLocation)?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber }
        if defaults.object(forKey: "drawerIsDocked") == nil, let relativeAnchor, let screen = targetScreen {
            let visible = screen.visibleFrame
            let anchor = NSPoint(x: visible.minX + relativeAnchor.x * visible.width, y: visible.minY + relativeAnchor.y * visible.height)
            let old = DrawerGeometry.frames(in: visible, windowSize: window.frame.size, anchor: anchor, edge: edge)
            let atEdge: Bool
            switch edge {
            case .top: atEdge = abs(old.trigger.maxY - visible.maxY) < 2
            case .left: atEdge = abs(old.trigger.minX - visible.minX) < 2
            case .right: atEdge = abs(old.trigger.maxX - visible.maxX) < 2
            }
            behavior.docked = atEdge
            if !atEdge { rememberFloating(old.drawer, screen: screen) }
        }
        reposition()
        menuObservers = [
            NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] note in
                guard let self, let menu = note.object as? NSMenu else { return }
                self.menuTracking.begin(menu)
                self.lastInside = Date()
            },
            NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] note in
                guard let self, let menu = note.object as? NSMenu else { return }
                self.menuTracking.end(menu)
                self.lastInside = Date()
                self.keepOpenUntil = Date().addingTimeInterval(0.7)
            }
        ]
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.reposition() }
        let timer = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in self?.checkPointer() }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }
    func refreshLocalization() {
        handle.title = L("Pipit展示条")
        func update(_ view: NSView) {
            (view as? HandleDragView)?.refreshLocalization()
            view.subviews.forEach(update)
        }
        if let content = handle.contentView { update(content) }
    }
    private var targetScreen: NSScreen? {
        NSScreen.screens.first(where: { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber == screenID }) ?? NSScreen.main ?? NSScreen.screens.first
    }
    private func screen(containing point: NSPoint) -> NSScreen? { NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? targetScreen }
    private func setAnchor(_ point: NSPoint, screen: NSScreen) {
        let visible = screen.visibleFrame
        screenID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        relativeAnchor = NSPoint(x: (point.x - visible.minX) / max(1, visible.width), y: (point.y - visible.minY) / max(1, visible.height))
    }
    private func savePlacement() {
        guard let screen = targetScreen else { return }
        if behavior.docked { setAnchor(NSPoint(x: handle.frame.midX, y: handle.frame.midY), screen: screen) }
        else { rememberFloating(drawerFrame, screen: screen) }
        let defaults = UserDefaults.standard
        defaults.set(screenID, forKey: "drawerScreenID")
        if let relativeAnchor {
            defaults.set(relativeAnchor.x, forKey: "drawerAnchorX")
            defaults.set(relativeAnchor.y, forKey: "drawerAnchorY")
        }
        if let floatingCenter {
            defaults.set(floatingCenter.x, forKey: "floatingCenterX")
            defaults.set(floatingCenter.y, forKey: "floatingCenterY")
        }
        defaults.set(behavior.docked, forKey: "drawerIsDocked")
        defaults.set(edge.rawValue, forKey: "drawerDockEdge")
    }
    private func rememberFloating(_ frame: NSRect, screen: NSScreen) {
        let visible = screen.visibleFrame
        screenID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        floatingCenter = NSPoint(x: (frame.midX - visible.minX) / max(1, visible.width), y: (frame.midY - visible.minY) / max(1, visible.height))
    }
    func selectScreenUnderMouse() { dock(to: edge) }
    func dock(to newEdge: DockEdge) {
        guard !isDragging else { return }
        if !enabled { setEnabled(true) }
        stopMotionForDrag()
        behavior.docked = true
        publishBehavior()
        edge = newEdge
        presentation.edge = edge
        screenID = screen(containing: NSEvent.mouseLocation)?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        relativeAnchor = nil
        reposition()
        savePlacement()
        reveal(grace: 3, focus: true)
    }
    func setEnabled(_ value: Bool) {
        guard enabled != value else { return }
        behavior.autoHide = value
        publishBehavior()
        if value {
            guard let screen = screen(containing: NSPoint(x: window.frame.midX, y: window.frame.midY)) else { return }
            let drop = DrawerGeometry.dropEdge(frame: window.frame, in: screen.visibleFrame, current: edge)
            behavior.docked = drop != nil
            if let drop {
                edge = drop; presentation.edge = edge
                let raw = DrawerGeometry.handle(for: window.frame, edge: edge)
                setAnchor(DrawerGeometry.snapped(NSPoint(x: raw.midX, y: raw.midY), edge: edge, in: screen.visibleFrame), screen: screen)
            } else { rememberFloating(window.frame, screen: screen) }
            publishBehavior()
            reposition()
            savePlacement()
            reveal(grace: 2)
        } else {
            let visibleFrame = expanded ? window.frame : drawerFrame
            stopMotionForDrag()
            behavior.docked = false
            handle.orderOut(nil)
            expanded = true
            movingProgrammatically = true
            window.setFrame(visibleFrame, display: true)
            movingProgrammatically = false
            window.ignoresMouseEvents = false
            window.alphaValue = 1
            (window as? DrawerWindow)?.permitsDrawerMotion = false
            window.deminiaturize(nil)
            window.orderFrontRegardless()
            drawerFrame = visibleFrame
            if let screen = screen(containing: NSPoint(x: visibleFrame.midX, y: visibleFrame.midY)) { rememberFloating(visibleFrame, screen: screen) }
            publishBehavior()
            savePlacement()
        }
    }
    private func publishBehavior() {
        UserDefaults.standard.set(enabled, forKey: "rightEdgeAutoHide")
        UserDefaults.standard.set(pinned, forKey: "windowPinnedOpen")
        window.level = behavior.floatsAboveApps ? .floating : .normal
        onBehaviorChange?(behavior)
    }
    func setPinned(_ value: Bool) {
        guard pinned != value else { return }
        behavior.pinned = value
        publishBehavior()
        if value { reveal() }
        else { lastInside = Date(); keepOpenUntil = Date().addingTimeInterval(0.45) }
    }
    func reposition() {
        guard !isDragging, let screen = targetScreen else { return }
        let visible = screen.visibleFrame
        if !usesEdgePresentation {
            handle.orderOut(nil)
            if let floatingCenter {
                let center = NSPoint(x: visible.minX + floatingCenter.x * visible.width, y: visible.minY + floatingCenter.y * visible.height)
                drawerFrame = DrawerGeometry.floatingFrame(NSRect(x: center.x - window.frame.width / 2, y: center.y - window.frame.height / 2, width: window.frame.width, height: window.frame.height), in: visible)
                if !transitioning {
                    movingProgrammatically = true
                    window.setFrame(drawerFrame, display: expanded)
                    movingProgrammatically = false
                }
            } else { drawerFrame = window.frame }
            (window as? DrawerWindow)?.permitsDrawerMotion = true
            window.level = behavior.floatsAboveApps ? .floating : .normal
            return
        }
        let point = relativeAnchor.map { NSPoint(x: visible.minX + $0.x * visible.width, y: visible.minY + $0.y * visible.height) }
        let frames = DrawerGeometry.frames(in: visible, windowSize: window.frame.size, anchor: point, edge: edge)
        drawerFrame = frames.drawer
        movingProgrammatically = true
        defer { movingProgrammatically = false }
        handle.setFrame(frames.trigger, display: true)
        handle.orderFrontRegardless()
        (window as? DrawerWindow)?.permitsDrawerMotion = true
        if !transitioning { window.setFrame(drawerFrame, display: expanded) }
        window.level = behavior.floatsAboveApps ? .floating : .normal
    }
    private func stopMotionForDrag() {
        let actual = window.frame
        transitionID = UUID()
        transitioning = false
        hoverBegan = nil
        waitForPointerExit = false
        movingProgrammatically = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            window.animator().setFrame(actual, display: true)
            window.animator().alphaValue = expanded ? 1 : 0
        }
        if expanded { drawerFrame = actual }
        else { window.orderOut(nil) }
        movingProgrammatically = false
        lastInside = Date()
    }
    private func beginHandleDrag() {
        draggingHandle = true
        stopMotionForDrag()
    }
    private func beginWindowDrag() {
        draggingWindow = true
        stopMotionForDrag()
        handle.orderOut(nil)
    }
    func windowDidMove(_ notification: Notification) {
        guard !movingProgrammatically, !transitioning else { return }
        if notification.object as? NSWindow === handle, draggingHandle {
            // During a gesture, translate only. Do not clamp, snap, flip sides, or save.
            drawerFrame = DrawerGeometry.drawer(for: handle.frame, size: window.frame.size, edge: edge)
            if expanded {
                movingProgrammatically = true
                window.setFrame(drawerFrame, display: true)
                movingProgrammatically = false
            }
        } else if notification.object as? NSWindow === window, draggingWindow {
            drawerFrame = window.frame
        }
    }
    private func finishHandleDrag(moved: Bool) {
        guard draggingHandle else { return }
        if !moved {
            draggingHandle = false
            reveal(grace: 3, focus: true)
            return
        }
        let point = NSPoint(x: handle.frame.midX, y: handle.frame.midY)
        if let screen = screen(containing: point) {
            let drop = DrawerGeometry.dropEdge(point: point, in: screen.visibleFrame, current: edge)
            behavior.docked = drop != nil
            if let drop { edge = drop }
            presentation.edge = edge
            let anchor = drop == nil ? point : DrawerGeometry.snapped(point, edge: edge, in: screen.visibleFrame)
            setAnchor(anchor, screen: screen)
            if drop == nil {
                let raw = DrawerGeometry.drawer(for: handle.frame, size: window.frame.size, edge: edge)
                drawerFrame = DrawerGeometry.floatingFrame(raw, in: screen.visibleFrame)
                rememberFloating(drawerFrame, screen: screen)
                expanded = true
            }
        }
        draggingHandle = false
        finishPlacement()
    }
    private func finishWindowDrag(moved: Bool) {
        guard draggingWindow else { return }
        let raw = window.frame
        if let screen = screen(containing: NSPoint(x: raw.midX, y: raw.midY)) {
            let drop = enabled && (moved || behavior.docked) ? DrawerGeometry.dropEdge(frame: raw, in: screen.visibleFrame, current: edge) : nil
            behavior.docked = drop != nil
            if let drop { edge = drop }
            presentation.edge = edge
            let h = DrawerGeometry.handle(for: raw, edge: edge)
            let point = NSPoint(x: h.midX, y: h.midY)
            setAnchor(drop == nil ? point : DrawerGeometry.snapped(point, edge: edge, in: screen.visibleFrame), screen: screen)
            if drop == nil {
                drawerFrame = DrawerGeometry.floatingFrame(raw, in: screen.visibleFrame)
                rememberFloating(drawerFrame, screen: screen)
                expanded = true
            }
        }
        draggingWindow = false
        finishPlacement()
    }
    private func finishPlacement() {
        publishBehavior()
        reposition()
        savePlacement()
        if !usesEdgePresentation {
            window.ignoresMouseEvents = false
            window.alphaValue = 1
            window.orderFrontRegardless()
        }
        lastInside = Date()
        keepOpenUntil = Date().addingTimeInterval(0.7)
    }
    private var tuckedFrame: NSRect {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let screen = targetScreen else { return drawerFrame }
        let visible = screen.visibleFrame
        let atEdge: Bool
        let shift: NSSize
        let destination: NSRect
        switch edge {
        case .right:
            atEdge = abs(handle.frame.maxX - visible.maxX) < 2
            shift = NSSize(width: 12, height: 0)
            destination = drawerFrame.offsetBy(dx: screen.frame.maxX + 12 - drawerFrame.minX, dy: 0)
        case .left:
            atEdge = abs(handle.frame.minX - visible.minX) < 2
            shift = NSSize(width: -12, height: 0)
            destination = drawerFrame.offsetBy(dx: screen.frame.minX - drawerFrame.width - 12 - drawerFrame.minX, dy: 0)
        case .top:
            atEdge = abs(handle.frame.maxY - visible.maxY) < 2
            shift = NSSize(width: 0, height: 12)
            // Keep the animation below the menu bar and notch; fade upwards within this screen.
            destination = drawerFrame.offsetBy(dx: 0, dy: 12)
        }
        let neighbor = NSScreen.screens.contains { $0 !== screen && $0.frame.intersects(destination) }
        return atEdge && !neighbor ? destination : drawerFrame.offsetBy(dx: shift.width, dy: shift.height)
    }
    private func animate(to frame: NSRect, opacity: CGFloat, opening: Bool, completion: @escaping () -> Void) {
        let id = UUID()
        transitionID = id
        transitioning = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.12 : (opening ? 0.28 : 0.22)
            context.timingFunction = opening ? CAMediaTimingFunction(controlPoints: 0.24, 1, 0.4, 1) : CAMediaTimingFunction(controlPoints: 0.3, 0, 0.6, 0.6)
            window.animator().setFrame(frame, display: true)
            window.animator().alphaValue = opacity
        } completionHandler: { [weak self] in
            guard let self, self.transitionID == id else { return }
            self.transitioning = false
            completion()
        }
    }
    func reveal(grace: TimeInterval = 0, focus: Bool = false) {
        guard !isDragging else { return }
        if usesEdgePresentation {
            let wasExpanded = expanded
            expanded = true
            waitForPointerExit = false
            hoverBegan = nil
            lastInside = Date()
            keepOpenUntil = max(keepOpenUntil, Date().addingTimeInterval(max(grace, 0.35)))
            reposition()
            window.ignoresMouseEvents = false
            if !wasExpanded {
                if !window.isVisible {
                    movingProgrammatically = true
                    window.setFrame(tuckedFrame, display: false)
                    window.alphaValue = 0
                    movingProgrammatically = false
                }
                window.orderFrontRegardless()
                animate(to: drawerFrame, opacity: 1, opening: true) { [weak self] in self?.reposition() }
            }
        }
        else {
            expanded = true
            reposition()
            window.alphaValue = 1
            window.ignoresMouseEvents = false
        }
        window.deminiaturize(nil)
        window.orderFrontRegardless()
        if focus { (window as? DrawerWindow)?.focusForInteraction() }
    }
    func collapse(manual: Bool = false) {
        if !usesEdgePresentation {
            if manual { expanded = false; window.orderOut(nil) }
            return
        }
        guard enabled, expanded, !isDragging, window.attachedSheet == nil, NSApp.modalWindow == nil, manual || (behavior.automaticallyHides && !menuTracking.active) else { return }
        if manual && pinned { behavior.prepareManualCollapse(); publishBehavior() }
        expanded = false
        waitForPointerExit = manual
        hoverBegan = nil
        window.ignoresMouseEvents = true
        animate(to: tuckedFrame, opacity: 0, opening: false) { [weak self] in
            guard let self, !self.expanded else { return }
            self.window.orderOut(nil)
        }
        handle.orderFrontRegardless()
    }
    private func checkPointer() {
        guard usesEdgePresentation, !isDragging else { return }
        if !handle.isVisible { reposition() }
        guard behavior.automaticallyHides else { return }
        let point = NSEvent.mouseLocation
        let inHandle = handle.frame.contains(point)
        if !expanded {
            if waitForPointerExit && !inHandle {
                if !drawerFrame.insetBy(dx: -14, dy: -10).contains(point) { waitForPointerExit = false }
                return
            }
            if inHandle || (transitioning && drawerFrame.contains(point)) {
                if transitioning { reveal() }
                else {
                    hoverBegan = hoverBegan ?? Date()
                    if Date().timeIntervalSince(hoverBegan!) >= 0.08 { reveal() }
                }
            } else { hoverBegan = nil }
            return
        }
        if menuTracking.active || window.attachedSheet != nil || NSApp.modalWindow != nil || inHandle || drawerFrame.insetBy(dx: -14, dy: -10).contains(point) { lastInside = Date(); return }
        if Date() > keepOpenUntil && Date().timeIntervalSince(lastInside) >= 0.45 { collapse() }
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        collapse(manual: true)
        return false
    }
    deinit {
        ticker?.invalidate()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        menuObservers.forEach { NotificationCenter.default.removeObserver($0) }
    }
}
