# 0004: The WebDAV backup folder is Asufot

**Status:** accepted, 2026-12-23, owner request (the app's correct name everywhere).

- New backups, blobs and temporary uploads go to `Asufot/`, on iOS and Android.
- `VReader/` is still listed and restored from. The app adds, moves and cleans up nothing there. A
  backup in it is deleted only when the user deletes that backup.
- A blob already in `VReader/books/` with the right size is not uploaded again. The new manifest names
  it where it is. Restore downloads the exact path in the manifest, so old and new backups both work,
  and books not downloaded to this device keep a path that exists.
- If the old folder cannot be read for any reason except "not found", listing and backup fail with an
  error. A partial list would look like lost backups, and a guessed path could name a missing blob.
- The folder name is fixed text, not the brand name: it must be the same in every language and survive
  another rename. The `.vreader.zip` suffix marks the format and did not change.

Costs: new backups can depend on `VReader/books/`, so that folder must not be deleted by hand. A version
of the app from before this change does not see backups made after it.

Rejected: moving the old folder on the server (old manifests name full paths in it, and older versions
still use it); uploading every book again (doubles the storage used on the user's server).
