// Focused host-lifecycle regression. The real host source is evaluated with
// deferred Foliate-view operations; this is not DOM, WebKit or native acceptance.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const hostPath = process.argv[2];
assert.ok(hostPath, 'explicit host source required');

function deferred() {
    let resolve, reject;
    const promise = new Promise((r, j) => { resolve = r; reject = j; });
    return { promise, resolve, reject };
}

function fixture() {
    const source = fs.readFileSync(hostPath, 'utf8');
    assert.deepEqual(source.match(/^import .*$/gm), [
        "import './view.js'",
        "import { Overlayer } from './overlayer.js'",
    ]);
    const messages = [];
    const requests = [];
    const view = {
        book: null,
        closeCount: 0,
        addEventListener() {},
        close() { this.closeCount++; this.book = null; },
        async open(book) {
            const gate = deferred();
            requests.push({ book, gate });
            await gate.promise;
            this.book = book;
        },
    };
    const context = vm.createContext({
        window: { webkit: { messageHandlers: {
            'book-ready': { postMessage: detail => messages.push(['book-ready', detail]) },
            error: { postMessage: detail => messages.push(['error', detail]) },
        }}},
        document: { getElementById: id => { assert.equal(id, 'view'); return view; } },
        console: { warn() {}, error() {} },
    });
    vm.runInContext(source.replace(/^import .*\n/gm, ''), context, {
        filename: hostPath, timeout: 1000,
    });
    return { api: context.window.readerAPI, view, messages, requests };
}

const book = (title, sectionCount = 1) => ({
    metadata: { title }, sections: Array.from({ length: sectionCount }, () => ({})),
});

test('close during pending open does not publish a late book or resurrect readiness', async () => {
    const h = fixture();
    const opening = h.api.open(book('closed book'));
    h.api.close();
    h.requests[0].gate.resolve();
    await opening;
    assert.equal(h.api.getState().bookReady, false, 'closed host must remain not ready');
    assert.equal(h.api.getState().sections, 0);
    assert.equal(h.view.closeCount, 1);
    assert.deepEqual(h.messages, [], 'no stale book-ready after close');
});

test('a pending open rejected after close does not publish an obsolete error', async () => {
    const h = fixture();
    const opening = h.api.open(book('closed failure'));
    h.api.close();
    h.requests[0].gate.reject(new Error('late obsolete failure'));
    await opening;
    assert.equal(h.api.getState().bookReady, false);
    assert.deepEqual(h.messages, [], 'closed request cannot report an error into the host');
});

test('a superseded open failure does not report into a newer successful book', async () => {
    const h = fixture();
    const oldOpening = h.api.open(book('old'));
    const currentOpening = h.api.open(book('current'));
    h.requests[1].gate.resolve();
    await currentOpening;
    h.requests[0].gate.reject(new Error('old failure after replacement'));
    await oldOpening;
    assert.equal(h.api.getState().bookReady, true);
    assert.equal(h.messages.length, 1);
    assert.equal(h.messages[0][0], 'book-ready');
    assert.equal(h.messages[0][1].title, 'current');
});

test('the current successful open still publishes its exact metadata once', async () => {
    const h = fixture();
    const opening = h.api.open(book('current successful book'));
    h.requests[0].gate.resolve();
    await opening;
    assert.equal(h.api.getState().bookReady, true);
    assert.equal(h.api.getState().sections, 1);
    assert.equal(h.messages.length, 1);
    assert.equal(h.messages[0][0], 'book-ready');
    assert.equal(h.messages[0][1].title, 'current successful book');
});

test('the current rejected open still reports its failure once', async () => {
    const h = fixture();
    const opening = h.api.open(book('current rejected book'));
    h.requests[0].gate.reject(new Error('current failure'));
    await opening;
    assert.equal(h.api.getState().bookReady, false);
    assert.equal(h.messages.length, 1);
    assert.equal(h.messages[0][0], 'error');
    assert.equal(h.messages[0][1].message, 'current failure');
});

test('close and reopen keep late old success out of host metadata and events', async () => {
    const h = fixture();
    const oldOpening = h.api.open(book('old closed book'));
    h.api.close();
    const currentOpening = h.api.open(book('reopened current book', 2));
    h.requests[1].gate.resolve();
    await currentOpening;
    h.requests[0].gate.resolve();
    await oldOpening;
    assert.equal(h.api.getState().bookReady, true);
    assert.equal(h.api.getState().sections, 2, 'host must retain the newer book');
    assert.equal(h.messages.length, 1, 'only the current open may publish book-ready');
    assert.equal(h.messages[0][0], 'book-ready');
    assert.equal(h.messages[0][1].title, 'reopened current book');
    // Deliberately no assertion about view.book: overlapping renderer operations
    // need a separate renderer-lifecycle contract. This test owns host publishing.
});

test('close and reopen keep late old rejection out of host errors', async () => {
    const h = fixture();
    const oldOpening = h.api.open(book('old closed book'));
    h.api.close();
    const currentOpening = h.api.open(book('reopened current book', 2));
    h.requests[1].gate.resolve();
    await currentOpening;
    h.requests[0].gate.reject(new Error('closed generation failed late'));
    await oldOpening;
    assert.equal(h.api.getState().bookReady, true);
    assert.equal(h.api.getState().sections, 2, 'host must retain the newer book');
    assert.equal(h.messages.length, 1, 'closed generation must not report into the new book');
    assert.equal(h.messages[0][0], 'book-ready');
    assert.equal(h.messages[0][1].title, 'reopened current book');
});
