// Run with node --test. Exercise the real layout methods without creating WebKit frames.
const assert = require('node:assert/strict')
const { readFileSync } = require('node:fs')
const { resolve } = require('node:path')
const { test } = require('node:test')
const { runInNewContext } = require('node:vm')

function loadLayout(file) {
    const source = readFileSync(resolve(__dirname, '../../../vreader/Services/Foliate/JS', file), 'utf8')
    // esbuild emits an anonymous class and registers it under the same element name.
    const end = source.search(/customElements\.define\(['"]foliate-fxl['"]/)
    const start = source.lastIndexOf('extends HTMLElement', end)
    assert.ok(start >= 0 && end > start, file)
    return runInNewContext(`class FixedLayout ${source.slice(start, end)}\nFixedLayout`, {
        HTMLElement: class { attachShadow() { return {} } },
        ResizeObserver: class { observe() {} },
        CSSStyleSheet: class { replaceSync() {} },
    }, { filename: file })
}

for (const file of ['fixed-layout.js', 'foliate-bundle.js']) {
    const FixedLayout = loadLayout(file)
    for (const dir of ['ltr', 'rtl']) {
        const [first, second] = dir === 'ltr' ? ['left', 'right'] : ['right', 'left']
        const check = (name, pages, expected, spread) => test(`${file} ${dir} ${name}`, () => {
            const layout = new FixedLayout()
            const sections = pages.map(pageSpread => ({ pageSpread }))
            layout.open({ dir, sections, rendition: { spread } })
            const positions = sections.map(section => {
                const position = layout.getSpreadOf(section)
                return position && [position.index, position.side]
            })
            assert.deepEqual(positions, expected)
        })

        check('consecutive centers', ['center', 'center', 'center'],
            [[0, 'center'], [1, 'center'], [2, 'center']])
        check('centers between paired pages', [first, second, 'center', 'center', first, second],
            [[0, first], [0, second], [1, 'center'], [2, 'center'], [3, first], [3, second]])
        check('cover alone', [null], [[0, second]])
        check('cover and two pairs', [null, null, null, null, null],
            [[0, second], [1, first], [1, second], [2, first], [2, second]])
        check('centered cover and odd body', ['center', null, null, null],
            [[0, 'center'], [1, first], [1, second], [2, first]])
        check('repeated explicit sides', [first, first, second, second],
            [[0, first], [1, first], [1, second], [2, second]])
        check('spreads disabled', [first, second, null],
            [[0, 'center'], [1, 'center'], [2, 'center']], 'none')
    }
}
