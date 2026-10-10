import AppKit
import SwiftUI

/// Custom transparent, non-activating floating NSPanel for the Dynamic Notch HUD.
public final class DynamicNotchPanel: NSPanel {
    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        self.level = .statusBar + 1
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = false
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        self.isMovableByWindowBackground = false
        self.becomesKeyOnlyIfNeeded = true
        self.acceptsMouseMovedEvents = true
        self.hidesOnDeactivate = false
    }

    public override var canBecomeKey: Bool {
        // Allows interactive SwiftUI controls (language pills, buttons) to receive input
        return true
    }

    public override var canBecomeMain: Bool {
        return false
    }
}

/// Custom hosting view that only intercepts clicks within the active visible notch shape,
/// letting clicks on transparent areas pass straight through to background windows and desktop.
public final class NotchHostingView<Content: View>: NSHostingView<Content> {
    public var activeShapeRect: CGRect = .zero

    public override func hitTest(_ point: NSPoint) -> NSView? {
        if !activeShapeRect.isEmpty {
            let hitRect = isFlipped ? activeShapeRect : CGRect(
                x: activeShapeRect.origin.x,
                y: bounds.height - activeShapeRect.maxY,
                width: activeShapeRect.width,
                height: activeShapeRect.height
            )
            if !hitRect.contains(point) {
                return nil
            }
        }
        return super.hitTest(point)
    }
}

/// Window controller coordinating the in-notch Dynamic Island HUD lifecycle and geometry.
@MainActor
public final class NotchWindowController: NSObject, ObservableObject {
    public private(set) var panel: DynamicNotchPanel?
    private weak var hostingView: NotchHostingView<DynamicNotchView>?

    private let transcriptionManager: TranscriptionManager
    private let audioCaptureManager: AudioCaptureManager

    public init(
        transcriptionManager: TranscriptionManager,
        audioCaptureManager: AudioCaptureManager
    ) {
        self.transcriptionManager = transcriptionManager
        self.audioCaptureManager = audioCaptureManager
        super.init()

        setupPanel()
        setupScreenNotifications()
    }

    /// Creates and positions the transparent NSPanel hosting the in-notch SwiftUI view
    private func setupPanel() {
        let geometry = NotchGeometryHelper.shared.detectNotch()
        let containerFrame = NotchGeometryHelper.shared.computeHUDContainerFrame(geometry: geometry)

        let panel = DynamicNotchPanel(contentRect: containerFrame)

        var notchViewHosting: NotchHostingView<DynamicNotchView>?

        let rootView = DynamicNotchView(
            transcriptionManager: transcriptionManager,
            audioCaptureManager: audioCaptureManager,
            hasHardwareNotch: geometry.hasHardwareNotch,
            physicalNotchWidth: geometry.physicalNotchRect.width,
            physicalNotchHeight: geometry.safeAreaTopInset > 0 ? geometry.safeAreaTopInset : 32,
            onFrameUpdated: { shapeRect in
                notchViewHosting?.activeShapeRect = shapeRect
            }
        )


        let hosting = NotchHostingView(rootView: rootView)
        hosting.frame = NSRect(origin: .zero, size: containerFrame.size)
        hosting.autoresizingMask = [.width, .height]
        notchViewHosting = hosting
        self.hostingView = hosting

        panel.contentView = hosting
        panel.orderFrontRegardless()

        self.panel = panel
    }

    private func setupScreenNotifications() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.relayoutForCurrentScreen()
            }
        }
    }

    /// Repositions the container panel when displays change
    public func relayoutForCurrentScreen() {
        guard let panel = panel else { return }
        let geometry = NotchGeometryHelper.shared.detectNotch(for: panel.screen)
        let containerFrame = NotchGeometryHelper.shared.computeHUDContainerFrame(geometry: geometry)
        panel.setFrame(containerFrame, display: true, animate: false)
    }

    public func setVisibility(_ visible: Bool) {
        if visible {
            panel?.orderFrontRegardless()
        } else {
            panel?.orderOut(nil)
        }
    }
}
