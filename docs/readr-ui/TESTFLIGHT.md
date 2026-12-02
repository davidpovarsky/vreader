# VReader TestFlight build

Archive the shared vreader scheme in Release for generic iOS with
`-xcconfig Configuration/TestFlight.xcconfig`. This changes the application
target's bundle identifier to `com.itorah.vreader`. Normal builds keep
`com.vreader.app`. Unit and UI test identifiers are unchanged. Use the
team's App Store distribution profile for the exact TestFlight identifier.
Never apply a global PRODUCT_BUNDLE_IDENTIFIER override.

The two identifiers have separate iOS data containers. Keep the existing
app installed while transferring data. Before switching, complete a WebDAV
backup in the existing app, including book files, then configure that server
and restore in the new app. Verify books, annotations, reading positions and
AI conversation history in the destination. VReader annotation JSON provides
a narrower export/import route for matching books. Do not assume all local
preferences or Keychain credentials are transferred. Keep the original app
and backup until the user has checked the restored library.
