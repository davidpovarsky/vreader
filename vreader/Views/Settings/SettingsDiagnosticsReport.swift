import Core
import Foundation

/// Supplies the feedback screen's report: only the OS version and this app's build.
/// The user reads it and may share the file themselves. Nothing is sent from here,
/// and states the app does not check stay "unknown".
@MainActor
final class SettingsDiagnosticsReport: HostDiagnosticsAdapter {
    /// The feedback screen holds its adapter weakly while a report is on screen.
    static let shared = SettingsDiagnosticsReport()

    func snapshot() -> HostDiagnosticsSnapshot {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        return HostDiagnosticsSnapshot(
            os: .init(major: UInt16(clamping: system.majorVersion),
                      minor: UInt16(clamping: system.minorVersion),
                      patch: UInt16(clamping: system.patchVersion)),
            build: Self.build(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
        )
    }

    static func build(_ raw: String?) -> UInt32 { raw.flatMap(UInt32.init) ?? 0 }
}
