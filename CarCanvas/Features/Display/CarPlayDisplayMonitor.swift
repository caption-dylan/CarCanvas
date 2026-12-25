import Foundation
import Combine
import UIKit

/// Best-effort discovery of an external display exposed to ordinary iOS apps.
/// iOS does not guarantee that a CarPlay head unit is surfaced as a UIScreen.
@MainActor
final class CarPlayDisplayMonitor: ObservableObject {
    struct DisplayInfo: Equatable {
        let pixelWidth: Int
        let pixelHeight: Int
        let pointWidth: Int
        let pointHeight: Int
        let scale: CGFloat
        let isNativeResolution: Bool
    }

    @Published private(set) var displays: [DisplayInfo] = []
    @Published private(set) var lastChecked = Date()

    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        for name in [UIScreen.didConnectNotification, UIScreen.didDisconnectNotification, UIScreen.modeDidChangeNotification,
                     UIApplication.didBecomeActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            })
        }
        refresh()
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    func refresh() {
        // Only report non-main screens. Never infer a CarPlay resolution from
        // the iPhone screen or from wallpaper-cache bitmap dimensions.
        let external = UIScreen.screens.filter { $0 != UIScreen.main }
        displays = external.compactMap { screen in
            let native = screen.nativeBounds.size
            let mode = screen.currentMode?.size ?? native
            let pixelWidth = Int(mode.width.rounded())
            let pixelHeight = Int(mode.height.rounded())
            let pointWidth = Int(screen.bounds.width.rounded())
            let pointHeight = Int(screen.bounds.height.rounded())
            guard pixelWidth > 0, pixelHeight > 0, pointWidth > 0, pointHeight > 0 else { return nil }
            return DisplayInfo(pixelWidth: pixelWidth, pixelHeight: pixelHeight,
                               pointWidth: pointWidth, pointHeight: pointHeight,
                               scale: screen.scale,
                               isNativeResolution: mode == native)
        }
        lastChecked = Date()
    }
}
