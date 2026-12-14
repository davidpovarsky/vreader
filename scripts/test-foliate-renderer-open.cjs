const test = require('node:test')
const assert = require('node:assert/strict')
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')

// Evaluate the complete, unmodified view.js as an ES module. Only its imported
// dependencies and DOM/renderer boundaries are controlled. No browser, WebKit,
// real EPUB parsing, renderer internals, or memory measurement is claimed.
const sourcePath = path.resolve(process.argv[2])
const source = fs.readFileSync(sourcePath, 'utf8')

function deferred() {
    let resolve, reject
    const promise = new Promise((yes, no) => { resolve = yes; reject = no })
    return { promise, resolve, reject }
}

function gate() {
    return { entered: deferred(), release: deferred() }
}

function book(title, sections = 1, layout = 'reflowable') {
    return {
        metadata: { title, language: 'he' },
        rendition: { layout },
        sections: Array.from({ length: sections }, (_, index) => ({ id: `${title}-${index}` })),
        toc: [{ label: `${title}-toc` }],
        pageList: [{ label: `${title}-pages` }],
        splitTOCHref() {},
        getTOCFragment() {},
    }
}

async function harness() {
    const renderers = []
    const books = new Map()
    const fetchGates = new Map()
    const importGates = new Map()
    class Element extends EventTarget {
        constructor() { super(); this.style = { removeProperty() {} } }
        hasAttribute() { return false }
        attachShadow() {
            const root = { children: [], append(node) {
                if (node.parent) node.remove()
                this.children.push(node)
                node.parent = this
            } }
            this.testRoot = root
            return root
        }
    }
    class Renderer extends EventTarget {
        constructor(tag) { super(); this.tag = tag; this.destroyCount = 0; renderers.push(this) }
        setAttribute() {}
        open(value) { this.openedBook = value }
        destroy() { this.destroyCount++ }
        remove() {
            if (this.parent) {
                this.parent.children.splice(this.parent.children.indexOf(this), 1)
                this.parent = null
            }
        }
    }
    class TOCProgress {
        async init({ toc }) {
            this.label = toc[0]?.label
            const held = toc[0]?.gate
            if (held) { held.entered.resolve(); await held.release.promise }
        }
        getProgress() { return this.label }
    }
    class SectionProgress {
        constructor(sections) { this.sectionFractions = sections.map((_, i) => i / sections.length) }
    }
    class BlobReader { constructor(file) { this.file = file } }
    class ZipReader {
        constructor(reader) { this.file = reader.file }
        async getEntries() {
            return [{ filename: 'fixture-key', getData: async () => this.file.name, uncompressedSize: 1 }]
        }
    }
    class EPUB {
        constructor(loader) { this.loader = loader }
        async init() {
            const key = await this.loader.loadText('fixture-key')
            assert.ok(books.has(key), `missing controlled book ${key}`)
            return books.get(key)
        }
    }
    const context = vm.createContext({
        HTMLElement: Element, EventTarget, Event,
        CustomEvent: class extends Event { constructor(name, options) { super(name, options); this.detail = options?.detail } },
        console, setTimeout, clearTimeout, Intl, URL, File, Blob, TextDecoder,
        document: { createElement(tag) {
            assert.ok(['foliate-paginator', 'foliate-fxl'].includes(tag))
            return new Renderer(tag)
        } },
        customElements: { define() {} },
        fetch: async url => {
            const key = new URL(url).pathname
            const held = fetchGates.get(key)
            if (held) { held.entered.resolve(); await held.release.promise }
            return { ok: true, url, blob: async () => new Blob([new Uint8Array([0x50, 0x4b, 0x03, 0x04])]) }
        },
    })
    const exports = new Map([
        ['./epubcfi.js', {}],
        ['./progress.js', { TOCProgress, SectionProgress }],
        ['./overlayer.js', { Overlayer: class {} }],
        ['./text-walker.js', { textWalker() {} }],
        ['./vendor/zip.js', { configure() {}, ZipReader, BlobReader, TextWriter: class {}, BlobWriter: class {} }],
        ['./epub.js', { EPUB }],
        ['./paginator.js', {}],
        ['./fixed-layout.js', {}],
    ])
    const modules = new Map()
    for (const [name, values] of exports) {
        const module = new vm.SyntheticModule(Object.keys(values), function () {
            for (const [key, value] of Object.entries(values)) this.setExport(key, value)
        }, { context, identifier: name })
        await module.link(() => { throw new Error('Unexpected synthetic import') })
        await module.evaluate()
        modules.set(name, module)
    }
    const module = new vm.SourceTextModule(source, {
        context, identifier: sourcePath,
        importModuleDynamically: async name => {
            const held = importGates.get(name)
            if (held) { held.entered.resolve(); await held.release.promise }
            assert.ok(modules.has(name), `unexpected dynamic import ${name}`)
            return modules.get(name)
        },
    })
    await module.link(name => {
        assert.ok(modules.has(name), `unexpected static import ${name}`)
        return modules.get(name)
    })
    await module.evaluate()
    const view = new module.namespace.View()
    return { view, renderers, books, fetchGates, importGates }
}

function snapshot(h) {
    return {
        book: h.view.book?.metadata.title,
        rendererBook: h.view.renderer?.openedBook?.metadata.title,
        children: h.view.testRoot.children.map(x => x.openedBook?.metadata.title),
        renderers: h.renderers.map(x => ({ book: x.openedBook?.metadata.title, tag: x.tag, destroyed: x.destroyCount, attached: Boolean(x.parent) })),
    }
}

test('current open and close create and destroy exactly one renderer', async () => {
    const h = await harness()
    const current = book('current', 2)
    await h.view.open(current)
    assert.equal(h.view.book, current)
    assert.equal(h.view.renderer.openedBook, current)
    assert.equal(h.view.testRoot.children.length, 1)
    h.view.close()
    assert.equal(h.view.testRoot.children.length, 0)
    assert.equal(h.renderers[0].destroyCount, 1)
})

test('close during makeBook must not mount a late renderer', async t => {
    const h = await harness(), held = gate()
    h.books.set('/old.epub', book('old'))
    h.fetchGates.set('/old.epub', held)
    const pending = h.view.open('https://fixture.invalid/old.epub')
    await held.entered.promise
    h.view.close()
    held.release.resolve()
    await pending
    t.diagnostic(JSON.stringify(snapshot(h)))
    assert.equal(h.view.testRoot.children.length, 0)
    assert.equal(h.renderers.length, 0)
})

test('close and reopen while makeBook is pending must retain the current book and renderer', async t => {
    const h = await harness(), held = gate()
    const current = book('current', 2)
    h.books.set('/old.epub', book('old'))
    h.fetchGates.set('/old.epub', held)
    const pending = h.view.open('https://fixture.invalid/old.epub')
    await held.entered.promise
    h.view.close()
    await h.view.open(current)
    const currentRenderer = h.view.renderer
    held.release.resolve()
    await pending
    const beforeClose = snapshot(h)
    h.view.close()
    t.diagnostic(JSON.stringify({ beforeClose, afterClose: snapshot(h) }))
    assert.equal(beforeClose.book, 'current')
    assert.equal(beforeClose.rendererBook, 'current')
    assert.deepEqual(beforeClose.children, ['current'])
    assert.equal(h.view.testRoot.children.length, 0)
    assert.equal(currentRenderer.destroyCount, 1)
})

for (const stage of ['toc', 'pageList']) {
    test(`close and reopen while ${stage} progress is pending must not replace the renderer`, async t => {
        const h = await harness(), held = gate()
        const old = book('old'), current = book('current', 2)
        old[stage][0].gate = held
        const pending = h.view.open(old)
        await held.entered.promise
        h.view.close()
        await h.view.open(current)
        const currentRenderer = h.view.renderer
        held.release.resolve()
        await pending
        const beforeClose = snapshot(h)
        h.view.close()
        t.diagnostic(JSON.stringify({ beforeClose, afterClose: snapshot(h) }))
        assert.equal(beforeClose.book, 'current')
        assert.equal(beforeClose.rendererBook, 'current')
        assert.deepEqual(beforeClose.children, ['current'])
        assert.equal(h.view.testRoot.children.length, 0)
        assert.equal(currentRenderer.destroyCount, 1)
    })
}

test('close and reopen while fixed-layout import is pending must retain the new paginator', async t => {
    const h = await harness(), held = gate()
    h.importGates.set('./fixed-layout.js', held)
    const pending = h.view.open(book('old', 1, 'pre-paginated'))
    await held.entered.promise
    h.view.close()
    await h.view.open(book('current', 2))
    const currentRenderer = h.view.renderer
    held.release.resolve()
    await pending
    const beforeClose = snapshot(h)
    h.view.close()
    t.diagnostic(JSON.stringify({ beforeClose, afterClose: snapshot(h) }))
    assert.equal(beforeClose.book, 'current')
    assert.equal(beforeClose.rendererBook, 'current')
    assert.deepEqual(beforeClose.children, ['current'])
    assert.equal(currentRenderer.tag, 'foliate-paginator')
    assert.equal(h.view.testRoot.children.length, 0)
    assert.equal(currentRenderer.destroyCount, 1)
})

test('close and reopen while paginator import is pending must retain the new fixed-layout renderer', async t => {
    const h = await harness(), held = gate()
    h.importGates.set('./paginator.js', held)
    const pending = h.view.open(book('old'))
    await held.entered.promise
    h.view.close()
    await h.view.open(book('current', 2, 'pre-paginated'))
    const currentRenderer = h.view.renderer
    held.release.resolve()
    await pending
    const beforeClose = snapshot(h)
    h.view.close()
    t.diagnostic(JSON.stringify({ beforeClose, afterClose: snapshot(h) }))
    assert.equal(beforeClose.book, 'current')
    assert.equal(beforeClose.rendererBook, 'current')
    assert.deepEqual(beforeClose.children, ['current'])
    assert.equal(currentRenderer.tag, 'foliate-fxl')
    assert.equal(h.view.testRoot.children.length, 0)
    assert.equal(currentRenderer.destroyCount, 1)
})
