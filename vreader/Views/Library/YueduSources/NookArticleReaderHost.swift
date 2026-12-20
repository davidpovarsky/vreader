import SwiftUI
import NookKit

struct NookArticleReaderHost: View {
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var html: String?
    @State private var articleURL: URL?
    @State private var isLoading = false
    @State private var isSaving = false
    @State private var error: String?
    @State private var savedBook: LibraryBookItem?
    @State private var engine: ReaderParserEngine = .preferred
    @State private var activeLoad: UUID?
    let importMarkdown: (URL, String?) async -> LibraryBookItem?
    let openSavedBook: (LibraryBookItem) -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack {
                    TextField("Article URL", text: $address)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { load() }
                    Button("Open") { load() }.disabled(isLoading || isSaving)
                }.padding()
                Picker("Reader engine", selection: $engine) {
                    ForEach(ReaderParserEngine.allCases) { value in Text(value.rawValue).tag(value) }
                }.pickerStyle(.segmented).padding(.horizontal)
                if isLoading { ProgressView().padding() }
                if let error { Text(error).foregroundStyle(.secondary).padding() }
                if let html, let articleURL {
                    ScrollView {
                        HTMLContentView(html: html, baseURL: articleURL, selectable: true)
                            .frame(maxWidth: 800)
                            .padding()
                            .frame(maxWidth: .infinity)
                    }
                    .safeAreaInset(edge: .bottom) {
                        HStack {
                            Button(savedBook != nil ? "Saved to Library" : "Save article to Library") {
                                save(html: html, url: articleURL)
                            }.buttonStyle(.borderedProminent).disabled(isSaving || savedBook != nil)
                            if let savedBook {
                                Button("Open with reader tools") {
                                    dismiss()
                                    openSavedBook(savedBook)
                                }.buttonStyle(.bordered)
                            }
                        }.padding()
                    }
                } else if !isLoading {
                    ContentUnavailableView("Read a web article", systemImage: "doc.text")
                }
            }
            .navigationTitle("Articles")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .onDisappear { activeLoad = nil }
        }
    }

    private func load() {
        let input = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: input), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), url.host != nil,
              url.user == nil, url.password == nil else {
            error = String(localized: "Enter a valid HTTP or HTTPS address."); return
        }
        let id = UUID()
        activeLoad = id; isLoading = true; html = nil; error = nil; savedBook = nil
        let finish = AsufaSignals.begin(.articleMore)
        let parser = engine
        Task { @MainActor in
            let result = await ReaderModeExtractor().extract(url: url, engine: parser)
            guard activeLoad == id else { finish(.cancel); return }
            isLoading = false
            switch result {
            case .success(let extracted): finish(.success); html = extracted.html; articleURL = url
            case .gone: finish(.failure); error = String(localized: "The article is no longer available.")
            case .failed: finish(.failure); error = String(localized: "Could not extract the article.")
            case .timedOut: finish(.timeout); error = String(localized: "Loading timed out. Try again.")
            }
        }
    }

    private func save(html: String, url: URL) {
        let finish = AsufaSignals.begin(.articleMore)
        isSaving = true; error = nil
        Task { @MainActor in
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                defer { try? FileManager.default.removeItem(at: directory) }
                let file = directory.appendingPathComponent("Article - " + (url.host ?? "Web") + ".md")
                let text = ArticleMarkdown.convert(html: html, baseURL: url)
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw CocoaError(.fileWriteUnknown) }
                try text.write(to: file, atomically: true, encoding: .utf8)
                let heading = text.split(separator: "\n").first { $0.hasPrefix("# ") }.map { String($0.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines) }
                savedBook = await importMarkdown(file, heading)
                if savedBook == nil { error = String(localized: "The article could not be imported.") }
            } catch {
                self.error = String(localized: "The article could not be saved.")
            }
            finish(Task.isCancelled ? .cancel : error == nil ? .success : .failure)
            isSaving = false
        }
    }
}
