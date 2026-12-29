//
//  sizeMatters.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 05/08/24.
//

import Defaults
import Foundation
import SwiftUI

let shadowPadding: CGFloat = 20
let openNotchSize: CGSize = .init(width: 640, height: 190)
let windowSize: CGSize = .init(width: openNotchSize.width, height: openNotchSize.height + shadowPadding)
let openNotchHorizontalScreenMargin: CGFloat = 24
let openNotchMaxWidthRatio: CGFloat = 0.92
let minimumOpenNotchHeight: CGFloat = 176
let cornerRadiusInsets: (opened: (top: CGFloat, bottom: CGFloat), closed: (top: CGFloat, bottom: CGFloat)) = (opened: (top: 19, bottom: 24), closed: (top: 6, bottom: 14))

enum MusicPlayerImageSizes {
    static let cornerRadiusInset: (opened: CGFloat, closed: CGFloat) = (opened: 13.0, closed: 4.0)
    static let size = (opened: CGSize(width: 90, height: 90), closed: CGSize(width: 20, height: 20))
}

@MainActor func getScreenFrame(_ screenUUID: String? = nil) -> CGRect? {
    var selectedScreen = NSScreen.main

    if let uuid = screenUUID {
        selectedScreen = NSScreen.screen(withUUID: uuid)
    }
    
    if let screen = selectedScreen {
        return screen.frame
    }
    
    return nil
}

/// Computes an open-notch size that preserves the standard `640×190` layout on regular displays
/// while scaling width/height down gracefully on compact, portrait, or narrow notchless screens.
func getOpenNotchSize(for screenFrame: CGRect?) -> CGSize {
    guard let screenFrame, screenFrame.width > 0, screenFrame.height > 0 else {
        return openNotchSize
    }

    let maxAllowedWidth = max(
        0,
        min(screenFrame.width - openNotchHorizontalScreenMargin * 2, screenFrame.width * openNotchMaxWidthRatio)
    )
    let fittedWidth: CGFloat
    if maxAllowedWidth >= openNotchSize.width {
        fittedWidth = openNotchSize.width
    } else {
        let floorWidth = min(screenFrame.width, 280)
        fittedWidth = min(screenFrame.width, max(floorWidth, maxAllowedWidth)).rounded(.down)
    }

    let maxReasonableHeight = max(minimumOpenNotchHeight, (screenFrame.height * 0.35).rounded(.down))
    let fittedHeight = min(openNotchSize.height, min(screenFrame.height, maxReasonableHeight))
    let floorHeight = min(screenFrame.height, 150)

    return CGSize(width: fittedWidth, height: max(floorHeight, fittedHeight))
}

@MainActor func getOpenNotchSize(screenUUID: String? = nil) -> CGSize {
    var selectedScreen = NSScreen.main

    if let uuid = screenUUID {
        selectedScreen = NSScreen.screen(withUUID: uuid) ?? selectedScreen
    }

    return getOpenNotchSize(for: selectedScreen?.frame)
}

@MainActor func getWindowSize(screenUUID: String? = nil) -> CGSize {
    let openSize = getOpenNotchSize(screenUUID: screenUUID)
    return CGSize(width: openSize.width, height: openSize.height + shadowPadding)
}

@MainActor func getClosedNotchSize(screenUUID: String? = nil) -> CGSize {
    // Default notch size, to avoid using optionals
    var notchHeight: CGFloat = Defaults[.nonNotchHeight]
    var notchWidth: CGFloat = 185

    var selectedScreen = NSScreen.main

    if let uuid = screenUUID {
        selectedScreen = NSScreen.screen(withUUID: uuid)
    }

    // Check if the screen is available
    if let screen = selectedScreen {
        // Calculate and set the exact width of the notch
        if let topLeftNotchpadding: CGFloat = screen.auxiliaryTopLeftArea?.width,
           let topRightNotchpadding: CGFloat = screen.auxiliaryTopRightArea?.width
        {
            let measured = screen.frame.width - topLeftNotchpadding - topRightNotchpadding + 4
            if measured > 0 {
                notchWidth = min(measured, max(120, screen.frame.width - 16))
            }
        } else if screen.frame.width > 0 {
            notchWidth = min(notchWidth, max(120, screen.frame.width - 16))
        }

        // Check if the Mac has a notch
        if screen.safeAreaInsets.top > 0 {
            // This is a display WITH a notch - use notch height settings
            notchHeight = Defaults[.notchHeight]
            if Defaults[.notchHeightMode] == .matchRealNotchSize {
                notchHeight = screen.safeAreaInsets.top
            } else if Defaults[.notchHeightMode] == .matchMenuBar {
                let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
                if menuBarHeight > 0 {
                    notchHeight = menuBarHeight
                }
            }
        } else {
            // This is a display WITHOUT a notch - use non-notch height settings
            notchHeight = Defaults[.nonNotchHeight]
            if Defaults[.nonNotchHeightMode] == .matchMenuBar {
                let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
                if menuBarHeight > 0 {
                    notchHeight = menuBarHeight
                }
            }
        }
    }

    return .init(width: notchWidth, height: notchHeight)
}
