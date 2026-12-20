Readium Swift Toolkit 3.11.0, upstream revision d82f44f4f05d87add9e22a8b75abbd61dce745dd.
https://github.com/readium/swift-toolkit/tree/d82f44f4f05d87add9e22a8b75abbd61dce745dd

This local Swift package contains the three products linked by VReader and their
shared internal target. The EPUB font decoder uses CryptoKit's SHA-1 for the
existing IDPF format. The unlinked LCP, OPDS, adapters and test targets are omitted.

The Minizip C source comes from the previously resolved Zip 2.1.2 revision
67fa55813b9e7b3b9acee9c0ae501def28746d76. Readium continues to use its Minizip
opener without passwords. Minizip builds with NOCRYPT and NOUNCRYPT, and the
cipher implementation header is excluded. The reader rejects encrypted entries.
https://github.com/marmelroy/Zip/tree/67fa55813b9e7b3b9acee9c0ae501def28746d76/Zip/minizip

The Apple target ReadiumZIPFoundation contains the unchanged Sources/ZIPFoundation
directory from Readium's ZIPFoundation 3.0.1, including its privacy manifest.
Its license is in LICENSE-ZIPFoundation. SwiftPM identifies both this fork and
Hanlin's separate weichsel/ZIPFoundation dependency as zipfoundation. Keeping
Readium's original target local lets SwiftPM resolve Hanlin and CoreXLSX together.
https://github.com/readium/ZIPFoundation/tree/adb49c8bfe060cc187370b12fa081012a6440b86
