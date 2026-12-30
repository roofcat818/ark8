import SwiftUI
import os
import KODECore

enum KODESignpost {
    private static let log = OSLog(subsystem: "app.kode.messenger", category: "timing")

    static func event(_ name: StaticString) {
        os_signpost(.event, log: log, name: name)
        CallDiagnosticLog.shared.record("timing", detail: "\(name)")
    }
}

enum KODEMotion {
    /// Tight, low-bounce springs. Every transition stays in the 150–250 ms band.
    static let snap = Animation.spring(response: 0.20, dampingFraction: 0.88, blendDuration: 0.04)
    static let crisp = Animation.spring(response: 0.18, dampingFraction: 0.92, blendDuration: 0.02)
    static let fade = Animation.easeOut(duration: 0.18)
    static let dissolve = Animation.easeIn(duration: 0.22)
    static let press = Animation.spring(response: 0.18, dampingFraction: 0.92, blendDuration: 0.02)
}

struct SnappyAppear: ViewModifier {
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 8)
            .onAppear {
                withAnimation(KODEMotion.snap) { shown = true }
            }
    }
}

extension View {
    func snappyAppear() -> some View {
        modifier(SnappyAppear())
    }
}
