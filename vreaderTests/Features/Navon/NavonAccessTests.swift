import AI_Hanlin
import Foundation
import Testing
@testable import vreader

@Suite("Navon consent and open status")
struct NavonAccessTests {
    @Test func consentIsOffUntilGrantedAndCanBeRevoked() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let manager = AIConsentManager(defaults: defaults)
        let flags = FeatureFlags(environment: .prod, persistenceDefaults: defaults)
        #expect(!manager.hasConsent)
        #expect(!flags.aiAssistant)

        NavonConsent.grant(flags: flags, manager: manager)
        #expect(manager.hasConsent)
        #expect(manager.consentDate != nil)
        #expect(flags.aiAssistant)
        #expect(FeatureFlags(environment: .prod, persistenceDefaults: defaults).aiAssistant,
                "The choice must survive a relaunch")

        NavonConsent.revoke(manager: manager)
        #expect(!manager.hasConsent)
        #expect(manager.consentDate == nil)
    }

    @Test func missingConsentIsNeverReportedAsAFailure() {
        for error in [NavonBoundary.unavailable, .busy, .staleSource, .invalidNamespace] {
            #expect(NavonOpenStatus.afterFailure(error, authorized: false) == .consentNeeded)
        }
        #expect(NavonOpenStatus.afterFailure(HanlinApplicationError.noChatModelReady, authorized: false)
            == .consentNeeded)
    }

    @Test func realFailuresKeepTheirCause() {
        func status(_ error: any Error) -> NavonOpenStatus { .afterFailure(error, authorized: true) }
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
