#if canImport(UIKit)
import Testing
import UIKit
@testable import vreader

@Suite("Readr live TXT layout keeps the same source and position")
@MainActor
struct ReadrTXTLayoutTransitionTests {
    @Test func continuousToPagedAndBackKeepsAnotherChapterAndTheSameLoader() async throws {
        let (vm, service) = await ReadrTXTLayoutFixture.viewModel()
        await vm.openContinuous(url: URL(fileURLWithPath: "/tmp/readr-layout.txt"))
        let loader = try #require(vm.chapterContentLoader)
        let chapters = try #require(vm.chapterIndex?.chapters)
        let local = (ReadrTXTLayoutFixture.texts[1] as NSString).range(of: "cafe\u{301}").location
        let global = chapters[1].globalStartUTF16 + local
        vm.updateScrollPosition(charOffsetUTF16: global)
        #expect(vm.canChangeReadingLayout)
        var commits: [ReadrTXTPreparedLayout] = []

        let paged = await vm.changeReadingLayout(to: .paged, sourceOffsetUTF16: global) { commits.append($0) }
        #expect(paged)
        #expect(!vm.isContinuousMode)
        #expect(vm.currentChapterIdx == 1)
        #expect(vm.currentChapterLocalUTF16 == local)
        #expect(vm.currentOffsetUTF16 == global)
        #expect(vm.currentChapterText == ReadrTXTLayoutFixture.texts[1])
        #expect(vm.chapterContentLoader === loader)
        #expect(vm.makeLocator().charOffsetUTF16 == global)

        let scrolled = await vm.changeReadingLayout(to: .scroll, sourceOffsetUTF16: global) { commits.append($0) }
        #expect(scrolled)
        #expect(vm.isContinuousMode)
        #expect(vm.continuousChunks?.joined() == ReadrTXTLayoutFixture.texts.joined())
        #expect(vm.continuousRestoreGlobalOffset == global)
        #expect(vm.currentOffsetUTF16 == global)
        #expect(vm.currentChapterLocalUTF16 == local)
        #expect(vm.chapterContentLoader === loader)
        #expect(commits.map(\.globalOffset) == [global, global])
        #expect(await service.chapterOpenCallCount == 1)
        #expect(await service.closeCallCount == 0)
        await vm.close()
    }

    @Test func bilingualDisplayOffsetNeverBecomesTheHandoffSourceOffset() async throws {
        let (vm, _) = await ReadrTXTLayoutFixture.viewModel()
        await vm.openContinuous(url: URL(fileURLWithPath: "/tmp/readr-layout.txt"))
        let chapter = try #require(vm.chapterIndex?.chapters[1])
        let source = ReadrTXTLayoutFixture.texts[1]
        let local = (source as NSString).range(of: "Second source").location + 7
        let global = chapter.globalStartUTF16 + local
        #expect(await vm.changeReadingLayout(to: .paged, sourceOffsetUTF16: global))
        let prefix = "Synthetic translation row\n"
        let prefixLength = prefix.utf16.count
        let length = source.utf16.count
        let map = BilingualDisplaySegmentMap(sourceLength: length, segments: [
            .synthetic(displayRange: 0..<prefixLength),
            .source(sourceRange: 0..<length, displayRange: prefixLength..<(prefixLength + length))
        ])
        let display = BilingualOffsetRouter.displayOffset(forSourceOffset: local, map: map)
        let navigator = NativeTextPageNavigator()
        navigator.paginate(text: prefix + source, font: .systemFont(ofSize: 18),
            viewportSize: CGSize(width: 270, height: 300))
        navigator.configureSpread(columns: 2)
        navigator.jumpToOffset(utf16Offset: display)
        let anchor = try #require(navigator.currentAnchorUTF16)
        let restoredSource = BilingualTXTBridgeDelegateAdapter.routeDisplayPositionToSource(
            displayOffset: anchor, map: map)
        #expect(restoredSource == local)
        vm.updateScrollPosition(charOffsetUTF16: restoredSource)
        #expect(await vm.changeReadingLayout(to: .scroll, sourceOffsetUTF16: vm.currentOffsetUTF16))
        #expect(vm.currentOffsetUTF16 == global)
        #expect(vm.continuousRestoreGlobalOffset == global)
        await vm.close()
    }

    @Test func aClosedBookCannotTransitionOrPublishAReplacementSurface() async {
        let (vm, _) = await ReadrTXTLayoutFixture.viewModel()
        await vm.openContinuous(url: URL(fileURLWithPath: "/tmp/readr-layout.txt"))
        await vm.close()
        var commits = 0
        let result = await vm.changeReadingLayout(to: .paged, sourceOffsetUTF16: 0) { _ in commits += 1 }
        #expect(!result)
        #expect(!vm.canChangeReadingLayout)
        #expect(commits == 0)
        #expect(vm.textContent == nil)
    }
}
#endif
