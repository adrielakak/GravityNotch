//
//  HoverButton.swift
//  boringNotch
//
//  Created by Kraigo on 04.09.2024.
//

import SwiftUI

struct HoverButton: View {
    var icon: String
    var iconColor: Color = .primary
    var scale: Image.Scale = .medium
    var compact: Bool = false
    var action: () -> Void
    var contentTransition: ContentTransition = .symbolEffect

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        let size: CGFloat = scale == .large ? (compact ? 32 : 40) : (compact ? 24 : 30)
        let iconFont: Font = scale == .large
            ? (compact ? .title2 : .largeTitle)
            : (compact ? .callout : .body)

        Button(action: action) {
            Image(systemName: icon)
                .foregroundColor(iconColor)
                .contentTransition(reduceMotion ? .identity : contentTransition)
                .font(iconFont)
        }
        .buttonStyle(
            TactileHoverButtonStyle(
                isHovering: isHovering,
                reduceMotion: reduceMotion,
                size: size
            )
        )
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.1)) {
                isHovering = hovering
            }
        }
    }
}

private struct TactileHoverButtonStyle: ButtonStyle {
    let isHovering: Bool
    let reduceMotion: Bool
    let size: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        let fillOpacity: Double = isPressed ? 0.28 : (isHovering ? 0.2 : 0.0)

        configuration.label
            .frame(width: size, height: size)
            .background {
                Capsule()
                    .fill(Color.gray.opacity(fillOpacity))
            }
            .contentShape(Rectangle())
            .scaleEffect((!reduceMotion && isPressed) ? 0.94 : 1.0)
            .opacity((reduceMotion && isPressed) ? 0.72 : 1.0)
            .animation(
                reduceMotion ? nil : .easeOut(duration: isPressed ? 0.06 : 0.11),
                value: isPressed
            )
            .animation(.easeOut(duration: 0.1), value: isHovering)
    }
}
