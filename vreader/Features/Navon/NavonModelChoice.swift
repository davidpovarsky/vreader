import AI_Hanlin
import SwiftUI

/// Hanlin's own model picker, for the one reader action that lets the user pick a model.
struct NavonModelChoice: View {
    let selected: UUID?
    let onSelect: (NavonTextModel) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var context: HanlinApplicationContext?
    @State private var failed = false

    var body: some View {
        if let context {
            HanlinModelPickerView(context: context, selection: .constant(selected)) { model in
                onSelect(NavonTextModel(model))
                dismiss()
            }
        } else if failed {
            NavonFailureView(failure: .unavailable) { failed = false }
        } else {
            ProgressView().task {
                do { context = try NavonOwner.shared.context() } catch { failed = true }
            }
        }
    }
}
