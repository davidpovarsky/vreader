import Foundation
import Testing
@testable import vreader

/// Guards the copies of the app name that `scripts/sync-brand.py` generates,
/// as they appear in the built app. Never spells the name out, so a rename
/// does not touch this file.
@Suite("App brand")
struct AppBrandTests {
    private func strings(_ table: String, _ language: String) throws -> [String: String] {
        let url = try #require(Bundle.main.url(
            forResource: table, withExtension: "strings", subdirectory: nil, localization: language))
        let data = try Data(contentsOf: url)
        return try #require(PropertyListSerialization.propertyList(from: data, options: 0, format: nil) as? [String: String])
    }

    @Test(arguments: ["en", "he"])
    func everyCopyUsesTheBrandName(language: String) throws {
        let brand = try strings("Brand", language)
        let name = try #require(brand["brand.name"])
        #expect(!name.isEmpty)
        #expect(try strings("InfoPlist", language)["CFBundleDisplayName"] == name)
        for key in ["brand.sharedItem", "brand.receiveSharedItem"] {
            let format = try #require(brand[key + ".format"])
            #expect(brand[key] == format.replacing("%@", with: name))
        }
    }

    @Test func fallbackDisplayNameIsTheEnglishName() throws {
        let fallback = Bundle.main.infoDictionary?["CFBundleDisplayName"] as? String
        let name = try strings("Brand", "en")["brand.name"]
        #expect(fallback == name)
    }

    /// Websites get the English name in every language: a header token must be ASCII.
    @Test func userAgentIsTheEnglishNameInASCII() throws {
        let name = try #require(try strings("Brand", "en")["brand.name"])
        #expect(AppBrand.userAgent == name.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") } + "/1.0")
        #expect(AppBrand.userAgent.allSatisfy { $0.isASCII })
    }

    @Test func accessorsResolve() {
        #expect(!AppBrand.name.hasPrefix("brand."))
        #expect(AppBrand.sharedItem.contains(AppBrand.name))
        #expect(AppBrand.receiveSharedItem.contains(AppBrand.name))
    }

    @Test func exportedFileNameKeepsTheExtension() {
        #expect(AppBrand.fileName(pathExtension: "epub") == AppBrand.fileName(pathExtension: "") + ".epub")
        #expect(!AppBrand.fileName(pathExtension: "").hasSuffix("."))
    }
}
