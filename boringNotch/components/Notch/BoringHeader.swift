//
//  BoringHeader.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 04/08/24.
//

import Defaults
import SwiftUI

struct BoringHeader: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @StateObject var tvm = ShelfStateViewModel.shared
    @ObservedObject var caffeine = CaffeineManager.shared
    @ObservedObject var notchTimer = NotchTimerManager.shared
    @ObservedObject var mediaKeyInterceptor = MediaKeyInterceptor.shared
    @ObservedObject var updateReady = UpdateReadyManager.shared
    @Default(.boringShelf) private var boringShelf
    @Default(.showClipboardTab) private var showClipboardTab
    @Default(.showAgentsTab) private var showAgentsTab
    @Default(.showTimerButton) private var showTimerButton
    @Default(.showCaffeineButton) private var showCaffeineButton
    @Default(.showOpenNotchHUD) private var showOpenNotchHUD
    @Default(.hudReplacement) private var hudReplacement
    @Default(.showMirror) private var showMirror
    @Default(.showOCRButton) private var showOCRButton
    @Default(.settingsIconInNotch) private var settingsIconInNotch
    @Default(.showBatteryIndicator) private var showBatteryIndicator
    @Default(.notchHeaderRightOrder) private var headerRightOrder
    @Default(.headerButtonColorMode) private var headerButtonColorMode
    @Default(.headerToolCustomColors) private var headerToolCustomColors
    @Default(.useCustomAccentColor) private var useCustomAccentColor
    @Default(.customAccentColorData) private var customAccentColorData

    private func toolColor(_ tool: NotchHeaderTool, isActive: Bool = false) -> Color {
        NotchButtonColorResolver.color(
            for: tool,
            isActive: isActive,
            mode: headerButtonColorMode,
            customColors: headerToolCustomColors,
            accentColor: NotchButtonColorResolver.resolvedAccentColor(
                useCustomAccent: useCustomAccentColor,
                customAccentData: customAccentColorData
            )
        )
    }

    private var hasExtraTabs: Bool {
        boringShelf || showClipboardTab || showAgentsTab
    }

    var body: some View {
        HStack(spacing: 0) {
            HStack {
                if hasExtraTabs && ((!tvm.isEmpty && boringShelf) || coordinator.alwaysShowTabs) {
                    TabSelectionView()
                } else if vm.notchState == .open {
                    EmptyView()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(vm.notchState == .closed ? 0 : 1)
            .blur(radius: vm.notchState == .closed ? 20 : 0)
            .zIndex(2)

            if vm.notchState == .open {
                Color.clear
                    .frame(width: vm.closedNotchSize.width)
            }

            HStack(spacing: 4) {
                if vm.notchState == .open {
                    if isHUDType(coordinator.sneakPeek.type) && coordinator.sneakPeek.show && showOpenNotchHUD {
                        OpenNotchHUD(type: $coordinator.sneakPeek.type, value: $coordinator.sneakPeek.value, icon: $coordinator.sneakPeek.icon)
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                    } else {
                        if hudReplacement && !mediaKeyInterceptor.isAccessibilityGranted {
                            Button(action: {
                                mediaKeyInterceptor.openAccessibilitySystemSettings()
                            }) {
                                HStack(spacing: 4) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(.orange)
                                    Text("Permission required")
                                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                                        .foregroundColor(.orange)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 8)
                                .frame(height: 26)
                                .background(
                                    Capsule()
                                        .fill(Color.orange.opacity(0.16))
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(Color.orange.opacity(0.45), lineWidth: 0.8)
                                        )
                                )
                            }
                            .buttonStyle(PlainButtonStyle())
                            .help("Accessibility permission required - Click to open System Settings")
                        }
                        ForEach(NotchHeaderTool.normalizedOrder(headerRightOrder)) { tool in
                            headerToolView(for: tool)
                        }
                    }
                }
            }
            .font(.system(.headline, design: .rounded))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .opacity(vm.notchState == .closed ? 0 : 1)
            .blur(radius: vm.notchState == .closed ? 20 : 0)
            .zIndex(2)
        }
        .foregroundColor(.gray)
        .environmentObject(vm)
    }

    @ViewBuilder
    private func headerToolView(for tool: NotchHeaderTool) -> some View {
        switch tool {
        case .camera:
            if showMirror {
                Button(action: {
                    vm.toggleCameraPreview()
                }) {
                    headerIconSlot("web.camera", color: toolColor(.camera, isActive: vm.isCameraExpanded))
                }
                .buttonStyle(PlainButtonStyle())
            }
        case .ocr:
            if showOCRButton {
                Button(action: {
                    vm.close()
                    ScreenCaptureOCRService.shared.capture(mode: .ocrText)
                }) {
                    headerIconSlot("text.viewfinder", color: toolColor(.ocr))
                }
                .buttonStyle(PlainButtonStyle())
                .help("Text Capture (OCR) - Right-click for Element / Area Capture & Audio Output")
                .contextMenu {
                    Button("Capture Screen Text (OCR → Clipboard)") {
                        vm.close()
                        ScreenCaptureOCRService.shared.capture(mode: .ocrText)
                    }
                    Button("Capture Area → Shelf") {
                        vm.close()
                        ScreenCaptureOCRService.shared.capture(mode: .areaToShelf)
                    }
                    Button("Capture Window / Element → Shelf") {
                        vm.close()
                        ScreenCaptureOCRService.shared.capture(mode: .windowToShelf)
                    }
                    Divider()
                    Button("Switch Audio Output…") {
                        coordinator.currentView = .home
                        if !AudioOutputRoutingMenu.shared.showPanelInHome {
                            AudioOutputRoutingMenu.shared.togglePanel()
                        }
                    }
                }
            }
        case .caffeine:
            if showCaffeineButton {
                Button(action: {
                    toggleView(.caffeine)
                }) {
                    headerIconSlot(
                        caffeine.isActive ? "cup.and.saucer.fill" : "cup.and.saucer",
                        color: toolColor(.caffeine, isActive: caffeine.isActive || coordinator.currentView == .caffeine)
                    )
                }
                .buttonStyle(PlainButtonStyle())
                .help(String(localized: "Keep Mac Awake (Caffeine)"))
            }
        case .timer:
            if showTimerButton {
                Button(action: {
                    toggleView(.timer)
                }) {
                    headerIconSlot(
                        notchTimer.isActive ? "timer.circle.fill" : "timer",
                        color: toolColor(.timer, isActive: notchTimer.isActive || coordinator.currentView == .timer)
                    )
                }
                .buttonStyle(PlainButtonStyle())
                .help(
                    notchTimer.isActive
                        ? String(localized: "Timer: \(notchTimer.remainingText)")
                        : String(localized: "Start a Timer")
                )
            }
        case .settings:
            // No free room is left in the header: a ready update takes the settings
            // button's place until it is installed (settings stay in its right-click menu)
            if updateReady.showsNotice {
                UpdateReadyPill()
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            } else if settingsIconInNotch {
                Button(action: {
                    DispatchQueue.main.async {
                        SettingsWindowController.shared.showWindow()
                    }
                }) {
                    headerIconSlot("gear", color: toolColor(.settings))
                }
                .buttonStyle(PlainButtonStyle())
            }
        case .battery:
            if showBatteryIndicator {
                BoringBatteryView(
                    batteryWidth: 28,
                    isCharging: batteryModel.isCharging,
                    isInLowPowerMode: batteryModel.isInLowPowerMode,
                    isPluggedIn: batteryModel.isPluggedIn,
                    levelBattery: batteryModel.levelBattery,
                    maxCapacity: batteryModel.maxCapacity,
                    timeToFullCharge: batteryModel.timeToFullCharge,
                    isForNotification: false
                )
                .frame(height: 26)
                .padding(.leading, 6)
            }
        }
    }

    @ViewBuilder
    private func headerIconSlot(_ systemName: String, color: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 13.5, weight: .medium))
            .foregroundColor(color)
            .frame(width: 28, height: 26)
            .contentShape(Capsule())
    }

    private func toggleView(_ view: NotchViews) {
        withAnimation(.smooth) {
            coordinator.currentView = coordinator.currentView == view ? .home : view
        }
    }

    func isHUDType(_ type: SneakContentType) -> Bool {
        switch type {
        case .volume, .brightness, .backlight, .mic:
            return true
        default:
            return false
        }
    }
}

#Preview {
    BoringHeader().environmentObject(BoringViewModel())
}
