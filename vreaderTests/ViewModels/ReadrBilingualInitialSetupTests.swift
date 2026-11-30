import Foundation
import Testing
@testable import vreader

@Suite("Readr first bilingual setup commits only on confirmation")
@MainActor
struct ReadrBilingualInitialSetupTests {
    private let bookKey = "epub:aa00112233445566778899aabbccddeeff00112233445566778899aabbccdd:1024"

    @Test func cancelledFirstEnableLeavesNoBilingualKeysOrChangedTypography() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = PerBookSettingsOverride(fontSize: 24, fontName: "Georgia", themeName: "sepia")
        try PerBookSettingsStore.save(original, for: bookKey, baseURL: directory)
        let vm = BilingualReadingViewModel(bookFingerprintKey: bookKey, perBookBaseURL: directory)

        vm.requestEnabled(true)
        #expect(vm.needsSetupSheet)
        #expect(!vm.isEnabled, "First setup cannot begin translation before confirmation")
        #expect(PerBookSettingsStore.settings(for: bookKey, baseURL: directory) == original)
        vm.cancelInitialSetup()
        #expect(!vm.isEnabled)
        #expect(!vm.needsSetupSheet)
        #expect(PerBookSettingsStore.settings(for: bookKey, baseURL: directory) == original)

        let reopened = BilingualReadingViewModel(bookFingerprintKey: bookKey, perBookBaseURL: directory)
        reopened.requestEnabled(true)
        #expect(reopened.needsSetupSheet, "Cancel cannot mark a never-configured book as configured")
    }

    @Test func processExitBeforeConfirmationCannotCreateAConfiguredBook() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let vm = BilingualReadingViewModel(bookFingerprintKey: bookKey, perBookBaseURL: directory)
        vm.requestEnabled(true)
        #expect(PerBookSettingsStore.settings(for: bookKey, baseURL: directory) == nil)
        let reopened = BilingualReadingViewModel(bookFingerprintKey: bookKey, perBookBaseURL: directory)
        #expect(!reopened.isEnabled)
        reopened.requestEnabled(true)
        #expect(reopened.needsSetupSheet)
    }

    @Test func confirmedSetupPersistsAndConfiguredReenableKeepsItsExistingBehavior() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let vm = BilingualReadingViewModel(bookFingerprintKey: bookKey, perBookBaseURL: directory)
        vm.requestEnabled(true)
        vm.confirmInitialSetup(language: "Hebrew", granularity: .sentence)
        #expect(vm.isEnabled && !vm.needsSetupSheet)
        let saved = try #require(PerBookSettingsStore.settings(for: bookKey, baseURL: directory))
        #expect(saved.bilingualEnabled == true)
        #expect(saved.bilingualTargetLanguage == "Hebrew")
        #expect(saved.bilingualGranularity == "sentence")
        vm.requestEnabled(false)
        let reopened = BilingualReadingViewModel(bookFingerprintKey: bookKey, perBookBaseURL: directory)
        reopened.requestEnabled(true)
        #expect(reopened.isEnabled && !reopened.needsSetupSheet)
        #expect(reopened.targetLanguage == "Hebrew")
    }

    @Test func cancelledSetupRejectsAStaleConfirmation() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let vm = BilingualReadingViewModel(bookFingerprintKey: bookKey, perBookBaseURL: directory)
        vm.requestEnabled(true)
        vm.cancelInitialSetup()
        vm.confirmInitialSetup(language: "Hebrew", granularity: .paragraph)
        #expect(!vm.isEnabled && !vm.needsSetupSheet)
        #expect(PerBookSettingsStore.settings(for: bookKey, baseURL: directory) == nil)
    }

    @Test(arguments: [false, true])
    func changedPendingValuesAreDiscardedThroughEitherCancelEntry(toggleOff: Bool) throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = PerBookSettingsOverride(fontSize: 24, fontName: "Georgia", themeName: "sepia")
        try PerBookSettingsStore.save(original, for: bookKey, baseURL: directory)
        let vm = BilingualReadingViewModel(bookFingerprintKey: bookKey, perBookBaseURL: directory)
        let initialLanguage = vm.targetLanguage
        let initialGranularity = vm.granularity
        vm.requestEnabled(true)
        vm.setTargetLanguage("Hebrew")
        vm.setGranularity(.sentence)
        if toggleOff { vm.requestEnabled(false) } else { vm.cancelInitialSetup() }
        #expect(vm.targetLanguage == initialLanguage && vm.granularity == initialGranularity)
        #expect(PerBookSettingsStore.settings(for: bookKey, baseURL: directory) == original)
    }

    @Test(arguments: [false, true])
    func explicitProgrammaticEnableCommitsAnAlreadyOpenDraft(dismissFirst: Bool) throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let vm = BilingualReadingViewModel(bookFingerprintKey: bookKey, perBookBaseURL: directory)
        vm.requestEnabled(true)
        vm.setTargetLanguage("Hebrew")
        if dismissFirst { vm.dismissSetupSheet() }
        vm.setEnabled(true)
        #expect(vm.isEnabled && !vm.needsSetupSheet)
        #expect(PerBookSettingsStore.settings(for: bookKey, baseURL: directory)?.bilingualEnabled == true)
        vm.setGranularity(.sentence)
        #expect(PerBookSettingsStore.settings(for: bookKey, baseURL: directory)?.bilingualGranularity == "sentence")
    }

    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
