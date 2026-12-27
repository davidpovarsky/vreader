@testable import AI_Hanlin
import SwiftData
import Foundation
import PDFKit
import Testing
@testable import vreader

// The native SDK retains one process-wide ModelContainer. Both tests use
// one isolated client and inspect its initial state before any test writes.
@MainActor
private enum NavonSDKFixture {
    static let appID = "org.vreader.tests.navon"
    static let accountID = UUID().uuidString
    static let libraryID = UUID().uuidString
    static let initial = Result { () throws -> (context: HanlinApplicationContext, empty: Bool) in
        let context = try NavonContextFactory.make(
            appID: appID, accountID: accountID, libraryID: libraryID
        )
        return (context, try context.conversations().isEmpty)
    }
}

@Suite("Navon SDK linkage")
struct NavonLinkageTests {
    @Test("The host creates the original SDK context in an isolated client namespace")
    @MainActor
    func appFactoryCreatesClientContext() throws {
        let appID = NavonSDKFixture.appID
        let accountID = NavonSDKFixture.accountID
        let libraryID = NavonSDKFixture.libraryID
        let (context, empty) = try NavonSDKFixture.initial.get()
        let configuration = context.configuration
        #expect(configuration.appIdentifier == appID)
        #expect(configuration.accountIdentifier == accountID)
        #expect(configuration.workspaceIdentifier == libraryID)
        guard case .client = configuration.externalAIRole else {
            Issue.record("The embedded reader must not enable inbound Bridge hosting")
            return
        }
        #expect(empty)
    }
}

@Suite("Navon host authority")
struct NavonHostTests {
    @Test func bridgeRequiresTheMountedReleaseLibraryAndScene() throws {
        let native = NavonNamespace(account: UUID(), library: UUID())
        let app = "com.itorah.vreader", scene = UUID()
        try native.validateBridgeSource(bundleID: app, appID: app, accountID: native.account.uuidString,
                                        libraryID: native.library.uuidString, scene: scene, mounted: scene)
        #expect(throws: NavonBoundary.self) {
            try native.validateBridgeSource(bundleID: "com.vreader.app", appID: "com.vreader.app",
                accountID: native.account.uuidString, libraryID: native.library.uuidString, scene: scene, mounted: scene)
        }
        #expect(throws: NavonBoundary.self) {
            try native.validateBridgeSource(bundleID: app, appID: app, accountID: native.library.uuidString,
                libraryID: native.account.uuidString, scene: scene, mounted: scene)
        }
        #expect(throws: NavonBoundary.self) {
            try native.validateBridgeSource(bundleID: app, appID: app, accountID: native.account.uuidString,
                libraryID: native.library.uuidString, scene: scene, mounted: UUID())
        }
    }

    @MainActor
    @Test func offlineNamespaceIsStable() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = try NavonNamespace.resolve(defaults)
        let second = try NavonNamespace.resolve(defaults)
        #expect(first == second)
        #expect(first.account != first.library)
        defaults.set("corrupt", forKey: NavonNamespace.key)
        #expect(throws: NavonBoundary.self) { try NavonNamespace.resolve(defaults) }
        #expect(defaults.string(forKey: NavonNamespace.key) == "corrupt")
    }

    @Test func selectionRequiresExactUTF16Offsets() {
        let value = "אב🌱"
        #expect(NavonSelection.valid(TextSelectionInfo(selectedText: value, startUTF16: 7, endUTF16: 11)))
        #expect(!NavonSelection.valid(TextSelectionInfo(selectedText: value, startUTF16: 7, endUTF16: 10)))
        #expect(!NavonSelection.valid(TextSelectionInfo(selectedText: " ", startUTF16: 7, endUTF16: 8)))
        #expect(!NavonSelection.valid(TextSelectionInfo(selectedText: value, startUTF16: -1, endUTF16: 3)))
    }

    @MainActor
    @Test func closingTheSurfaceDoesNotRefuseItsLastSave() throws {
        var mounted = true, owned = true
        let checks = NavonOwner.sourceChecks(
            owns: { if !owned { throw NavonBoundary.unavailable } },
            validate: { if !mounted { throw NavonBoundary.staleSource } })
        try checks.source()
        mounted = false
        #expect(throws: NavonBoundary.self) { try checks.source() }
        try checks.finalWrite()
        owned = false
        #expect(throws: NavonBoundary.self) { try checks.finalWrite() }
    }

    @Test func selectionWithoutOffsetsIsAskedAbout() {
        let missing = NSNotFound
        #expect(NavonSelection.valid(SelectionPopoverRequestPayload.tokenBacked(
            text: "שלום", requestToken: UUID(), readerToken: nil).selection))
        #expect(!NavonSelection.valid(TextSelectionInfo(selectedText: " ", startUTF16: missing, endUTF16: missing)))
        #expect(!NavonSelection.valid(TextSelectionInfo(selectedText: "שלום", startUTF16: 0, endUTF16: missing)))
        #expect(!NavonSelection.valid(TextSelectionInfo(selectedText: "שלום", startUTF16: missing, endUTF16: 4)))
    }
}

@Suite("Navon reader contribution")
struct NavonContributionTests {
    @MainActor @Test func associationAndReadOnlyPreparation() throws {
        let source = UUID()
        let context = try NavonSDKFixture.initial.get().context
        let key = NavonReaderTools.association(source)
        let id: UUID
        do {
            id = try context.createConversation(sourceAssociation: key)
        } catch HanlinApplicationError.noChatModelReady {
            // A clean simulator has no chat model. Failed creation must leave
            // no row. Exercise the same SDK association on a saved chat,
            // without inventing a provider or changing model readiness.
            #expect(try context.conversations().isEmpty)
            let saved = ChatRecords(name: "Saved reader conversation", type: "chat")
            context.modelContainer.mainContext.insert(saved)
            try context.modelContainer.mainContext.save()
            id = try #require(saved.id)
            #expect(try context.conversationSourceAssociation(id) == nil)
            try context.replaceConversationSourceAssociation(id, with: key, expected: nil)
        }
        #expect(try context.conversationSourceAssociation(id) == key)
        #expect(try context.conversationSourceAssociation(id) != NavonReaderTools.association(UUID()))
        let preparation = try #require(context.configuration.toolPreparation)
        #expect(preparation.replacingNativeToolIDs.isEmpty)
        #expect(preparation.declarations.count == NavonReadAction.allCases.count + NavonAppAction.allCases.count)
        for declaration in preparation.declarations {
            let action = NavonAppAction(rawValue: declaration.route.alias)
            let changes = action?.effect == .change || action?.effect == .delete
            #expect((declaration.writeGuarantee == .hostManagedMutation) == changes)
            #expect(declaration.descriptor.approvalPolicy.requiresConsent(
                arguments: .object([:]), risk: declaration.descriptor.risk))
        }
        #expect(context.configuration.hostServices != nil)
    }
}


@Suite("Navon read tool scope")
struct NavonReadScopeTests {
    @Test func explicitAccessAndScope() {
        let defaults = AIAgentPreferences.default
        // "Ask" is the default for other books. Hanlin's prompt asks; the tool is not hidden.
        #expect(NavonReadAction.library.allowed(defaults, library: true, reader: false))
        #expect(!NavonReadAction.notes.allowed(defaults, library: true, reader: false))
        #expect(!NavonReadAction.notes.allowed(defaults, library: false, reader: true))
        #expect(NavonReadAction.notes.allowed(defaults, library: true, reader: true))
        var allowed = defaults
        allowed.setDecision(.allow, for: .readOtherBooks)
        #expect(NavonReadAction.search.allowed(allowed, library: true, reader: false))
        allowed.setDecision(.deny, for: .readOtherBooks)
        #expect(!NavonReadAction.search.allowed(allowed, library: true, reader: false))
        allowed.setDecision(.deny, for: .readCurrentBook)
        #expect(!NavonReadAction.searchNotes.allowed(allowed, library: true, reader: true))
    }

    @Test func publicationRechecksAllSixReadPermissions() throws {
        let store = MockPreferenceStore()
        let key = AIAgentPreferencesStore.defaultStorageKey
        var permissions = AIAgentPreferences.default
        permissions.setDecision(.allow, for: .readOtherBooks)
        store.set(String(decoding: try JSONEncoder().encode(permissions), as: UTF8.self), forKey: key)
        #expect(NavonReadAction.allCases.count == 6)
        for action in NavonReadAction.allCases {
            #expect(action.allowsPublication(library: true, reader: !action.isLibrary, store: store))
        }
        permissions.setDecision(.deny, for: .readCurrentBook)
        permissions.setDecision(.deny, for: .readOtherBooks)
        store.set(String(decoding: try JSONEncoder().encode(permissions), as: UTF8.self), forKey: key)
        for action in NavonReadAction.allCases {
            #expect(!action.allowsPublication(library: true, reader: !action.isLibrary, store: store))
        }
        store.setRaw("corrupt", forKey: key)
        #expect(!NavonReadAction.passage.allowsPublication(library: true, reader: true, store: store))
    }

    @Test func queryContract() {
        #expect(NavonReadAction.search.validQuery("  תורה  ") == "תורה")
        #expect(NavonReadAction.search.validQuery("   ") == nil)
        #expect(NavonReadAction.searchNotes.validQuery(String(repeating: "a", count: 257)) == nil)
        #expect(NavonReadAction.library.validQuery("x") == nil)
    }
}

@Suite("Navon final read delivery")
struct NavonDeliveryPolicyTests {
    @Test func mutablePersistenceRequiresSynchronousRevision() {
        #expect(NavonReadAction.allCases.filter { $0.hasDeliveryAuthority(storeHistory: false) } == [.passage, .toc])
        #expect(NavonReadAction.allCases.allSatisfy { $0.hasDeliveryAuthority(storeHistory: true) })
    }

    @MainActor @Test func notesRequireOriginalPersistedHistoryAndRejectAnABAEdit() async throws {
        let schema = Schema(SchemaV10.models)
        let memory = try ModelContainer(for: schema, configurations: [
            ModelConfiguration(isStoredInMemoryOnly: true)])
        let volatile = await PersistenceActor(modelContainer: memory).navonHistoryReader()
        #expect(volatile.revision() == nil)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".store")
        let config = ModelConfiguration(url: url, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [config])
        let library = PersistenceActor(modelContainer: container)
        let fp = try #require(DocumentFingerprint.validated(contentSHA256: String(repeating: "a", count: 64),
                                                            fileByteCount: 123, format: .pdf))
        _ = try await library.insertBook(BookRecord(fingerprintKey: fp.canonicalKey, title: "Book",
            author: nil, coverImagePath: nil, fingerprint: fp, provenance: .init(source: .shareSheet,
            importedAt: .now, originalURLBookmarkData: nil), detectedEncoding: nil, addedAt: .now))
        let locator = try #require(Locator.validated(bookFingerprint: fp, page: 0))
        let note = try await library.addAnnotation(locator: locator, content: "One", toBookWithKey: fp.canonicalKey)
        let history = await library.navonHistoryReader()
        let before = try #require(history.revision())
        let writer = PersistenceActor(modelContainer: try ModelContainer(for: schema, configurations: [config]))
        try await writer.updateAnnotation(annotationId: note.id, content: "Two")
        try await writer.updateAnnotation(annotationId: note.id, content: "One")
        let restored = try await library.fetchAnnotations(forBookWithKey: fp.canonicalKey)
        #expect(restored.map(\.content) == ["One"])
        #expect(try #require(history.revision()) != before)
    }

    @Test func permissionRevocationAndRegrantInvalidateHeldRead() async {
        let store = AIAgentPreferencesStore(preferences: MockPreferenceStore())
        let admitted = store.currentBookRevision
        await store.setDecision(.allow, for: .readCurrentBook)
        await store.setDecision(.deny, for: .readOtherBooks)
        #expect(store.currentBookRevision == admitted)
        let everyPermission = store.permissionRevision
        await store.setDecision(.allow, for: .readOtherBooks)
        await store.setDecision(.deny, for: .readOtherBooks)
        #expect(store.permissionRevision != everyPermission)
        await store.setDecision(.deny, for: .readCurrentBook)
        await store.setDecision(.allow, for: .readCurrentBook)
        #expect(store.currentBookRevision != admitted)
    }
}

@Suite("Navon mounted reader delivery")
@MainActor
struct NavonMountedDeliveryTests {
    @Test func onlyUnchangedReaderCanReleaseContent() async throws {
        let fingerprint = try #require(DocumentFingerprint.validated(
            contentSHA256: String(repeating: "a", count: 64), fileByteCount: 123, format: .pdf))
        let registry = AIDocumentProviderRegistry(notificationCenter: NotificationCenter())
        let reader = ReaderAICoordinator(fallbackTitle: "Document", bookFormat: .pdf,
            fingerprintKey: fingerprint.canonicalKey, documentProviderResolver: registry)
        let document = PDFDocument()
        document.insert(PDFPage(), at: 0)
        document.insert(PDFPage(), at: 1)
        let view = PDFView()
        view.document = document
        defer { view.document = nil }
        let facade = AIPDFKitDocumentFacade(document: document, pdfView: view)
        let provider = AIPDFDocumentProvider(fingerprint: fingerprint, facade: facade)
        let session = reader.documentSessionID
        registry.attach(provider, for: session)
        let first = try #require(Locator.validated(bookFingerprint: fingerprint, page: 0))
        let second = try #require(Locator.validated(bookFingerprint: fingerprint, page: 1))
        reader.currentLocator = first
        view.go(to: try #require(document.page(at: 0)))
        func capture() throws -> @MainActor @Sendable () throws -> Void {
            try AIDocumentProviderRegistry.readerDeliveryCheck(reader: reader, provider: provider) {}
        }
        let allowed = try capture()
        await Task.yield()
        try allowed()
        let moved = try capture()
        reader.currentLocator = second
        reader.currentLocator = first
        #expect(throws: AIDocumentProviderError.self) { try moved() }
        let retitled = try capture()
        reader.tocEntries = [TOCEntry(title: "Chapter", level: 0, locator: first)]
        reader.tocEntries = []
        #expect(throws: AIDocumentProviderError.self) { try retitled() }
        let refreshed = try capture()
        reader.invalidateStructuredContext()
        #expect(throws: AIDocumentProviderError.self) { try refreshed() }
        let remounted = try capture()
        registry.attach(provider, for: session)
        #expect(throws: AIDocumentProviderError.self) { try remounted() }
        let detached = try capture()
        facade.detach()
        #expect(throws: AIDocumentProviderError.self) { try detached() }
    }
}

@Suite("Asufot agent actions")
struct AsufotAgentActionTests {
    @Test @MainActor func usesExactlyTheNavonAliases() throws {
        let tools = try NavonReaderTools.preparation(appID: "com.itorah.vreader").declarations
        let aliases = NavonReadAction.allCases.map(\.rawValue) + NavonAppAction.allCases.map(\.rawValue)
        #expect(Set(aliases).count == aliases.count)
        #expect(Set(tools.map(\.route.alias)) == Set(aliases))
        #expect(tools.allSatisfy { $0.route.logicalToolID.localToolID.rawValue == $0.route.alias })
    }

    @Test @MainActor func noMountedHostRefusesSystemCalls() async {
        let connection = AsufotAgentConnection()
        await #expect(throws: NavonBoundary.self) {
            try await connection.invoke("asufot_list_library", arguments: "{}")
        }
    }
}
