// Keep Foliate's zip.js reader and I/O classes, with encrypted entries disabled.
// Foliate never supplies a ZIP password. The cipher modules must stay outside
// both the standalone ZIP resource and the generated Foliate bundle.
import { readFile, writeFile } from 'node:fs/promises'
import path from 'node:path'
import { build } from 'esbuild'

const zipRoot = path.resolve('node_modules/@zip.js/zip.js')
const entry = path.join(zipRoot, 'lib/zip-core.js')
const entrySource = await readFile(entry, 'utf8')
const license = entrySource.slice(0, entrySource.indexOf('*/') + 2)
const disabledModules = new Set()

const result = await build({
    stdin: {
        contents: 'export { configure, ZipReader, BlobReader, TextWriter, BlobWriter } from "./node_modules/@zip.js/zip.js/lib/zip-core.js"',
        resolveDir: process.cwd(),
    },
    outfile: 'vendor/zip.js',
    bundle: true,
    format: 'esm',
    minify: true,
    metafile: true,
    banner: { js: license },
    plugins: [{
        name: 'no-zip-ciphers',
        setup(builder) {
            builder.onResolve({ filter: /\/(?:(?:aes|zip)-crypto-stream|common-crypto)\.js$/ }, args => {
                const source = path.resolve(args.resolveDir, args.path)
                if (!source.startsWith(path.join(zipRoot, 'lib/core/streams') + path.sep)) return
                const file = path.basename(source)
                disabledModules.add(file)
                return { path: file, namespace: 'disabled-zip-cipher' }
            })
            builder.onLoad({ filter: /.*/, namespace: 'disabled-zip-cipher' }, args => {
                if (args.path === 'common-crypto.js') {
                    // These error values also serve the unencrypted CRC path.
                    return { contents: [
                        'export const ERR_INVALID_PASSWORD = "Invalid password"',
                        'export const ERR_INVALID_SIGNATURE = "Invalid signature"',
                        'export const ERR_ABORT_CHECK_PASSWORD = "zipjs-abort-check-password"',
                    ].join('\n') }
                }
                const prefix = args.path.startsWith('aes') ? 'AES' : 'ZipCrypto'
                return { contents: [
                    'class UnsupportedZipCipher {',
                    '    constructor() { throw new Error("Encrypted ZIP entries are unsupported") }',
                    '}',
                    'export {',
                    '    UnsupportedZipCipher as ' + prefix + 'EncryptionStream,',
                    '    UnsupportedZipCipher as ' + prefix + 'DecryptionStream,',
                    '}',
                ].join('\n') }
            })
        },
    }],
    write: false,
})

const embeddedCiphers = Object.keys(result.metafile.inputs).some(file =>
    file.startsWith('node_modules/') && /(?:crypto-stream|sjcl|web-worker-inline)/.test(file))
if (disabledModules.size !== 3 || embeddedCiphers) {
    throw new Error('zip.js cipher imports changed. Review the generated ZIP reader before shipping.')
}
await writeFile(result.outputFiles[0].path, result.outputFiles[0].contents)
