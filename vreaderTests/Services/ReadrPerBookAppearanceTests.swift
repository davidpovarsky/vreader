import Foundation
import Testing
@testable import vreader

@Suite("Readr per-book appearance isolation") @MainActor
struct ReadrPerBookAppearanceTests {
    @Test func aBilingualAndMetricsOnlyBookStillEditsGlobalAppearance() throws {
        let name = "ReadrPerBook-siblings-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        var siblingSettings = PerBookSettingsOverride(bilingualEnabled: true,
            bilingualTargetLanguage: "Hebrew", bilingualGranularity: "sentence")
        siblingSettings.metricsReadout = "time"
        #expect(!siblingSettings.hasAppearanceOverride)
        let store = ReaderSettingsStore(defaults: defaults)
        store.applyPerBookOverrides(siblingSettings)
        store.theme = .sepia
        store.typography.fontSize = 23
        let anotherBook = ReaderSettingsStore(defaults: defaults)
        #expect(anotherBook.theme == .sepia)
        #expect(anotherBook.typography.fontSize == 23)
    }

    @Test func disablingAppearancePreservesBilingualAndMetricsAcrossReopen() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ReadrPerBook-clear-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let key = "txt:appearance-isolation"
        var saved = PerBookSettingsOverride(fontSize: 24, fontName: "serif",
            lineSpacing: 1.6, letterSpacing: 1.2, themeName: "sepia",
            bilingualEnabled: true, bilingualTargetLanguage: "Hebrew", bilingualGranularity: "sentence")
        saved.metricsReadout = "time"
        try PerBookSettingsStore.save(saved, for: key, baseURL: directory)
        try PerBookSettingsStore.clearAppearance(for: key, baseURL: directory)
        let reopened = try #require(PerBookSettingsStore.settings(for: key, baseURL: directory))
        #expect(!reopened.hasAppearanceOverride)
        #expect(reopened.fontSize == nil && reopened.fontName == nil)
        #expect(reopened.lineSpacing == nil && reopened.letterSpacing == nil && reopened.themeName == nil)
        #expect(reopened.bilingualEnabled == true)
        #expect(reopened.bilingualTargetLanguage == "Hebrew")
        #expect(reopened.bilingualGranularity == "sentence")
        #expect(reopened.metricsReadout == "time")
        // Repeating disable is harmless and cannot delete sibling choices.
        try PerBookSettingsStore.clearAppearance(for: key, baseURL: directory)
        #expect(PerBookSettingsStore.settings(for: key, baseURL: directory) == reopened)
    }

    @Test func editingAnAppliedOverrideKeepsAnotherBooksGlobalAppearance() throws {
        let name = "ReadrPerBook-edit-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = ReaderSettingsStore(defaults: defaults)
        store.theme = .paper
        store.typography.fontSize = 18
        let globalTypography = store.typography
        let globalData = defaults.data(forKey: ReaderSettingsStore.typographyKey)
        store.applyResolvedSettings(ResolvedSettings(fontSize: 24, fontName: "serif",
            lineSpacing: 1.6, letterSpacing: 1.2, themeName: "sepia"))

        store.theme = .oled
        store.typography.fontSize = 30
        store.typography.fontFamily = .monospace
        store.typography.lineSpacing = 2
        store.typography.cjkSpacing = false

        #expect(store.theme == .oled)
        #expect(store.typography.fontSize == 30)
        #expect(defaults.data(forKey: ReaderSettingsStore.typographyKey) == globalData)
        let anotherBook = ReaderSettingsStore(defaults: defaults)
        #expect(anotherBook.theme == .paper)
        #expect(anotherBook.typography == globalTypography)
    }

    @Test func enablingAnOverrideBeforeItsFirstEditDoesNotChangeGlobalDefaults() throws {
        let name = "ReadrPerBook-enable-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = ReaderSettingsStore(defaults: defaults)
        let initial = store.typography
        store.enablePerBookOverrides()
        store.theme = .photo
        store.typography.fontSize = 28
        store.typography.cjkSpacing = true
        // Layout remains global: it is not an appearance override field.
        store.epubLayout = .paged
        store.prefersFacingPages = true
        let anotherBook = ReaderSettingsStore(defaults: defaults)
        #expect(anotherBook.theme == .paper)
        #expect(anotherBook.typography == initial)
        #expect(anotherBook.epubLayout == .paged)
        #expect(anotherBook.prefersFacingPages)
    }

    @Test func disablingAnOverrideRestoresGlobalValuesAndResumesGlobalEdits() throws {
        let name = "ReadrPerBook-disable-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = ReaderSettingsStore(defaults: defaults)
        store.theme = .dark
        store.typography.fontSize = 20
        store.enablePerBookOverrides()
        store.theme = .photo
        store.typography.fontSize = 32
        store.reconcileFromDefaults()
        #expect(store.theme == .dark)
        #expect(store.typography.fontSize == 20)
        store.theme = .sepia
        store.typography.fontSize = 22
        let reopened = ReaderSettingsStore(defaults: defaults)
        #expect(reopened.theme == .sepia)
        #expect(reopened.typography.fontSize == 22)
    }

    @Test(arguments: [false, true])
    func resolvedLetterSpacingRestoresTheSavedCJKChoice(enabled: Bool) throws {
        let name = "ReadrPerBook-spacing-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = ReaderSettingsStore(defaults: defaults)
        store.typography.cjkSpacing = !enabled
        store.applyResolvedSettings(ResolvedSettings(fontSize: 24, fontName: "system",
            lineSpacing: 1.4, letterSpacing: enabled ? 1.2 : 0, themeName: "paper"))
        #expect(store.typography.cjkSpacing == enabled)
        #expect(ReaderSettingsStore(defaults: defaults).typography.cjkSpacing == !enabled)
    }
}
