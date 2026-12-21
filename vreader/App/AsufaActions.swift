import AppIntents
import Core
import Foundation
import SwiftUI
import UniformTypeIdentifiers
import iTorahShortcutsKit
import iTorahShortcutsActions

@MainActor
enum AsufaSignals {
    static let privacy: DiagnosticsPrivacy = {
        #if DEBUG
        let environment = DiagnosticScope.Environment.debug
        #else
        let environment = DiagnosticScope.Environment.production
        #endif
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              let build = UInt32(raw) else {
            return DiagnosticsPrivacy(scope: .init(application: .asufa, environment: environment, build: 0))
        }
        return DiagnosticsPrivacy.configured(scope: .init(application: .asufa, environment: environment, build: build))
    }()
    static func begin(_ component: DiagnosticEvent.Component) -> @MainActor (DiagnosticsPrivacy.OperationResult) -> Void {
        let operation = privacy.beginOperation(component)
        return { result in
            if let operation { privacy.endOperation(operation, as: result) }
        }
    }
}

struct AsufaActionsToggle: View {
    @AppStorage(AsufaTransfer.key) private var enabled = false
    var body: some View {
        Toggle(isOn: Binding(get: { enabled }, set: { value in
            enabled = value
            if !value { AsufaTransfer.shared.revoke() }
        })) {
            Label("iTorah Actions", systemImage: "square.and.arrow.up")
                .foregroundStyle(DSColor.textPrimary)
                .labelStyle(IconConsistentLabelStyle())
        }
        .accessibilityIdentifier("asufaActionsEnabled")
    }
}

enum AsufaInput {
    case text(String)
    case document(URL)

    var prompt: LocalizedStringKey {
        switch self {
        case .text: "Share selected text with iTorah Actions?"
        case .document: "Share entire book with iTorah Actions?"
        }
    }
}

// A user share is not a Navon read grant. No entity query, persisted copy,
// notification or automatic permission request for this direct foreground path.
@MainActor
final class AsufaTransfer {
    nonisolated static let key = "asufa.actions.enabled"
    static let shared = AsufaTransfer()
    enum Refusal: Error { case disabled, expired, invalid, unavailable }
    struct Pending {
        let id: UUID
        let namespace: NavonNamespace
        let deadline: ContinuousClock.Instant
        let text: String?
        let document: IntentFile?
        let finish: @MainActor (DiagnosticsPrivacy.OperationResult) -> Void
    }
    private var pending: Pending?
    private var generation = UUID()
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func revoke(_ id: UUID? = nil, result: DiagnosticsPrivacy.OperationResult = .cancel) {
        if id == nil { generation = UUID() }
        guard let item = pending, id == nil || item.id == id else { return }
        pending = nil
        item.finish(result)
    }

    func publish(_ input: AsufaInput, now: ContinuousClock.Instant = .now) async throws -> (UUID, URL) {
        guard defaults.bool(forKey: Self.key) else { throw Refusal.disabled }
        let namespace = try NavonNamespace.resolve(defaults)
        let issued = generation
        let finish = AsufaSignals.begin(.actions)
        do {
            var payload = BridgePayload()
            var file: IntentFile?
            switch input {
            case .text(let text):
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Refusal.invalid }
                payload.text = text
                try BridgeShortcutRoute(name: "iTorah Actions", input: .text).validate(payload: payload, files: [])
            case .document(let url):
                let data = try await Task.detached(priority: .userInitiated) {
                    let attrs = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
                    guard attrs.isRegularFile == true, attrs.isSymbolicLink == false,
                          let size = attrs.fileSize, size > 0, size <= BridgeConfiguration.host.maximumFileBytes else {
                        throw Refusal.unavailable
                    }
                    let data = try Data(contentsOf: url)
                    guard data.count == size else { throw Refusal.unavailable }
                    return data
                }.value
                file = IntentFile(data: data, filename: AppBrand.fileName(pathExtension: url.pathExtension),
                                  type: UTType(filenameExtension: url.pathExtension) ?? .data)
            }
            try Task.checkCancellation()
            guard issued == generation, defaults.bool(forKey: Self.key), try NavonNamespace.resolve(defaults) == namespace else {
                throw Refusal.disabled
            }
            let id = UUID()
            var route = URLComponents()
            route.scheme = "shortcuts"
            route.host = "run-shortcut"
            route.queryItems = [.init(name: "name", value: "iTorah Actions"), .init(name: "input", value: "text"),
                                .init(name: "text", value: id.uuidString)]
            guard let url = route.url else { throw Refusal.invalid }
            revoke()
            pending = Pending(id: id, namespace: namespace, deadline: now + .seconds(90),
                              text: payload.text, document: file, finish: finish)
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(90))
                self?.revoke(id, result: .timeout)
            }
            return (id, url)
        } catch {
            finish(error is CancellationError ? .cancel : .failure)
            throw error
        }
    }

    func claim(_ raw: String, now: ContinuousClock.Instant = .now) throws -> Pending {
        guard let item = pending, raw == item.id.uuidString else { throw Refusal.invalid }
        guard defaults.bool(forKey: Self.key), (try? NavonNamespace.resolve(defaults)) == item.namespace else {
            revoke()
            throw Refusal.disabled
        }
        guard now < item.deadline else { revoke(result: .timeout); throw Refusal.expired }
        if Task.isCancelled { revoke(); throw CancellationError() }
        pending = nil
        item.finish(.success)
        return item
    }
}

extension View {
    func asufaTransfer(_ input: AsufaInput, presented: Binding<Bool>) -> some View {
        modifier(AsufaTransferModifier(input: input, presented: presented))
    }
}

private struct AsufaTransferModifier: ViewModifier {
    let input: AsufaInput
    @Binding var presented: Bool
    @State private var failed = false
    @State private var sending: Task<Void, Never>?

    func body(content: Content) -> some View {
        content.confirmationDialog(input.prompt, isPresented: $presented, titleVisibility: .visible) {
            Button("Share") {
                sending?.cancel()
                sending = Task { @MainActor in
                    do {
                        let (id, url) = try await AsufaTransfer.shared.publish(input)
                        if !(await UIApplication.shared.open(url)) {
                            AsufaTransfer.shared.revoke(id, result: .failure)
                            failed = true
                        }
                    } catch is CancellationError { } catch { failed = true }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .onDisappear { sending?.cancel() }
        .alert("iTorah Actions unavailable", isPresented: $failed) { Button("OK", role: .cancel) {} }
    }
}

// Static metadata is extracted at compile time, so it names its Brand key literally
// instead of using AppBrand.
struct AsufaSharedItem: TransientAppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("brand.sharedItem", table: "Brand"))
    @Property(title: "Selected text") var text: String?
    @Property(title: "Document") var document: IntentFile?
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: LocalizedStringResource("brand.name", table: "Brand")) }
}

struct ReceiveAsufaItem: AppIntent {
    static let title = LocalizedStringResource("brand.receiveSharedItem", table: "Brand")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication
    @Parameter(title: "Request ID") var requestID: String

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<AsufaSharedItem> & ShowsSnippetView {
        let item = try AsufaTransfer.shared.claim(requestID)
        var output = AsufaSharedItem()
        output.text = item.text
        output.document = item.document
        return .result(value: output, view: NativeSnippetContentView(content: .richItem(title: AppBrand.name, subtitle: "")))
    }
}
