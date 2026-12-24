// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Adapted from CHANG-JUI-LIN/Yuedu-reader cba03375ad378a69479ab37d89fd5f88970a0bcc.
// Modules/Features/RSS/ — ReaderStore owns all data and extraction in this host.
import SwiftUI
import NookKit

enum RSSArticleReaderMode: String, CaseIterable, Identifiable {
    case feed
    case reader

    var id: String { rawValue }

    var title: String {
        switch self {
        case .feed:
            return String(localized: "Summary", bundle: .module)
        case .reader:
            return String(localized: "Reader View", bundle: .module)
        }
    }
}

struct RSSArticleHTMLDocument: Equatable {
    var title: String
    var html: String
    var baseURL: URL?
}

enum RSSArticleHTMLRenderer {
    static func render(
        article: Article,
        source: Feed?,
        mode: RSSArticleReaderMode,
        bodyHTML: String,
        fallbackText: String,
        isLoading: Bool,
        errorMessage: String?
    ) -> RSSArticleHTMLDocument {
        let title = article.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? String(localized: "Untitled", bundle: .module)
            : article.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let sourceName = source?.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let author = article.authors.first?.trimmingCharacters(in: .whitespacesAndNewlines)
        let byline = author?.isEmpty == false ? author! : ""


        let articleURL = InAppWebURL(article.url)?.url
        let body = bodyHTML.isEmpty ? "<p>" + escape(fallbackText).replacingOccurrences(of: "\n", with: "<br>") + "</p>" : bodyHTML
        let loadingHTML = isLoading ? #"<div class="readerState">"# + escape(String(localized: "Fetching full text…", bundle: .module)) + "</div>" : ""
        let errorHTML = errorMessage.map { #"<div class="readerError">"# + escape($0) + "</div>" } ?? ""
        let sourceLabel = escape(sourceName?.isEmpty == false ? sourceName! : mode.title)

        let sourceURL = source.flatMap { InAppWebURL($0.siteURL)?.url } ?? articleURL
        let sourceHref = sourceURL.map { linkAttributes($0.absoluteString) } ?? ""
        let preferredLink = articleURL?.absoluteString ?? ""
        let preferredLinkAttributes = preferredLink.isEmpty ? "" : linkAttributes(preferredLink)
        let dateText = Optional(article.publishedAt).map { displayDateFormatter.string(from: $0) } ?? ""
        let feedLinkLine = #"<a class="feedlink"\#(sourceHref)>\#(sourceLabel)</a>"#
        let bylineHTML = byline.isEmpty ? "" : "<br />\(escape(byline))"
        let datelineHTML = dateText.isEmpty ? "" : #"<div class="articleDateline"><a\#(preferredLinkAttributes)>\#(escape(dateText))</a></div>"#

        let avatarHTML = escape(String(sourceLabel.prefix(1)))
        let baseURL = articleURL?.deletingLastPathComponent()
        let baseTag = baseURL.map { #"<base href="\#(escape($0.absoluteString))">"# } ?? ""

        let articleTemplate = """
        <div class="headerContainer">
          <table class="headerTable">
            <tbody>
              <tr>
                <td class="header leftAlign">\(feedLinkLine)\(bylineHTML)</td>
                <td class="header rightAlign avatar">\(avatarHTML)</td>
              </tr>
            </tbody>
          </table>
        </div>
        <div class="articleTitle"><h1><a\(preferredLinkAttributes)>\(escape(title))</a></h1></div>
        \(datelineHTML)
        \(loadingHTML)
        \(errorHTML)
        <div id="bodyContainer" data-progress="" class="articleBody rss-reader-body">\(escape(body))</div>
        """

        let html = """
        <!doctype html>
        <html dir="auto">
        <head>
          <meta charset="utf-8">
          <meta name="referrer" content="no-referrer">
          <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src https:; form-action 'none'; frame-src 'none'">
          <title>\(escape(title))</title>
          <meta name="viewport" content="width=device-width, initial-scale=1">
          \(baseTag)
          <style>\(articleStyleSheet)</style>
        </head>
        <body>
          \(articleTemplate)

        </body>
        </html>
        """

        return RSSArticleHTMLDocument(
            title: title,
            html: html,
            baseURL: baseURL
        )
    }

    private static var displayDateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = .autoupdatingCurrent
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }

    private static func linkAttributes(_ urlString: String) -> String {
        guard !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return ""
        }
        return #" href="\#(escape(urlString))""#
    }
    // Structure and class names follow NetNewsWire's MIT-licensed article renderer
    // (`ArticleRenderer`, `template.html`, `page.html`, and `stylesheet.css`).
    private static var articleStyleSheet: String {
        """
        :root {
          color-scheme: light dark;
          font: -apple-system-body;
          font-size: 17px;
          --body-background-color: #ffffff;
          --body-text-color: #111111;
          --secondary-text-color: #777777;
          --divider-color: rgba(0, 0, 0, 0.14);
          --primary-accent-color: #086AEE;
          --error-color: #c62828;
        }
        @media (prefers-color-scheme: dark) {
          :root {
            --body-background-color: #111111;
            --body-text-color: #eeeeee;
            --secondary-text-color: #9b9b9b;
            --divider-color: rgba(255, 255, 255, 0.18);
            --error-color: #ff6b6b;
          }
        }
        html {
          background-color: var(--body-background-color);
          color: var(--body-text-color);
          -webkit-text-size-adjust: none;
        }
        body {
          margin-top: 3px;
          margin-bottom: 20px;
          margin-left: auto;
          margin-right: auto;
          max-width: 44em;
          padding-left: 20px;
          padding-right: 20px;
          padding-bottom: 120px;
          word-wrap: break-word;
          word-break: break-word;
          -webkit-hyphens: auto;
          overflow-x: hidden;
        }
        a {
          color: var(--primary-accent-color);
          text-decoration-color: var(--primary-accent-color);
          text-decoration-thickness: 0.055em;
          text-underline-offset: 0.16em;
        }
        img,
        video {
          height: auto;
          max-width: 100%;
        }
        figure {
          margin: 0 0 1.25em;
        }
        figcaption,
        small {
          color: var(--secondary-text-color);
          display: block;
          font-size: 0.85em;
          line-height: 1.45em;
          margin-top: 0.45em;
        }
        .headerContainer {
          margin-bottom: 0.5em;
        }
        .headerTable {
          height: 68px;
          width: 100%;
        }
        .header {
          color: var(--secondary-text-color);
          font-size: 0.95em;
          line-height: 1.35em;
          vertical-align: middle;
        }
        /* By reading direction: fixed sides pushed a Hebrew feed's name and letter to the middle. */
        .leftAlign {
          text-align: start;
        }
        .rightAlign {
          text-align: end;
        }
        .avatar {
          width: 58px;
        }
        #nnwImageIcon {
          background: rgba(128, 128, 128, 0.12);
          border-radius: 8px;
          object-fit: cover;
        }
        .feedlink {
          font-weight: bold;
        }
        .articleTitle {
          border-top: 1px solid var(--divider-color);
          padding-top: 1.1em;
        }
        .articleTitle h1 {
          font-size: 1.5rem;
          line-height: 1.16em;
          margin: 0 0 0.28em;
        }
        .articleTitle h1 a {
          color: var(--body-text-color);
          text-decoration: none;
        }
        .articleDateline {
          color: var(--secondary-text-color);
          font-weight: bold;
          font-variant-caps: all-small-caps;
          letter-spacing: 0.025em;
          margin-bottom: 5px;
        }
        .articleDateline a {
          color: var(--secondary-text-color);
          text-decoration: none;
        }
        .articleBody {
          font-size: 1em;
          line-height: 1.6em;
          margin-top: 20px;
        }
        .articleBody p,
        .articleBody blockquote,
        .articleBody ul,
        .articleBody ol,
        .articleBody pre {
          margin-top: 0;
          margin-bottom: 1.45em;
        }
        .articleBody footer {
          color: var(--body-text-color);
          margin-top: 2em;
        }
        .articleBody footer p {
          margin-bottom: 1.15em;
        }
        .articleBody blockquote {
          border-left: 0.22em solid var(--divider-color);
          color: var(--secondary-text-color);
          margin-left: 0;
          padding-left: 1em;
        }
        .articleBody h2,
        .articleBody h3 {
          line-height: 1.28em;
          margin: 1.35em 0 0.65em;
        }
        .articleBody img {
          display: block;
          margin: 0.85em auto;
        }
        .articleBody table {
          display: block;
          max-width: 100%;
          overflow-x: auto;
        }
        pre,
        code {
          font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, monospace;
          white-space: pre-wrap;
        }
        .readerState {
          color: var(--secondary-text-color);
          font-size: 0.875em;
          margin: 1em 0;
        }
        .readerError {
          color: var(--error-color);
          font-size: 0.875em;
          margin: 1em 0;
        }
        ::selection {
          background: rgba(8, 106, 238, 0.24);
        }
        .x-netnewswire-hide,
        .x-netnewswire-ad,
        .feedflare,
        .sharedaddy,
        .sharedaddy.sd-sharing-enabled {
          display: none !important;
        }
        """
    }

    private static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
}
