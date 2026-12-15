// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
// Source: Yuedu cba03375ad378a69479ab37d89fd5f88970a0bcc
// Targets/Yuedu/iPad/IPadAdaptiveRootTabStyle.swift
// Distributed license: docs/third-party/Yuedu-LICENSE.txt

import SwiftUI

struct IPadAdaptiveRootTabStyle: ViewModifier {
    func body(content: Content) -> some View {
        // `.sidebarAdaptable` is iOS 18+. On iOS 17 keep the default tab style.
        if #available(iOS 18.0, *) {
            content.tabViewStyle(.sidebarAdaptable)
        } else {
            content
        }
    }
}

extension View {
    func iPadAdaptiveRootTabStyle() -> some View {
        modifier(IPadAdaptiveRootTabStyle())
    }
}
