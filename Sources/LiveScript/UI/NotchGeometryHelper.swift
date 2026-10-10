import AppKit

/// Model representing screen notch geometry and computed HUD frame dimensions.
public struct NotchGeometry: Sendable {
    public let hasHardwareNotch: Bool
    public let physicalNotchRect: CGRect
    public let screenFrame: CGRect
    public let safeAreaTopInset: CGFloat

    public init(
        hasHardwareNotch: Bool,
        physicalNotchRect: CGRect,
        screenFrame: CGRect,
        safeAreaTopInset: CGFloat
    ) {
        self.hasHardwareNotch = hasHardwareNotch
        self.physicalNotchRect = physicalNotchRect
        self.screenFrame = screenFrame
        self.safeAreaTopInset = safeAreaTopInset
    }
}

/// Helper to accurately compute Apple hardware notch dimensions and screen coordinates.
public final class NotchGeometryHelper: Sendable {
    public static let shared = NotchGeometryHelper()

    private init() {}


    /// Detects notch existence and computes physical hardware notch geometry for the given screen (or primary screen).
    public func detectNotch(for targetScreen: NSScreen? = nil) -> NotchGeometry {
        let screen = targetScreen ?? NSScreen.main ?? NSScreen.screens.first!
        let screenFrame = screen.frame
        let topInset = screen.safeAreaInsets.top

        // If top safe area inset > 0 and auxiliary areas exist, the screen possesses an Apple hardware notch
        if topInset > 0,
           let leftArea = screen.auxiliaryTopLeftArea,
           let rightArea = screen.auxiliaryTopRightArea,
           rightArea.minX > leftArea.maxX {

            let notchWidth = rightArea.minX - leftArea.maxX
            let notchX = leftArea.maxX
            let notchY = screenFrame.maxY - topInset

            let physicalRect = CGRect(
                x: notchX,
                y: notchY,
                width: notchWidth,
                height: topInset
            )

            return NotchGeometry(
                hasHardwareNotch: true,
                physicalNotchRect: physicalRect,
                screenFrame: screenFrame,
                safeAreaTopInset: topInset
            )
        } else {
            // Un-notched screen (External Pro Display, Studio Display, or older MacBook)
            // Default virtual notch pill dimensions
            let defaultPillWidth: CGFloat = 210
            let defaultPillHeight: CGFloat = 32
            let pillX = screenFrame.midX - (defaultPillWidth / 2.0)
            let menuBarBottom = screen.visibleFrame.maxY
            let pillY = max(menuBarBottom - defaultPillHeight - 12, screenFrame.maxY - 44 - 12)

            let virtualRect = CGRect(
                x: pillX,
                y: pillY,
                width: defaultPillWidth,
                height: defaultPillHeight
            )

            return NotchGeometry(
                hasHardwareNotch: false,
                physicalNotchRect: virtualRect,
                screenFrame: screenFrame,
                safeAreaTopInset: 0
            )
        }
    }

    /// Computes a generous container window frame anchored to the top of the display over the notch.
    /// This allows all in-notch states (compact capsule, active island, and expanded onboarding/command sheet)
    /// to animate with pure SwiftUI spring physics without requiring OS-level window frame resizing.
    public func computeHUDContainerFrame(geometry: NotchGeometry) -> CGRect {
        let screenFrame = geometry.screenFrame
        let containerWidth: CGFloat = 700
        let containerHeight: CGFloat = 520

        let originX: CGFloat
        let originY: CGFloat

        if geometry.hasHardwareNotch {
            originX = geometry.physicalNotchRect.midX - (containerWidth / 2.0)
            originY = screenFrame.maxY - containerHeight
        } else {
            originX = screenFrame.midX - (containerWidth / 2.0)
            let menuBarBottom = geometry.screenFrame.maxY - 28
            originY = menuBarBottom - containerHeight
        }

        return CGRect(
            x: originX,
            y: originY,
            width: containerWidth,
            height: containerHeight
        )
    }
}
