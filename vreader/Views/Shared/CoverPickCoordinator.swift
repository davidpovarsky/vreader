// Purpose: Shared library / Book Details custom-cover PhotosPicker flow.
// VReader retains its original cover store, book identity and coverVersion
// refresh contract. Each native presentation owns an immutable request so
// delayed selection/dismissal callbacks cannot be rebound to another book.
//
// @coordinates-with: LibraryView.swift, LibraryViewSheets.swift,
//   LibraryView+Body.swift, BookDetailsSheet.swift, CustomCoverStore.swift

import SwiftUI
import PhotosUI
import UIKit
import OSLog

private let log = Logger(subsystem: "com.vreader.app", category: "CoverPickCoordinator")

@Observable
@MainActor
final class CoverPickCoordinator {
    /// Owned by one native presentation. A plain retarget does not invalidate
    /// this request: a valid delayed selection can still save its original book.
    @Observable
    @MainActor
    final class Request {
        let id = UUID()
        let book: LibraryBookItem
        fileprivate var pickedItem: PhotosPickerItem?
        private var acceptsDelivery = true
        private var didClaimDelivery = false

        init(book: LibraryBookItem) {
            self.book = book
        }

        fileprivate func claimDelivery() -> Bool {
            guard acceptsDelivery, !didClaimDelivery else { return false }
            didClaimDelivery = true
            return true
        }

        fileprivate func invalidateUndeliveredSelection() {
            acceptsDelivery = false
        }
    }

    typealias ImageLoader = @MainActor () async -> UIImage?
    typealias SelectionReceiver = @MainActor (ImageLoader?) -> Task<Void, Never>?

    /// Current presentation mirrors, retained for the existing host contract.
    /// Selection delivery uses its captured Request.book, never this mutable book.
    var bookForCover: LibraryBookItem?
    var isPickerPresented: Bool = false
    var pickedItem: PhotosPickerItem?
    private(set) var coverVersion: Int = 0
    private(set) var presentationRequest: Request?

    var presentationRequestID: UUID? { presentationRequest?.id }

    /// Every explicit action gets a new request, including retrying the same
    /// unchanged book after cancellation. The modifier still presents later via
    /// onChange so the triggering context menu can dismiss first (bug #80).
    func present(for book: LibraryBookItem) {
        bookForCover = book
        pickedItem = nil
        presentationRequest = Request(book: book)
    }

    /// Bumps `coverVersion` without persisting — for callers that change
    /// a cover out of band, e.g. the "Remove Cover" menu action that
    /// calls `CustomCoverStore.removeCover` directly.
    func bumpCoverVersion() {
        coverVersion += 1
    }

    /// Persists `image` as `book`'s custom cover and bumps `coverVersion`.
    /// `book` is passed explicitly — not read from `bookForCover` — so a
    /// pick already in flight always saves onto the book it was started
    /// for, even if `present(for:)` retargets the coordinator before the
    /// async image load finishes (matches the pre-extraction behavior).
    /// `baseDirectory` is injectable for tests; production passes `nil`
    /// (CustomCoverStore's App Support default).
    func applyCover(_ image: UIImage, for book: LibraryBookItem,
                    baseDirectory: URL? = nil) {
        do {
            try CustomCoverStore.saveCover(
                image, for: book.fingerprintKey, baseDirectory: baseDirectory
            )
        } catch {
            // Logged, not silently swallowed (rule 50 §6): a failed save
            // leaves the previous cover in place; the version bump below
            // still refreshes the observing views.
            log.error("cover save failed for \(book.fingerprintKey, privacy: .public): \(String(describing: error), privacy: .public)")
        }
        coverVersion += 1
    }

    /// Explicitly clears current UI state. Undelivered callbacks for this
    /// request become ineligible; an already accepted transfer is not canceled.
    /// Native dismissal alone never calls this method.
    func reset() {
        presentationRequest?.invalidateUndeliveredSelection()
        presentationRequest?.pickedItem = nil
        pickedItem = nil
        bookForCover = nil
        isPickerPresented = false
        presentationRequest = nil
    }

    func reset(ifMatching requestID: UUID) {
        guard presentationRequestID == requestID else { return }
        reset()
    }

    /// This is the production selection-delivery adapter. The request is
    /// captured when the binding is built, before a native callback can be late.
    /// A nil callback is non-consuming. A request accepts one nonnil delivery
    /// synchronously on MainActor, even if multiple bindings deliver it.
    func makeSelectionReceiver(
        for request: Request,
        baseDirectory: URL? = nil
    ) -> SelectionReceiver {
        { loadImage in
            guard let loadImage, request.claimDelivery() else { return nil }
            return Task { @MainActor in
                defer {
                    request.pickedItem = nil
                    self.reset(ifMatching: request.id)
                }
                if let image = await loadImage() {
                    self.applyCover(image, for: request.book, baseDirectory: baseDirectory)
                }
            }
        }
    }

    /// Dismissal from an old native presentation cannot dismiss the new one.
    func presentationBinding(for request: Request) -> Binding<Bool> {
        Binding(
            get: {
                self.presentationRequestID == request.id && self.isPickerPresented
            },
            set: { isPresented in
                guard self.presentationRequestID == request.id else { return }
                self.isPickerPresented = isPresented
            }
        )
    }

    /// Both getter and setter belong to this immutable request. There is no
    /// shared pickedItem onChange that could look up a different current book.
    func selectionBinding(for request: Request) -> Binding<PhotosPickerItem?> {
        let receive = makeSelectionReceiver(for: request)
        return Binding(
            get: { request.pickedItem },
            set: { item in
                guard let item else {
                    request.pickedItem = nil
                    if self.presentationRequestID == request.id { self.pickedItem = nil }
                    return
                }
                guard let _ = receive({
                    guard let data = try? await item.loadTransferable(type: Data.self) else {
                        return nil
                    }
                    return UIImage(data: data)
                }) else { return }
                request.pickedItem = item
                if self.presentationRequestID == request.id { self.pickedItem = item }
            }
        )
    }
}

/// Only this lightweight presenter has per-request identity. The library or
/// Book Details content retains its own view identity and unrelated state.
@MainActor
private struct CoverPickerRequestHost: View {
    let coordinator: CoverPickCoordinator
    let request: CoverPickCoordinator.Request

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .photosPicker(
                isPresented: coordinator.presentationBinding(for: request),
                selection: coordinator.selectionBinding(for: request),
                matching: .images
            )
    }
}

struct CoverPickerModifier: ViewModifier {
    @Bindable var coordinator: CoverPickCoordinator

    func body(content: Content) -> some View {
        content
            .background {
                if let request = coordinator.presentationRequest {
                    CoverPickerRequestHost(coordinator: coordinator, request: request)
                        .id(request.id)
                }
            }
            .onChange(of: coordinator.presentationRequestID) { _, requestID in
                guard let requestID,
                      coordinator.presentationRequestID == requestID else { return }
                coordinator.isPickerPresented = true
            }
        // Do not reset on isPickerPresented=false: valid selection delivery
        // can follow dismissal. Its captured native binding retains its request.
    }
}

extension View {
    func coverPicker(_ coordinator: CoverPickCoordinator) -> some View {
        modifier(CoverPickerModifier(coordinator: coordinator))
    }
}
