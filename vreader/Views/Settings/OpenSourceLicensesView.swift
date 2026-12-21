// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Yuedu-reader cba03375 offers "source code and open source licence" from its About page
// (Modules/Features/Settings/ProfileView.swift:468-479), a row that opens its source. The host
// bundles more than one project, so the row opens this page: each component, its licence as
// the repository records it, and the licence's own text, bundled in the app (Resources/Licenses).
// Every fact here comes from docs/third-party, README.md and the vendored LICENSE files.
import SwiftUI

struct OpenSourceComponent: Identifiable, Hashable {
    let id: String
    let name: String
    let licence: String
    /// The project's own notice, word for word; nil where the repository records none.
    let notice: String?
    let source: URL?
    /// What the app takes from it.
    let use: String
    /// The bundled licence text, `Resources/Licenses/<file>.txt`.
    let file: String?

    static var all: [OpenSourceComponent] {
        [
            OpenSourceComponent(
                id: "yuedu", name: "Yuedu-reader", licence: "MPL-2.0", notice: nil,
                source: URL(string: "https://github.com/CHANG-JUI-LIN/Yuedu-reader/tree/cba03375ad378a69479ab37d89fd5f88970a0bcc"),
                use: homeText("The library, sources, home, settings and article screens are adapted from Yuedu-reader at commit cba03375. The adapted files remain under the Mozilla Public License 2.0."),
                file: "Yuedu-MPL-2.0"),
            OpenSourceComponent(
                id: "nook", name: "Nook", licence: "MIT", notice: "Copyright (c) 2026 Tim", source: nil,
                use: homeText("The article reader (NookKit) comes from Nook at commit 29def665."),
                file: "NookKit-MIT"),
            OpenSourceComponent(
                id: "readr", name: "Readr", licence: "MIT", notice: "Copyright (c) 2026 Readr contributors",
                source: URL(string: "https://github.com/readr-ai/readr/tree/acfa21a0a9dc48d9e7664e1e61295ff5a02c07ef"),
                use: homeText("The reader's visual language follows Readr's Marginalia design at commit acfa21a0."),
                file: "Readr-MIT"),
            OpenSourceComponent(
                id: "vreader", name: "VReader", licence: "MIT", notice: nil, source: nil,
                use: homeText("This app is built on VReader, whose read-me states the MIT licence."),
                file: nil),
            OpenSourceComponent(
                id: "readium", name: "Readium", licence: "BSD-3-Clause", notice: "Copyright (c) 2017, Readium", source: nil,
                use: homeText("EPUB books are read with the Readium toolkit."),
                file: "Readium-BSD-3-Clause"),
            OpenSourceComponent(
                id: "zipfoundation", name: "ZIPFoundation", licence: "MIT",
                notice: "Copyright (c) 2017-2024 Thomas Zoechling (https://www.peakstep.com)", source: nil,
                use: homeText("Bundled with Readium."), file: "ZIPFoundation-MIT"),
            OpenSourceComponent(
                id: "minizip", name: "Minizip", licence: "MIT", notice: "Copyright (c) 2015 Roy Marmelstein", source: nil,
                use: homeText("Bundled with Readium."), file: "Minizip-MIT"),
        ]
    }

    func text() -> String? {
        guard let file, let url = Bundle.main.url(forResource: file, withExtension: "txt", subdirectory: "Licenses")
                ?? Bundle.main.url(forResource: file, withExtension: "txt") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }
}

struct OpenSourceLicensesView: View {
    @Environment(\.openURL) private var openURL

    static var title: String { homeText("Source Code and Open Source Licences") }

    var body: some View {
        Form {
            ForEach(OpenSourceComponent.all) { component in
                Section {
                    VStack(alignment: .leading, spacing: DSSpacing.xs) {
                        Text(component.use)
                            .foregroundStyle(DSColor.textPrimary)
                        if let notice = component.notice {
                            Text(verbatim: notice)
                                .font(DSFont.caption)
                                .foregroundStyle(DSColor.textSecondary)
                        }
                    }
                    if let source = component.source {
                        Button {
                            openURL(source)
                        } label: {
                            row(icon: "chevron.left.forwardslash.chevron.right", title: homeText("Source Code"),
                                trailingIcon: "arrow.up.right")
                        }
                        .accessibilityIdentifier("licence.source.\(component.id)")
                    }
                    if component.file != nil {
                        NavigationLink {
                            LicenceTextView(component: component)
                        } label: {
                            row(icon: "doc.text", title: homeText("Licence Text"), trailingIcon: nil)
                        }
                        .accessibilityIdentifier("licence.text.\(component.id)")
                    }
                } header: {
                    Text(verbatim: "\(component.name) · \(component.licence)")
                        .foregroundStyle(DSColor.textSecondary)
                }
                .listRowBackground(DSColor.surface)
            }
        }
        .yueduSettingsSurface()
        .navigationTitle(Self.title)
        .toolbarTitleDisplayMode(.inline)
        .accessibilityIdentifier("openSourceLicences")
    }

    private func row(icon: String, title: String, trailingIcon: String?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(DSFont.fixed(size: 18, weight: .medium))
                .frame(width: 28, height: 28)
                .foregroundStyle(DSColor.textPrimary)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(DSColor.textPrimary)
            Spacer(minLength: 12)
            if let trailingIcon {
                Image(systemName: trailingIcon)
                    .font(DSFont.caption)
                    .foregroundStyle(DSColor.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }
}

/// A licence as the project ships it. Left to right whatever the app's language: it is English.
private struct LicenceTextView: View {
    let component: OpenSourceComponent

    var body: some View {
        ScrollView {
            Text(verbatim: component.text() ?? "")
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(DSColor.textPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(DSSpacing.lg)
                .environment(\.layoutDirection, .leftToRight)
        }
        .yueduSettingsSurface()
        .navigationTitle(Text(verbatim: "\(component.name) · \(component.licence)"))
        .toolbarTitleDisplayMode(.inline)
        .accessibilityIdentifier("licence.textView.\(component.id)")
    }
}
