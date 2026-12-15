// Purpose: Executable regression coverage for continuous EPUB prepend/eviction
// anchoring. The production generators run in JavaScriptCore against a small
// geometry model with browser scrollTop clamping. Real WKWebView positional
// replay is separate evidence; this model is not a touch/browser acceptance test.

import Foundation
import JavaScriptCore
import Testing
@testable import vreader

@Suite("EPUB continuous-scroll anchor conservation (JSC)")
struct EPUBContinuousScrollAnchorTests {
    private func body() -> EPUBChapterBody {
        EPUBChapterBody(spineIndex: 1, href: "one.xhtml",
                        bodyHTML: "<p>previous chapter</p>", scopedStyleHTML: "")
    }

    private func context(nativeAnchoring: Bool = false) -> JSContext {
        let context = JSContext()!
        context.exceptionHandler = { _, exception in
            Issue.record("JavaScript exception: \(exception?.toString() ?? "?")")
        }
        context.evaluateScript("""
        var window = this;
        var __sections = [];
        var __top = 0;
        var __nativeAnchoring = \(nativeAnchoring ? "true" : "false");
        var __newHeight = 1200;
        function __height() {
            return Math.max(900, __sections.reduce(function(sum, section) {
                return sum + section.offsetHeight;
            }, 0));
        }
        function __clamp() {
            __top = Math.max(0, Math.min(__top, __height() - 900));
        }
        function __makeSection(index, height) {
            var section = {
                index: index, offsetHeight: height, isConnected: true,
                getBoundingClientRect: function() {
                    var top = 37 + this.offsetTop - __root.scrollTop;
                    return { top: top, bottom: top + this.offsetHeight };
                },
                remove: function() {
                    var wasAbove = this.offsetTop < __top;
                    __sections.splice(__sections.indexOf(this), 1);
                    this.isConnected = false;
                    if (__nativeAnchoring && wasAbove) { __top -= this.offsetHeight; }
                    // A browser clamps the old offset as soon as layout shrinks.
                    __clamp();
                }
            };
            Object.defineProperty(section, 'offsetTop', { get: function() {
                var total = 0;
                for (var i = 0; i < __sections.indexOf(this); i++) {
                    total += __sections[i].offsetHeight;
                }
                return total;
            }});
            return section;
        }
        var __root = {
            clientHeight: 900, clientTop: 0,
            getBoundingClientRect: function() { return { top: 37 }; },
            querySelectorAll: function() { return __sections; },
            insertAdjacentHTML: function(position, html) {
                var index = Number(html.match(/data-vreader-spine-index="([0-9]+)"/)[1]);
                var section = __makeSection(index, __newHeight);
                if (position === 'afterbegin') {
                    __sections.unshift(section);
                    if (__nativeAnchoring) { __top += __newHeight; }
                } else {
                    __sections.push(section);
                }
                __clamp();
            }
        };
        Object.defineProperties(__root, {
            scrollTop: { get: function() { __clamp(); return __top; },
                         set: function(value) { __top = value; __clamp(); } },
            scrollHeight: { get: __height },
            childElementCount: { get: function() { return __sections.length; } }
        });
        var document = {
            getElementById: function() { return __root; },
            querySelector: function(selector) {
                var index = Number(selector.match(/data-vreader-spine-index="([0-9]+)"/)[1]);
                return __sections.find(function(section) { return section.index === index; }) || null;
            }
        };
        function __fixture(tailHeight) {
            __sections = [__makeSection(2, 1590), __makeSection(3, 1975),
                          __makeSection(4, tailHeight)];
            __root.scrollTop = 1750;
        }
        function __targetY() {
            var section = __sections.find(function(section) { return section.index === 3; });
            return section.getBoundingClientRect().top - __root.getBoundingClientRect().top + 240;
        }
        """)
        return context
    }

    private func number(_ expression: String, in context: JSContext) -> Double {
        context.evaluateScript(expression)?.toDouble() ?? .nan
    }

    @Test("the engine owns anchoring for chapter and delayed-size changes")
    func bootstrapDisablesBrowserAnchoring() {
        let html = EPUBContinuousScrollJS.bootstrapDocumentHTML(themeCSS: "")
        #expect(html.contains("overflow-anchor: none"))
    }

    @Test("prepend conserves the visible coordinate, even if the browser already compensated",
          arguments: [false, true])
    func prependPreservesVisibleCoordinate(nativeAnchoring: Bool) {
        let context = context(nativeAnchoring: nativeAnchoring)
        context.evaluateScript("__fixture(275);")
        let before = number("__targetY()", in: context)
        context.evaluateScript(EPUBContinuousScrollJS.prependChapterSectionJS(body(), dividerTitle: nil))
        #expect(before == 80)
        #expect(number("__targetY()", in: context) == before)
        #expect(number("__sections[0].index", in: context) == 1)
    }

    @Test("eviction above conserves the coordinate despite browser scrollTop clamping",
          arguments: [275, 1375])
    func evictionAbovePreservesVisibleCoordinate(tailHeight: Int) {
        let context = context()
        context.evaluateScript("__fixture(\(tailHeight));")
        let before = number("__targetY()", in: context)
        context.evaluateScript(EPUBContinuousScrollJS.removeChapterSectionJS(spineIndex: 2))
        #expect(before == 80)
        #expect(number("__targetY()", in: context) == before)
        #expect(number("__sections.length", in: context) == 2)
    }

    @Test("eviction below does not displace the visible chapter")
    func evictionBelowPreservesVisibleCoordinate() {
        let context = context()
        context.evaluateScript("__fixture(275);")
        let before = number("__targetY()", in: context)
        context.evaluateScript(EPUBContinuousScrollJS.removeChapterSectionJS(spineIndex: 4))
        #expect(number("__targetY()", in: context) == before)
    }

    @Test("an absent eviction target is a no-op")
    func absentSectionIsNoOp() {
        let context = context()
        context.evaluateScript("__fixture(275);")
        context.evaluateScript(EPUBContinuousScrollJS.removeChapterSectionJS(spineIndex: 99))
        #expect(number("__root.scrollTop", in: context) == 1750)
        #expect(number("__sections.length", in: context) == 3)
    }

    @Test("prepending into an empty root starts at its first line")
    func emptyRootStartsAtTop() {
        let context = context()
        context.evaluateScript("__newHeight = 1975;")
        context.evaluateScript(EPUBContinuousScrollJS.prependChapterSectionJS(body(), dividerTitle: nil))
        #expect(number("__root.scrollTop", in: context) == 0)
        #expect(number("__sections.length", in: context) == 1)
    }

    @Test("removing the only section leaves the empty root at zero")
    func removingOnlySectionClampsToZero() {
        let context = context()
        context.evaluateScript("__sections = [__makeSection(2, 1590)]; __root.scrollTop = 500;")
        context.evaluateScript(EPUBContinuousScrollJS.removeChapterSectionJS(spineIndex: 2))
        #expect(number("__root.scrollTop", in: context) == 0)
        #expect(number("__sections.length", in: context) == 0)
    }
}
