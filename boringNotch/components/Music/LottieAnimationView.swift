//
//  LottieAnimationContainer.swift
//  boringNotch
//
//  Created by Richard Kunkli on 2024. 10. 29..
//

import SwiftUI
import Defaults

struct LottieAnimationContainer: View {
    @Default(.selectedVisualizer) var selectedVisualizer

    private static let fallbackVisualizerURL = URL(string: "https://assets9.lottiefiles.com/packages/lf20_mniampqn.json")

    var body: some View {
        if let visualizer = selectedVisualizer {
            LottieView(url: visualizer.url, speed: visualizer.speed, loopMode: .loop)
        } else if let fallbackURL = Self.fallbackVisualizerURL {
            LottieView(url: fallbackURL, speed: 1.0, loopMode: .loop)
        } else {
            EmptyView()
        }
    }
}

#Preview {
    LottieAnimationContainer()
}
