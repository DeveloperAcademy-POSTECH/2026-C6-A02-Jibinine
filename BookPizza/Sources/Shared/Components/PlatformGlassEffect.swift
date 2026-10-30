//
//  PlatformGlassEffect.swift
//  BookPizza
//

import SwiftUI

extension View {
    /// Uses Liquid Glass on iOS 26 and a lightweight system material on earlier versions.
    @ViewBuilder
    func platformGlassEffect<S: Shape>(
        interactive: Bool = false,
        in shape: S
    ) -> some View {
        if #available(iOS 26.0, *) {
            if interactive {
                glassEffect(.regular.interactive(), in: shape)
            } else {
                glassEffect(.regular, in: shape)
            }
        } else {
            background(.regularMaterial, in: shape)
        }
    }
}
