import AI_Hanlin
import Foundation
import Testing
@testable import vreader

@Suite("Navon open status")
struct NavonAccessTests {
    @Test func realFailuresKeepTheirCause() {
        func status(_ error: any Error) -> NavonOpenStatus { .afterFailure(error) }
        #expect(status(HanlinApplicationError.noChatModelReady) == .modelNeeded)
        #expect(status(HanlinApplicationError.conversationNotFound(UUID())) == .failed(.conversationMissing))
        #expect(status(NavonBoundary.busy) == .failed(.busy))
        #expect(status(NavonBoundary.staleSource) == .failed(.sourceChanged))
        #expect(status(NavonBoundary.invalidNamespace) == .failed(.unavailable))
        #expect(status(CocoaError(.fileReadCorruptFile)) == .failed(.unavailable))
    }
}

@Suite("Settings diagnostics report")
struct SettingsDiagnosticsReportTests {
    @MainActor @Test func reportHoldsOnlyTheSystemVersionAndBuild() throws {
        let snapshot = SettingsDiagnosticsReport.shared.snapshot()
        #expect(snapshot.os.major == UInt16(ProcessInfo.processInfo.operatingSystemVersion.majorVersion))
        let document = try JSONSerialization.jsonObject(with: snapshot.exportJSON())
        let json = try #require(document as? [String: Any])
        for key in ["push", "smcp", "appGroup", "keychain"] {
            #expect(json[key] as? String == "unknown", "The app does not check \(key)")
        }
        #expect((json["errors"] as? [Any])?.isEmpty == true)
        #expect(SettingsDiagnosticsReport.build("1065") == 1065)
        #expect(SettingsDiagnosticsReport.build("1.2") == 0)
        #expect(SettingsDiagnosticsReport.build(nil) == 0)
    }
}
