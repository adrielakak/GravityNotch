//
//  ContentView.swift
//  boringNotchApp
//
//  Created by Harsh Vardhan Goswami  on 02/08/24
//  Modified by Richard Kunkli on 24/08/2024.
//

import AVFoundation
import Combine
import Defaults
import KeyboardShortcuts
import SwiftUI
import SwiftUIIntrospect

@MainActor
struct ContentView: View {
    @EnvironmentObject var vm: BoringViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var autoMixMonitor = AppleMusicAutoMixMonitor.shared
    @ObservedObject var systemNotificationMonitor = SystemNotificationMonitor.shared
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject var agentMonitor = AntigravityAgentMonitor.shared
    @ObservedObject var agentHooks = AgentHooksManager.shared
    @ObservedObject var notchTimer = NotchTimerManager.shared
    @ObservedObject var fullscreenDetector = FullscreenMediaDetector.shared
    @ObservedObject var lockScreenMediaManager = LockScreenMediaPanelManager.shared
    @State private var hoverTask: Task<Void, Never>?
    @State private var isHovering: Bool = false
    @State private var anyDropDebounceTask: Task<Void, Never>?
    @State private var headerDropTargeting: Bool = false
    @State private var nonShelfDropTargeting: Bool = false

    private static let closedLyricsDrawerHeight: CGFloat = 27

    @State private var gestureProgress: CGFloat = .zero
    @State private var hasClosedLyricContent: Bool = false
    @State private var keepClosedLyricsMountedForRetract: Bool = false
    @State private var closedLyricsRetractCleanupTask: Task<Void, Never>?

    @State private var haptics: Bool = false

    @Namespace var albumArtNamespace

    @Default(.useMusicVisualizer) var useMusicVisualizer
    @Default(.showNotHumanFace) var showNotHumanFace
    @Default(.enableAgentLiveActivity) var enableAgentLiveActivity
    @Default(.prioritizeAgentsOverPausedMusic) var prioritizeAgentsOverPausedMusic
    @Default(.enableDuoGlanceMode) var enableDuoGlanceMode
    @Default(.enableClosedNotchLyrics) var enableClosedNotchLyrics
    @Default(.enableLyrics) var enableLyrics
    @Default(.cornerRadiusScaling) var cornerRadiusScaling
    @Default(.enableShadow) var enableShadow
    @Default(.enableGestures) var enableGestures
    @Default(.closeGestureEnabled) var closeGestureEnabled
    @Default(.hideTitleBar) var hideTitleBar
    @Default(.boringShelf) var boringShelf
    @Default(.showClipboardTab) var showClipboardTab
    @Default(.showAgentsTab) var showAgentsTab
    @Default(.showPowerStatusNotifications) var showPowerStatusNotifications
    @Default(.showBluetoothAudioLiveActivity) var showBluetoothAudioLiveActivity
    @Default(.showListeningModeLiveActivity) var showListeningModeLiveActivity
    @Default(.showFocusLiveActivity) var showFocusLiveActivity
    @Default(.inlineHUD) var inlineHUD
    @Default(.sneakPeekStyles) var sneakPeekStyles
    @Default(.coloredSpectrogram) var coloredSpectrogram
    @Default(.playerColorTinting) var playerColorTinting
    @Default(.notchSurfaceStyle) var notchSurfaceStyle
    @Default(.notchBorderStyle) var notchBorderStyle
    @Default(.notchCustomColorData) var notchCustomColorData
    @Default(.notchTintIntensity) var notchTintIntensity

    // Harmonized Apple-native critically damped springs (0.92–1.0 damping) with Reduce Motion fallbacks
    private var animationSpring: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.16)
            : .spring(response: 0.34, dampingFraction: 0.94, blendDuration: 0)
    }

    private var closeAnimationSpring: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.14)
            : .spring(response: 0.36, dampingFraction: 1.0, blendDuration: 0)
    }

    private var liveActivitySpring: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.16)
            : .spring(response: 0.36, dampingFraction: 0.94, blendDuration: 0)
    }

    private var closedLyricsDrawerSpring: Animation {
        reduceMotion
            ? .easeInOut(duration: 0.16)
            : .spring(response: 0.36, dampingFraction: 0.96, blendDuration: 0)
    }

    private var isLockScreenSurfaceActive: Bool {
        coordinator.isScreenLocked || lockScreenMediaManager.isPreviewVisible
    }

    private var isClosedLyricsAllowed: Bool {
        vm.notchState == .closed
            && !coordinator.helloAnimationRunning
            && !shouldShowBatteryNotification
            && !shouldShowUpdateReady
            && !shouldShowInlineHUD
            && !shouldShowBluetoothLiveActivity
            && !shouldShowListeningModeLiveActivity
            && !shouldShowSystemNotificationLiveActivity
            && closedDecision.showsClosedLyricsTicker
            && !isLockScreenSurfaceActive
    }

    private var isClosedLyricsDrawerExpanded: Bool {
        isClosedLyricsAllowed && hasClosedLyricContent
    }

    private var shouldMountClosedLyricsView: Bool {
        isClosedLyricsAllowed || keepClosedLyricsMountedForRetract
    }

    private var gestureReleaseSpring: Animation {
        reduceMotion
            ? .easeOut(duration: 0.12)
            : .interactiveSpring(response: 0.30, dampingFraction: 0.92, blendDuration: 0)
    }

    private let extendedHoverPadding: CGFloat = 30
    private let zeroHeightHoverPadding: CGFloat = 10

    private var topCornerRadius: CGFloat {
       ((vm.notchState == .open) && cornerRadiusScaling)
                ? cornerRadiusInsets.opened.top
                : cornerRadiusInsets.closed.top
    }

    private var currentNotchShape: NotchShape {
        NotchShape(
            topCornerRadius: topCornerRadius,
            bottomCornerRadius: ((vm.notchState == .open) && cornerRadiusScaling)
                ? cornerRadiusInsets.opened.bottom
                : cornerRadiusInsets.closed.bottom
        )
    }

    private var effectiveWindowSize: CGSize {
        getWindowSize(screenUUID: vm.screenUUID)
    }

    private var currentScreenWidth: CGFloat? {
        getScreenFrame(vm.screenUUID)?.width
    }

    private var hasPhysicalNotch: Bool {
        if let uuid = vm.screenUUID, let screen = NSScreen.screen(withUUID: uuid) {
            return screen.safeAreaInsets.top > 0
        }
        return (NSScreen.main?.safeAreaInsets.top ?? 0) > 0
    }

    private var isActiveScreenFullscreen: Bool {
        guard let uuid = vm.screenUUID else { return vm.hideOnClosed }
        return vm.hideOnClosed || (fullscreenDetector.fullscreenStatus[uuid] ?? false)
    }

    private var closedCenterSpacerWidth: CGFloat {
        max(20, vm.closedNotchSize.width - cornerRadiusInsets.closed.top)
    }

    private var closedLyricsMaxWidth: CGFloat {
        let baseWidth = vm.closedNotchSize.width + 2 * DuoGlanceWingMetrics.iconWingSpan(for: vm.effectiveClosedNotchHeight)
        return min(max(baseWidth, 210), 256)
    }

    private var shouldShowUpdateReady: Bool {
        coordinator.expandingView.type == .updateReady
            && coordinator.expandingView.show
            && vm.notchState == .closed
            && !coordinator.isScreenLocked
    }

    private var shouldShowHardwareSneakPeek: Bool {
        coordinator.sneakPeek.show
            && (coordinator.sneakPeek.type != .music)
            && (coordinator.sneakPeek.type != .battery)
            && vm.notchState == .closed
    }

    private var shouldShowInlineHUD: Bool {
        shouldShowHardwareSneakPeek && inlineHUD
    }

    private var shouldShowBluetoothLiveActivity: Bool {
        coordinator.expandingView.type == .bluetoothAudio
            && coordinator.expandingView.show
            && vm.notchState == .closed
            && showBluetoothAudioLiveActivity
            && !coordinator.sneakPeek.show
            && !vm.hideOnClosed
    }

    private var shouldShowListeningModeLiveActivity: Bool {
        coordinator.expandingView.type == .listeningMode
            && coordinator.expandingView.show
            && vm.notchState == .closed
            && showListeningModeLiveActivity
            && !coordinator.sneakPeek.show
            && !vm.hideOnClosed
    }

    private var shouldShowSystemNotificationLiveActivity: Bool {
        coordinator.expandingView.type == .systemNotification
            && coordinator.expandingView.show
            && systemNotificationMonitor.currentItem != nil
            && vm.notchState == .closed
            && !coordinator.isScreenLocked
            && !coordinator.sneakPeek.show
            && !vm.hideOnClosed
    }

    private var shouldShowBatteryNotification: Bool {
        coordinator.expandingView.type == .battery
            && coordinator.expandingView.show
            && vm.notchState == .closed
            && showPowerStatusNotifications
            && !coordinator.sneakPeek.show
            && !vm.hideOnClosed
    }

    private var isShowingInlineMusicSneakPeek: Bool {
        coordinator.expandingView.show
            && coordinator.expandingView.type == .music
            && sneakPeekStyles == .inline
    }

    private var isShowingStandardMusicSneakPeek: Bool {
        coordinator.sneakPeek.show
            && coordinator.sneakPeek.type == .music
            && sneakPeekStyles == .standard
    }

    private var closedDecision: NotchClosedDecision {
        let isAutoMixing = autoMixMonitor.isMixing && Defaults[.showAutoMixIndicator]
        let lyricsEligible = enableClosedNotchLyrics
            && enableLyrics
            && !isLockScreenSurfaceActive
            && !isAutoMixing
            && !isShowingInlineMusicSneakPeek
            && !isShowingStandardMusicSneakPeek
            && ClosedNotchLyricsView.isEligibleToDisplay(
                musicManager: musicManager,
                coordinator: coordinator,
                isFullscreen: isActiveScreenFullscreen
            )

        let input = NotchClosedInput(
            isNotchOpen: vm.notchState == .open,
            hideOnClosed: vm.hideOnClosed,
            isScreenLocked: isLockScreenSurfaceActive,
            isDisplayAsleep: coordinator.isDisplayAsleep,
            isLowPowerMode: coordinator.isLowPowerMode,
            isFullscreen: isActiveScreenFullscreen,
            hasHardwareHUD: shouldShowBatteryNotification || shouldShowUpdateReady || shouldShowHardwareSneakPeek,
            hasBluetoothLiveActivity: shouldShowBluetoothLiveActivity || shouldShowListeningModeLiveActivity,
            hasSystemNotification: shouldShowSystemNotificationLiveActivity,
            isAgentAwaitingApproval: agentHooks.hasPendingApproval,
            isTimerFinished: notchTimer.phase == .finished,
            isMusicActive: (musicManager.isPlaying || !musicManager.isPlayerIdle) && coordinator.musicLiveActivityEnabled,
            closedLyricsEligible: lyricsEligible,
            isAgentActive: enableAgentLiveActivity && agentMonitor.isActive,
            isTimerRunning: notchTimer.phase == .running || notchTimer.phase == .paused,
            duoGlanceEnabled: enableDuoGlanceMode,
            prioritizeAgentsOverMusic: prioritizeAgentsOverPausedMusic && !musicManager.isPlaying
        )
        return NotchPriorityArbiter.resolve(input)
    }

    private func wingRenderedWidth(for slot: NotchWingSlot) -> CGFloat {
        if slot == .closedLyrics {
            return closedLyricsMaxWidth
        }
        return DuoGlanceWingMetrics.wingWidth(
            for: slot,
            closedHeight: vm.effectiveClosedNotchHeight,
            isHovered: isHovering
        )
    }

    private func symmetricWingWidth(for decision: NotchClosedDecision) -> CGFloat {
        max(wingRenderedWidth(for: decision.leftWing), wingRenderedWidth(for: decision.rightWing))
    }

    private var blocksHoverToOpen: Bool {
        let decision = closedDecision
        if decision.tier == .t1ActionableInterrupt {
            return true
        }
        return decision.tier == .t3AmbientSingle && decision.leftWing == .timerCountdown
    }

    private var computedChinWidth: CGFloat {
        var chinWidth: CGFloat = vm.closedNotchSize.width

        if shouldShowBatteryNotification {
            chinWidth += 2 * (isHovering ? 148 : 38)
        } else if shouldShowUpdateReady {
            chinWidth = vm.closedNotchSize.width + 10 + 2 * UpdateReadyClosedView.wingWidth
        } else if shouldShowBluetoothLiveActivity {
            chinWidth += 2 * (isHovering
                ? BluetoothAudioClosedNotchView.expandedWingWidth
                : BluetoothAudioClosedNotchView.compactWingWidth(closedHeight: vm.effectiveClosedNotchHeight))
        } else if shouldShowListeningModeLiveActivity {
            chinWidth += 2 * (isHovering
                ? ListeningModeClosedNotchView.expandedWingWidth
                : ListeningModeClosedNotchView.compactWingWidth(closedHeight: vm.effectiveClosedNotchHeight))
        } else if shouldShowSystemNotificationLiveActivity {
            chinWidth += 2 * (isHovering
                ? SystemNotificationClosedNotchView.expandedWingWidth
                : SystemNotificationClosedNotchView.compactWingWidth(closedHeight: vm.effectiveClosedNotchHeight))
        } else {
            let decision = closedDecision
            switch decision.tier {
            case .t1ActionableInterrupt, .t2DuoGlance:
                chinWidth += 2 * symmetricWingWidth(for: decision) + 16
            case .t3AmbientSingle:
                if decision.leftWing == .timerCountdown && decision.rightWing == .timerCountdown {
                    chinWidth += 2 * TimerClosedNotchView.wingWidth
                } else {
                    chinWidth += (2 * max(0, vm.effectiveClosedNotchHeight - 12) + 20)
                }
            case .t0HardwareHUD:
                break
            case .idle:
                if !coordinator.expandingView.show && vm.notchState == .closed
                    && (!musicManager.isPlaying && musicManager.isPlayerIdle)
                    && !coordinator.isScreenLocked && !coordinator.isDisplayAsleep
                    && showNotHumanFace && !vm.hideOnClosed
                {
                    chinWidth += (2 * max(0, vm.effectiveClosedNotchHeight - 12) + 20)
                }
            }
        }

        return min(chinWidth, effectiveWindowSize.width)
    }

    var body: some View {
        // Calculate scale from rubber-banded gesture progress (disabled under Reduce Motion)
        let gestureScale: CGFloat = {
            guard !reduceMotion, gestureProgress != 0 else { return 1.0 }
            let scaleFactor = 1.0 + gestureProgress * 0.008
            return min(max(scaleFactor, 0.90), 1.08)
        }()
        
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                let mainLayout = NotchLayout()
                    .frame(alignment: .top)
                    .padding(
                        .horizontal,
                        vm.notchState == .open
                            ? (cornerRadiusScaling ? cornerRadiusInsets.opened.top : cornerRadiusInsets.opened.bottom)
                            : cornerRadiusInsets.closed.bottom
                    )
                    .padding([.horizontal, .bottom], vm.notchState == .open ? 12 : 0)
                    .background {
                        NotchSurfaceBackground(
                            surfaceStyle: notchSurfaceStyle,
                            borderStyle: notchBorderStyle,
                            customColorData: notchCustomColorData,
                            tintIntensity: notchTintIntensity,
                            albumColor: Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.62),
                            isOpen: vm.notchState == .open
                        )
                    }
                    .clipShape(currentNotchShape)
                    .overlay {
                        NotchBorderOverlay(
                            shape: currentNotchShape,
                            borderStyle: notchBorderStyle,
                            albumColor: Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.7),
                            isOpen: vm.notchState == .open
                        )
                    }
                    .overlay(alignment: .top) {
                        if notchSurfaceStyle != .customColor {
                            Rectangle()
                                .fill(.black)
                                .frame(height: 1)
                                .padding(.horizontal, topCornerRadius)
                        }
                    }
                    .shadow(
                        color: ((vm.notchState == .open || isHovering) && enableShadow)
                            ? .black.opacity(0.7) : .clear, radius: cornerRadiusScaling ? 6 : 4
                    )
                    .padding(
                        .bottom,
                        vm.effectiveClosedNotchHeight == 0 ? 10 : 0
                    )
                
                mainLayout
                    .frame(height: vm.notchState == .open ? vm.notchSize.height : nil, alignment: .top)
                    .conditionalModifier(true) { view in
                        return view
                            .animation(vm.notchState == .open ? animationSpring : closeAnimationSpring, value: vm.notchState)
                            .animation(liveActivitySpring, value: shouldShowBluetoothLiveActivity)
                            .animation(liveActivitySpring, value: shouldShowListeningModeLiveActivity)
                            .animation(liveActivitySpring, value: shouldShowSystemNotificationLiveActivity)
                            .animation(liveActivitySpring, value: shouldShowBatteryNotification)
                            .animation(liveActivitySpring, value: closedDecision)
                            .animation(liveActivitySpring, value: keepClosedLyricsMountedForRetract)
                            .animation(closedLyricsDrawerSpring, value: isClosedLyricsDrawerExpanded)
                            .animation(liveActivitySpring, value: isHovering)
                            .animation(reduceMotion ? nil : .interactiveSpring(response: 0.22, dampingFraction: 0.96), value: gestureProgress)
                    }
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        handleHover(hovering)
                    }
                    .onTapGesture {
                        if shouldShowBluetoothLiveActivity {
                            coordinator.toggleExpandingView(status: false, type: .bluetoothAudio)
                            doOpen()
                        } else if shouldShowListeningModeLiveActivity {
                            coordinator.toggleExpandingView(status: false, type: .listeningMode)
                            doOpen()
                        } else if shouldShowSystemNotificationLiveActivity {
                            let opensClips = systemNotificationMonitor.currentItem?.opensClipboard == true
                            coordinator.toggleExpandingView(status: false, type: .systemNotification)
                            if opensClips && showClipboardTab {
                                coordinator.currentView = .clipboard
                            }
                            doOpen()
                        } else if shouldShowBatteryNotification {
                            coordinator.toggleExpandingView(status: false, type: .battery)
                            doOpen()
                        } else {
                            let decision = closedDecision
                            switch decision.tier {
                            case .t1ActionableInterrupt:
                                if decision.rightWing == .agentApproval {
                                    AgentApprovalPanelController.shared.syncPresentation(with: agentHooks)
                                } else if decision.rightWing == .timerFinished {
                                    coordinator.currentView = .timer
                                    doOpen()
                                }
                            case .t3AmbientSingle:
                                if decision.leftWing == .timerCountdown {
                                    coordinator.currentView = .timer
                                    doOpen()
                                } else if decision.leftWing == .agentMascot {
                                    openAgentsTab()
                                } else {
                                    doOpen()
                                }
                            default:
                                doOpen()
                            }
                        }
                    }
                    .panGesture(direction: .down, enabled: enableGestures) { translation, phase in
                        handleDownGesture(translation: translation, phase: phase)
                    }
                    .panGesture(direction: .up, enabled: closeGestureEnabled && enableGestures) { translation, phase in
                        handleUpGesture(translation: translation, phase: phase)
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .sharingDidFinish)) { _ in
                        if vm.notchState == .open && !isHovering && !vm.isBatteryPopoverActive {
                            hoverTask?.cancel()
                            hoverTask = Task {
                                try? await Task.sleep(for: .milliseconds(100))
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    if self.vm.notchState == .open && !self.isHovering && !self.vm.isBatteryPopoverActive && !SharingStateManager.shared.preventNotchClose {
                                        self.vm.close()
                                    }
                                }
                            }
                        }
                    }
                    .task(id: vm.notchState == .open && isHovering) {
                        guard vm.notchState == .open && isHovering else { return }
                        var outsideTicks = 0
                        while !Task.isCancelled {
                            try? await Task.sleep(for: .milliseconds(300))
                            guard !Task.isCancelled else { break }
                            // Pause while a menu is tracking so an open context menu never closes the notch
                            guard RunLoop.main.currentMode == .default || RunLoop.main.currentMode == nil else {
                                outsideTicks = 0
                                continue
                            }
                            guard vm.notchState == .open, isHovering,
                                  NSEvent.pressedMouseButtons == 0,
                                  !vm.anyDropZoneTargeting,
                                  !vm.isBatteryPopoverActive,
                                  !SharingStateManager.shared.preventNotchClose,
                                  isPointerOutsideOpenNotch() else {
                                outsideTicks = 0
                                continue
                            }
                            outsideTicks += 1
                            if outsideTicks >= 2 {
                                handleHover(false)
                                break
                            }
                        }
                    }
                    .onChange(of: vm.notchState) { _, newState in
                        if gestureProgress != .zero {
                            withAnimation(gestureReleaseSpring) {
                                gestureProgress = .zero
                            }
                        }
                        if newState == .closed && isHovering {
                            withAnimation(animationSpring) {
                                isHovering = false
                            }
                        }
                        if newState == .open {
                            closedLyricsRetractCleanupTask?.cancel()
                            closedLyricsRetractCleanupTask = nil
                            hasClosedLyricContent = false
                            keepClosedLyricsMountedForRetract = false
                        }
                        if agentHooks.hasPendingApproval {
                            AgentApprovalPanelController.shared.syncPresentation(with: agentHooks)
                        }
                    }
                    .onChange(of: isClosedLyricsDrawerExpanded) { _, expanded in
                        closedLyricsRetractCleanupTask?.cancel()
                        if expanded {
                            closedLyricsRetractCleanupTask = nil
                            keepClosedLyricsMountedForRetract = true
                        } else {
                            scheduleClosedLyricsRetractCleanup()
                        }
                    }
                    .onChange(of: isClosedLyricsAllowed) { _, allowed in
                        if !allowed && keepClosedLyricsMountedForRetract && closedLyricsRetractCleanupTask == nil {
                            scheduleClosedLyricsRetractCleanup()
                        }
                    }
                    .onChange(of: closedDecision.tier) { _, tier in
                        if tier == .idle && !isClosedLyricsDrawerExpanded && (keepClosedLyricsMountedForRetract || hasClosedLyricContent) {
                            closedLyricsRetractCleanupTask?.cancel()
                            closedLyricsRetractCleanupTask = nil
                            withAnimation(liveActivitySpring) {
                                hasClosedLyricContent = false
                                keepClosedLyricsMountedForRetract = false
                            }
                        }
                    }
                    .onChange(of: vm.isBatteryPopoverActive) {
                        if !vm.isBatteryPopoverActive && !isHovering && vm.notchState == .open && !SharingStateManager.shared.preventNotchClose {
                            hoverTask?.cancel()
                            hoverTask = Task {
                                try? await Task.sleep(for: .milliseconds(100))
                                guard !Task.isCancelled else { return }
                                await MainActor.run {
                                    if !self.vm.isBatteryPopoverActive && !self.isHovering && self.vm.notchState == .open && !SharingStateManager.shared.preventNotchClose {
                                        self.vm.close()
                                    }
                                }
                            }
                        }
                    }
                    .sensoryFeedback(.alignment, trigger: haptics)
                    .contextMenu {
                        Button("Settings") {
                            DispatchQueue.main.async {
                                SettingsWindowController.shared.showWindow()
                            }
                        }
                        .keyboardShortcut(KeyEquivalent(","), modifiers: .command)
                        //                    Button("Edit") { // Doesnt work....
                        //                        let dn = DynamicNotch(content: EditPanelView())
                        //                        dn.toggle()
                        //                    }
                        //                    .keyboardShortcut("E", modifiers: .command)
                    }
                if hideTitleBar && vm.chinHeight > 0 {
                    Rectangle()
                        .fill(Color.black.opacity(0.01))
                        .frame(width: computedChinWidth, height: vm.chinHeight)
                }
            }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: effectiveWindowSize.width, maxHeight: effectiveWindowSize.height, alignment: .top)
        .compositingGroup()
        .scaleEffect(
            x: gestureScale,
            y: gestureScale,
            anchor: .top
        )
        .animation(reduceMotion ? nil : .interactiveSpring(response: 0.22, dampingFraction: 0.96), value: gestureProgress)
        .background(dragDetector)
        .preferredColorScheme(.dark)
        .environmentObject(vm)
        .onChange(of: headerDropTargeting || nonShelfDropTargeting) { _, isTargeted in
            vm.generalDropTargeting = isTargeted
        }
        .onChange(of: vm.anyDropZoneTargeting) { _, isTargeted in
            anyDropDebounceTask?.cancel()

            if isTargeted {
                if vm.notchState == .closed && boringShelf {
                    coordinator.currentView = .shelf
                    doOpen()
                }
                return
            }

            anyDropDebounceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }

                if vm.dropEvent {
                    vm.dropEvent = false
                    return
                }

                vm.dropEvent = false
                if !isHovering && !SharingStateManager.shared.preventNotchClose {
                    vm.close()
                }
            }
        }
    }

    @ViewBuilder
    func NotchLayout() -> some View {
        VStack(alignment: .leading) {
            VStack(alignment: .leading) {
                if coordinator.helloAnimationRunning {
                    Spacer()
                    HelloAnimation(onFinish: {
                        vm.closeHello()
                    }).frame(
                        width: getClosedNotchSize().width,
                        height: 80
                    )
                    .padding(.top, 40)
                    Spacer()
                } else {
                    if shouldShowBatteryNotification {
                        let batteryWing: CGFloat = isHovering ? 148 : 38
                        let earHeight = vm.effectiveClosedNotchHeight > 0 ? max(28, vm.effectiveClosedNotchHeight) : 32
                        HStack(spacing: 0) {
                            HStack(spacing: 6) {
                                Image(systemName: batteryModel.isCharging ? "bolt.fill" : (batteryModel.isInLowPowerMode ? "battery.25percent" : "powerplug.fill"))
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(batteryModel.isCharging ? .green : (batteryModel.isInLowPowerMode ? .yellow : .white.opacity(0.85)))
                                    .frame(width: 18, height: 18)

                                if isHovering {
                                    Text(batteryModel.statusText)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .tracking(-0.1)
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .transition(.opacity.combined(with: .offset(x: -4)))
                                }
                            }
                            .padding(.leading, 4)
                            .frame(width: batteryWing, height: earHeight, alignment: .leading)
                            .clipped()

                            Rectangle()
                                .fill(.clear)
                                .frame(width: vm.closedNotchSize.width)

                            HStack(spacing: 5) {
                                if isHovering {
                                    Text("\(Int(batteryModel.levelBattery))%")
                                        .font(.system(size: 11, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(.white.opacity(0.75))
                                        .transition(.opacity.combined(with: .offset(x: 4)))
                                }
                                BoringBatteryView(
                                    batteryWidth: 26,
                                    isCharging: batteryModel.isCharging,
                                    isInLowPowerMode: batteryModel.isInLowPowerMode,
                                    isPluggedIn: batteryModel.isPluggedIn,
                                    levelBattery: batteryModel.levelBattery,
                                    isForNotification: true
                                )
                            }
                            .padding(.trailing, 4)
                            .frame(width: batteryWing, height: earHeight, alignment: .trailing)
                            .clipped()
                        }
                        .frame(height: earHeight, alignment: .center)
                        .animation(liveActivitySpring, value: isHovering)
                      } else if shouldShowUpdateReady {
                          UpdateReadyClosedView(
                              notchWidth: vm.closedNotchSize.width,
                              height: vm.effectiveClosedNotchHeight
                          )
                          .transition(.opacity)
                      } else if shouldShowInlineHUD {
                          InlineHUD(type: $coordinator.sneakPeek.type, value: $coordinator.sneakPeek.value, icon: $coordinator.sneakPeek.icon, hoverAnimation: $isHovering, gestureProgress: $gestureProgress)
                              .transition(.opacity)
                      } else if shouldShowBluetoothLiveActivity {
                          BluetoothAudioClosedNotchView(
                              closedHeight: vm.effectiveClosedNotchHeight,
                              centerSpacerWidth: vm.closedNotchSize.width,
                              isHovered: isHovering
                          )
                          .transition(.opacity)
                      } else if shouldShowListeningModeLiveActivity {
                          ListeningModeClosedNotchView(
                              closedHeight: vm.effectiveClosedNotchHeight,
                              centerSpacerWidth: vm.closedNotchSize.width,
                              isHovered: isHovering
                          )
                          .transition(.opacity)
                      } else if shouldShowSystemNotificationLiveActivity {
                          SystemNotificationClosedNotchView(
                              closedHeight: vm.effectiveClosedNotchHeight,
                              centerSpacerWidth: vm.closedNotchSize.width,
                              isHovered: isHovering
                          )
                          .transition(.opacity)
                      } else if vm.notchState == .open {
                          BoringHeader()
                              .frame(height: max(24, vm.effectiveClosedNotchHeight))
                              .opacity((!reduceMotion && gestureProgress != 0) ? 1.0 - min(abs(gestureProgress) * 0.035, 0.22) : 1.0)
                      } else {
                          VStack(alignment: .center, spacing: 0) {
                              closedNotchArbiterView(for: closedDecision)
                              closedNotchLyricsDrawer()
                          }
                      }

                      if coordinator.sneakPeek.show {
                          if (coordinator.sneakPeek.type != .music) && (coordinator.sneakPeek.type != .battery) && !inlineHUD && vm.notchState == .closed {
                              SystemEventIndicatorModifier(
                                  eventType: $coordinator.sneakPeek.type,
                                  value: $coordinator.sneakPeek.value,
                                  icon: $coordinator.sneakPeek.icon,
                                  sendEventBack: { newVal in
                                      switch coordinator.sneakPeek.type {
                                      case .volume:
                                          VolumeManager.shared.setAbsolute(Float32(newVal))
                                      case .brightness:
                                          BrightnessManager.shared.setAbsolute(value: Float32(newVal))
                                      case .backlight where coordinator.sneakPeek.icon.isEmpty:
                                          KeyboardBacklightManager.shared.setAbsolute(value: Float32(newVal))
                                      default:
                                          break
                                      }
                                  }
                              )
                              .padding(.bottom, 10)
                              .padding(.leading, 4)
                              .padding(.trailing, 8)
                          }
                          // Old sneak peek music
                          else if coordinator.sneakPeek.type == .music {
                              if vm.notchState == .closed && !vm.hideOnClosed && sneakPeekStyles == .standard {
                                  HStack(alignment: .center) {
                                      Image(systemName: "music.note")
                                      GeometryReader { geo in
                                          MarqueeText(.constant(musicManager.songTitle + " - " + musicManager.artistName),  textColor: playerColorTinting ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.6) : .gray, minDuration: 1, frameWidth: geo.size.width)
                                      }
                                  }
                                  .foregroundStyle(.gray)
                                  .padding(.bottom, 10)
                              }
                          }
                      }
                  }
              }
              .fixedSize(
                  horizontal: (coordinator.sneakPeek.show && (coordinator.sneakPeek.type == .music) && vm.notchState == .closed && !vm.hideOnClosed && sneakPeekStyles == .standard) || (coordinator.sneakPeek.show && (coordinator.sneakPeek.type != .music) && (vm.notchState == .closed)),
                  vertical: (coordinator.sneakPeek.show && (coordinator.sneakPeek.type == .music) && vm.notchState == .closed && !vm.hideOnClosed && sneakPeekStyles == .standard) || (coordinator.sneakPeek.show && (coordinator.sneakPeek.type != .music) && (vm.notchState == .closed))
              )
              .onDrop(
                  of: [.fileURL, .url, .utf8PlainText, .plainText, .data],
                  delegate: GeneralDropTargetDelegate(isTargeted: $headerDropTargeting)
              )
              .zIndex(2)
            if vm.notchState == .open {
                let openContentMaxHeight = max(108, vm.notchSize.height - max(24, vm.effectiveClosedNotchHeight) - 22)
                VStack {
                    if coordinator.currentView == .shelf && boringShelf {
                        ShelfView()
                    } else {
                        nonShelfTabContent(maxHeight: openContentMaxHeight)
                            .onDrop(
                                of: [.fileURL, .url, .utf8PlainText, .plainText, .data],
                                delegate: GeneralDropTargetDelegate(isTargeted: $nonShelfDropTargeting)
                            )
                            .onDisappear {
                                nonShelfDropTargeting = false
                            }
                    }
                }
                .transition(
                    reduceMotion
                        ? .opacity.animation(.easeInOut(duration: 0.16))
                        : .scale(scale: 0.94, anchor: .top)
                            .combined(with: .opacity)
                            .animation(.spring(response: 0.32, dampingFraction: 0.96))
                )
                .zIndex(1)
                .allowsHitTesting(vm.notchState == .open)
                .opacity((!reduceMotion && gestureProgress != 0) ? 1.0 - min(abs(gestureProgress) * 0.035, 0.22) : 1.0)
            }
        }
    }

    @ViewBuilder
    private func nonShelfTabContent(maxHeight: CGFloat) -> some View {
        switch coordinator.currentView {
        case .home, .shelf:
            NotchHomeView(albumArtNamespace: albumArtNamespace)
        case .clipboard:
            if showClipboardTab {
                ClipboardNotchView()
            } else {
                NotchHomeView(albumArtNamespace: albumArtNamespace)
            }
        case .agents:
            if showAgentsTab {
                AgentsNotchView()
                    .frame(maxWidth: .infinity, maxHeight: maxHeight, alignment: .top)
            } else {
                NotchHomeView(albumArtNamespace: albumArtNamespace)
            }
        case .timer:
            TimerPickerView()
                .frame(maxWidth: .infinity, maxHeight: maxHeight, alignment: .top)
        case .caffeine:
            CaffeinePickerView()
                .frame(maxWidth: .infinity, maxHeight: maxHeight, alignment: .top)
        }
    }

    @ViewBuilder
    private func closedNotchArbiterView(for decision: NotchClosedDecision) -> some View {
        let earHeight = DuoGlanceWingMetrics.earHeight(for: vm.effectiveClosedNotchHeight)
        let wingSpan = DuoGlanceWingMetrics.iconWingSpan(for: vm.effectiveClosedNotchHeight)

        switch decision.tier {
        case .t1ActionableInterrupt where !coordinator.isScreenLocked:
            if decision.rightWing == .agentApproval {
                let pending = agentHooks.currentRequest
                let agentAccent = pending?.matchedAgentKind?.accentColor ?? Color(red: 0.38, green: 0.78, blue: 1.0)
                let agentName = pending?.agentDisplayName ?? agentMonitor.activeKind.rawValue
                let approvalWingWidth: CGFloat = 52
                let approvalTotalWidth = closedCenterSpacerWidth + 2 * approvalWingWidth
                let rightBadgeLabel = pending?.request.toolName?.isEmpty == false
                    ? (pending?.request.toolName ?? agentName)
                    : agentName
                let detailLabel: String = {
                    if let summary = pending?.request.summary, !summary.isEmpty {
                        return summary
                    }
                    if let tool = pending?.request.toolName, !tool.isEmpty {
                        return tool
                    }
                    return agentName
                }()

                VStack(spacing: 4) {
                    HStack(spacing: 0) {
                        Group {
                            if let kind = pending?.matchedAgentKind {
                                DuoGlanceAgentWingView(
                                    role: .mascot,
                                    kind: kind,
                                    phase: .waiting,
                                    isWorking: false,
                                    isActive: true,
                                    contextPercentage: agentMonitor.contextPercentage,
                                    isLowPowerMode: coordinator.isLowPowerMode,
                                    closedHeight: vm.effectiveClosedNotchHeight,
                                    onTap: {
                                        if let pending { agentHooks.focusIDE(for: pending) } else { openAgentsTab() }
                                    }
                                )
                            } else {
                                Button {
                                    if let pending { agentHooks.focusIDE(for: pending) } else { openAgentsTab() }
                                } label: {
                                    Image(systemName: "terminal.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(agentAccent)
                                        .frame(width: wingSpan, height: earHeight, alignment: .center)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(width: approvalWingWidth, height: earHeight, alignment: .leading)

                        Rectangle()
                            .fill(.clear)
                            .frame(width: closedCenterSpacerWidth)

                        Button {
                            if let pending { agentHooks.focusIDE(for: pending) } else { openAgentsTab() }
                        } label: {
                            Text(rightBadgeLabel)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(agentAccent)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .buttonStyle(.plain)
                        .frame(width: approvalWingWidth, height: earHeight, alignment: .trailing)
                    }
                    .frame(width: approvalTotalWidth, height: earHeight, alignment: .center)

                    if let pending {
                        HStack(spacing: 6) {
                            Text(detailLabel)
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.86))
                                .lineLimit(1)
                                .truncationMode(.middle)

                            Spacer(minLength: 6)

                            Button {
                                agentHooks.deny(id: pending.id)
                            } label: {
                                Text(String(localized: "Deny"))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Color.white.opacity(0.14)))
                            }
                            .buttonStyle(.plain)

                            Button {
                                agentHooks.approve(id: pending.id)
                            } label: {
                                Text(String(localized: "Allow"))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(agentAccent.opacity(0.92)))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 6)
                        .padding(.bottom, 6)
                        .frame(width: approvalTotalWidth, alignment: .center)
                    }
                }
                .frame(width: approvalTotalWidth, alignment: .center)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            } else {
                let accent = NotchTimerManager.accent
                let buttonSize = min(21, max(18, earHeight - 11))

                HStack(spacing: 0) {
                    HStack(spacing: 5) {
                        closedInterruptIconButton(
                            systemName: "arrow.clockwise",
                            foreground: accent,
                            background: accent.opacity(0.24),
                            size: buttonSize,
                            help: String(localized: "Repeat Timer")
                        ) {
                            notchTimer.repeatLast()
                        }

                        closedInterruptIconButton(
                            systemName: "xmark",
                            foreground: .white.opacity(0.85),
                            background: .white.opacity(0.15),
                            size: buttonSize,
                            help: String(localized: "Stop")
                        ) {
                            notchTimer.cancel()
                        }
                    }
                    .padding(.leading, 4)
                    .frame(width: NotchInterruptPillWingView.wingWidth, height: earHeight, alignment: .leading)

                    Rectangle()
                        .fill(.clear)
                        .frame(width: closedCenterSpacerWidth)

                    NotchInterruptPillWingView(
                        kind: .timerFinished(
                            label: notchTimer.remainingText,
                            accentColor: accent
                        ),
                        closedHeight: vm.effectiveClosedNotchHeight,
                        onAction: {
                            notchTimer.cancel()
                        }
                    )
                }
                .frame(height: earHeight, alignment: .center)
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            }

        case .t2DuoGlance where !coordinator.isScreenLocked:
            let symWidth = symmetricWingWidth(for: decision)
            HStack(spacing: 0) {
                duoGlanceWingView(for: decision.leftWing)
                    .frame(width: symWidth, height: earHeight, alignment: .leading)

                Rectangle()
                    .fill(.clear)
                    .frame(width: closedCenterSpacerWidth)

                duoGlanceWingView(for: decision.rightWing)
                    .frame(width: symWidth, height: earHeight, alignment: .trailing)
            }
            .frame(height: earHeight, alignment: .center)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))

        case .t3AmbientSingle:
            if decision.leftWing == .albumArt && (decision.showsClosedLyricsTicker || decision.rightWing == .musicSpectrum) {
                MusicLiveActivity()
                    .frame(alignment: .center)
            } else if decision.leftWing == .agentMascot && !coordinator.isScreenLocked {
                AgentClosedNotchView(
                    closedHeight: vm.effectiveClosedNotchHeight,
                    centerSpacerWidth: closedCenterSpacerWidth
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.95)))
            } else if decision.leftWing == .timerCountdown && !coordinator.isScreenLocked {
                TimerClosedNotchView(
                    closedHeight: vm.effectiveClosedNotchHeight,
                    centerSpacerWidth: vm.closedNotchSize.width
                )
                .transition(.opacity)
            } else {
                Rectangle().fill(.clear).frame(width: vm.closedNotchSize.width - 20, height: vm.effectiveClosedNotchHeight)
            }

        case .idle:
            if !coordinator.expandingView.show && vm.notchState == .closed
                && (!musicManager.isPlaying && musicManager.isPlayerIdle)
                && !coordinator.isScreenLocked && !coordinator.isDisplayAsleep
                && showNotHumanFace && !vm.hideOnClosed
            {
                BoringFaceAnimation()
            } else {
                Rectangle().fill(.clear).frame(width: vm.closedNotchSize.width - 20, height: vm.effectiveClosedNotchHeight)
            }

        default:
            Rectangle().fill(.clear).frame(width: vm.closedNotchSize.width - 20, height: vm.effectiveClosedNotchHeight)
        }
    }

    @ViewBuilder
    private func closedNotchLyricsDrawer() -> some View {
        if shouldMountClosedLyricsView {
            let spectrumColor = coloredSpectrogram
                ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.72)
                : Color(white: 0.78)
            let drawerWidth: CGFloat = (isClosedLyricsDrawerExpanded || (keepClosedLyricsMountedForRetract && closedDecision.tier != .idle))
                ? closedLyricsMaxWidth
                : 0

            ClosedNotchLyricsView(
                maxWidth: closedLyricsMaxWidth,
                closedHeight: 22,
                isFullscreen: isActiveScreenFullscreen,
                accentColor: spectrumColor,
                isPresented: isClosedLyricsAllowed,
                onActiveContentChange: handleClosedLyricsActiveContentChange
            )
            .frame(width: closedLyricsMaxWidth, height: Self.closedLyricsDrawerHeight, alignment: .bottom)
            .opacity(isClosedLyricsDrawerExpanded ? 1 : 0)
            .scaleEffect(isClosedLyricsDrawerExpanded ? 1 : (reduceMotion ? 1 : 0.96), anchor: .top)
            .frame(
                width: drawerWidth,
                height: isClosedLyricsDrawerExpanded ? Self.closedLyricsDrawerHeight : 0,
                alignment: .bottom
            )
            .clipped()
            .allowsHitTesting(false)
        }
    }

    private func scheduleClosedLyricsRetractCleanup() {
        closedLyricsRetractCleanupTask?.cancel()
        closedLyricsRetractCleanupTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(440))
            guard !Task.isCancelled, !isClosedLyricsDrawerExpanded else { return }
            withAnimation(liveActivitySpring) {
                keepClosedLyricsMountedForRetract = false
            }
            closedLyricsRetractCleanupTask = nil
        }
    }

    private func handleClosedLyricsActiveContentChange(_ hasContent: Bool) {
        if hasContent {
            guard isClosedLyricsAllowed else {
                if hasClosedLyricContent {
                    withAnimation(closedLyricsDrawerSpring) {
                        hasClosedLyricContent = false
                    }
                }
                if keepClosedLyricsMountedForRetract && closedLyricsRetractCleanupTask == nil {
                    scheduleClosedLyricsRetractCleanup()
                }
                return
            }
            closedLyricsRetractCleanupTask?.cancel()
            closedLyricsRetractCleanupTask = nil
            keepClosedLyricsMountedForRetract = true
        }
        if hasClosedLyricContent != hasContent {
            withAnimation(closedLyricsDrawerSpring) {
                hasClosedLyricContent = hasContent
            }
        }
    }

    @ViewBuilder
    private func duoGlanceWingView(for slot: NotchWingSlot) -> some View {
        switch slot {
        case .albumArt:
            compactAlbumArtWing
        case .musicSpectrum:
            compactSpectrumWing
        case .agentMascot:
            DuoGlanceAgentWingView(
                monitor: agentMonitor,
                role: .mascot,
                closedHeight: vm.effectiveClosedNotchHeight,
                isHovered: isHovering,
                isLowPowerMode: coordinator.isLowPowerMode,
                onTap: { openAgentsTab() }
            )
        case .agentStatus:
            DuoGlanceAgentWingView(
                monitor: agentMonitor,
                role: .status,
                closedHeight: vm.effectiveClosedNotchHeight,
                isHovered: isHovering,
                isLowPowerMode: coordinator.isLowPowerMode,
                onTap: { openAgentsTab() }
            )
        case .timerCountdown:
            DuoGlanceTimerWingView(
                timer: notchTimer,
                closedHeight: vm.effectiveClosedNotchHeight,
                onTap: {
                    coordinator.currentView = .timer
                    doOpen()
                }
            )
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var compactAlbumArtWing: some View {
        let earHeight = DuoGlanceWingMetrics.earHeight(for: vm.effectiveClosedNotchHeight)
        let wingSpan = DuoGlanceWingMetrics.iconWingSpan(for: vm.effectiveClosedNotchHeight)

        Image(nsImage: musicManager.albumArt)
            .resizable()
            .overlay {
                if let outgoing = musicManager.outgoingAutoMixArt, musicManager.outgoingAutoMixArtOpacity > 0.005 {
                    Image(nsImage: outgoing)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .opacity(musicManager.outgoingAutoMixArtOpacity)
                        .allowsHitTesting(false)
                }
            }
            .clipped()
            .clipShape(
                RoundedRectangle(
                    cornerRadius: MusicPlayerImageSizes.cornerRadiusInset.closed
                )
            )
            .matchedGeometryEffect(id: "albumArt", in: albumArtNamespace)
            .frame(width: wingSpan, height: wingSpan)
            .overlay(alignment: .bottomTrailing) {
                if showFocusLiveActivity, !coordinator.isScreenLocked, let focus = systemNotificationMonitor.activeFocus {
                    Image(systemName: focus.symbol)
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(focus.tint)
                        .frame(width: 12, height: 12)
                        .background(Circle().fill(Color.black.opacity(0.88)))
                        .offset(x: 2, y: 2)
                        .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
                }
            }
            .frame(width: wingSpan, height: earHeight, alignment: .center)
    }

    @ViewBuilder
    private var compactSpectrumWing: some View {
        let earHeight = DuoGlanceWingMetrics.earHeight(for: vm.effectiveClosedNotchHeight)
        let wingSpan = DuoGlanceWingMetrics.iconWingSpan(for: vm.effectiveClosedNotchHeight)
        let isAutoMixing = autoMixMonitor.isMixing && Defaults[.showAutoMixIndicator]
        let spectrumColor = coloredSpectrogram
            ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.72)
            : Color(white: 0.78)
        let ringColor = coloredSpectrogram
            ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.72)
            : Color.white.opacity(0.9)

        HStack {
            if isAutoMixing {
                AutoMixAlchemyRingsView(diameter: 11.5, accent: ringColor)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.85)))
            } else if useMusicVisualizer {
                AudioSpectrumView(
                    isPlaying: $musicManager.isPlaying,
                    color: spectrumColor
                )
                .frame(width: 17, height: 12)
                .matchedGeometryEffect(id: "spectrum", in: albumArtNamespace)
                .transition(.opacity)
            } else {
                LottieAnimationContainer()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity)
            }
        }
        .animation(liveActivitySpring, value: isAutoMixing)
        .frame(width: wingSpan, height: earHeight, alignment: .center)
    }

    private func closedInterruptIconButton(
        systemName: String,
        foreground: Color,
        background: Color,
        size: CGFloat,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: max(8.5, size * 0.45), weight: .bold))
                .foregroundStyle(foreground)
                .frame(width: size, height: size)
                .background(Circle().fill(background))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    @ViewBuilder
    func BoringFaceAnimation() -> some View {
        HStack {
            HStack {
                Rectangle()
                    .fill(.clear)
                    .frame(
                        width: max(0, vm.effectiveClosedNotchHeight - 12),
                        height: max(0, vm.effectiveClosedNotchHeight - 12)
                    )
                Rectangle()
                    .fill(.clear)
                    .frame(width: vm.closedNotchSize.width - 20)
                MinimalFaceFeatures()
            }
        }.frame(
            height: vm.effectiveClosedNotchHeight,
            alignment: .center
        )
    }

    @ViewBuilder
    func MusicLiveActivity() -> some View {
        let isAutoMixing = autoMixMonitor.isMixing && Defaults[.showAutoMixIndicator]
        let spectrumColor = Defaults[.coloredSpectrogram]
            ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.72)
            : Color(white: 0.78)
        let ringColor = Defaults[.coloredSpectrogram]
            ? Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.72)
            : Color.white.opacity(0.9)

        HStack {
            Image(nsImage: musicManager.albumArt)
                .resizable()
                .overlay {
                    if let outgoing = musicManager.outgoingAutoMixArt, musicManager.outgoingAutoMixArtOpacity > 0.005 {
                        Image(nsImage: outgoing)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .opacity(musicManager.outgoingAutoMixArtOpacity)
                            .allowsHitTesting(false)
                    }
                }
                .clipped()
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: MusicPlayerImageSizes.cornerRadiusInset.closed)
                )
                .matchedGeometryEffect(id: "albumArt", in: albumArtNamespace)
                .frame(
                    width: max(0, vm.effectiveClosedNotchHeight - 12),
                    height: max(0, vm.effectiveClosedNotchHeight - 12)
                )
                .overlay(alignment: .bottomTrailing) {
                    if showFocusLiveActivity, !coordinator.isScreenLocked, let focus = systemNotificationMonitor.activeFocus {
                        Image(systemName: focus.symbol)
                            .font(.system(size: 7.5, weight: .bold))
                            .foregroundStyle(focus.tint)
                            .frame(width: 12, height: 12)
                            .background(Circle().fill(Color.black.opacity(0.88)))
                            .offset(x: 2, y: 2)
                            .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
                    }
                }

            Rectangle()
                .fill(.clear)
                .overlay(
                    HStack(alignment: .top) {
                        if coordinator.expandingView.show
                            && coordinator.expandingView.type == .music
                        {
                            MarqueeText(
                                .constant(musicManager.songTitle),
                                textColor: Defaults[.coloredSpectrogram]
                                    ? Color(nsColor: musicManager.avgColor) : Color.gray,
                                minDuration: 0.4,
                                frameWidth: 100
                            )
                            .opacity(
                                (coordinator.expandingView.show
                                    && Defaults[.sneakPeekStyles] == .inline)
                                    ? 1 : 0
                            )
                            Spacer(minLength: vm.closedNotchSize.width)
                            // Song Artist
                            Text(musicManager.artistName)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .foregroundStyle(
                                    Defaults[.coloredSpectrogram]
                                        ? Color(nsColor: musicManager.avgColor)
                                        : Color.gray
                                )
                                .opacity(
                                    (coordinator.expandingView.show
                                        && coordinator.expandingView.type == .music
                                        && Defaults[.sneakPeekStyles] == .inline)
                                        ? 1 : 0
                                )
                        }
                    }
                )
                .frame(
                    width: (coordinator.expandingView.show
                        && coordinator.expandingView.type == .music
                        && Defaults[.sneakPeekStyles] == .inline)
                        ? 380
                        : vm.closedNotchSize.width
                            + -cornerRadiusInsets.closed.top
                )
                .clipped()

            let showAgentCompletedCheckmark = enableAgentLiveActivity
                && agentMonitor.completedPulseSessionID != nil
                && !isLockScreenSurfaceActive

            HStack {
                if showAgentCompletedCheckmark {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color(red: 0.24, green: 0.88, blue: 0.50))
                        .shadow(color: Color(red: 0.24, green: 0.88, blue: 0.50).opacity(0.55), radius: 4)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .scale(scale: 0.65).combined(with: .opacity)
                        )
                } else if isAutoMixing {
                    AutoMixAlchemyRingsView(diameter: 11.5, accent: ringColor)
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.85)))
                } else if useMusicVisualizer {
                    AudioSpectrumView(
                        isPlaying: $musicManager.isPlaying,
                        color: spectrumColor
                    )
                    .frame(width: 17, height: 12)
                    .matchedGeometryEffect(id: "spectrum", in: albumArtNamespace)
                    .transition(.opacity)
                } else {
                    LottieAnimationContainer()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(.opacity)
                }
            }
            .animation(liveActivitySpring, value: showAgentCompletedCheckmark)
            .animation(liveActivitySpring, value: isAutoMixing)
            .frame(
                width: max(
                    0,
                    vm.effectiveClosedNotchHeight - 12
                        + (reduceMotion ? 0 : gestureProgress / 2)
                ),
                height: max(
                    0,
                    vm.effectiveClosedNotchHeight - 12
                ),
                alignment: .center
            )
            .overlay(alignment: .bottomTrailing) {
                if enableAgentLiveActivity && agentMonitor.isActive && !isLockScreenSurfaceActive && !showAgentCompletedCheckmark && !isAutoMixing {
                    Circle()
                        .fill(agentMonitor.activeBrandColor)
                        .frame(width: 5.5, height: 5.5)
                        .shadow(color: agentMonitor.activeBrandColor.opacity(0.9), radius: 3)
                        .offset(x: -0.5, y: -0.5)
                        .transition(.opacity)
                }
            }
        }
        .frame(
            height: vm.effectiveClosedNotchHeight,
            alignment: .center
        )
    }

    @ViewBuilder
    var dragDetector: some View {
        if boringShelf && vm.notchState == .closed {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onDrop(of: [.fileURL, .url, .utf8PlainText, .plainText, .data, .image], isTargeted: $vm.dragDetectorTargeting) { providers in
                    vm.dropEvent = true
                    ShelfStateViewModel.shared.load(providers)
                    return true
                }
                .onDisappear {
                    vm.dragDetectorTargeting = false
                }
        } else {
            EmptyView()
        }
    }

    private func doOpen() {
        withAnimation(animationSpring) {
            vm.open()
        }
    }

    /// Hover and swipe opens: straight to the Agents tab while an agent works, when the user asked for it
    private func openForUser() {
        if Defaults[.openAgentsTabWhileWorking] && AntigravityAgentMonitor.shared.isWorkingNow {
            openAgentsTab()
        } else {
            doOpen()
        }
    }

    private func openAgentsTab() {
        guard Defaults[.showAgentsTab] else {
            doOpen()
            return
        }
        withAnimation(animationSpring) {
            coordinator.currentView = .agents
            vm.open()
        }
    }

    // MARK: - Hover Management

    private func handleHover(_ hovering: Bool) {
        if coordinator.firstLaunch { return }
        hoverTask?.cancel()
        
        let hoverKey = vm.screenUUID ?? "default"
        if hovering {
            withAnimation(animationSpring) {
                isHovering = true
            }

            let isShowingCompactBanner = shouldShowBluetoothLiveActivity
                || shouldShowListeningModeLiveActivity
                || shouldShowSystemNotificationLiveActivity
                || shouldShowBatteryNotification

            if isShowingCompactBanner {
                coordinator.setExpandingViewHover(true, screenUUID: hoverKey)
            }
            
            if vm.notchState == .closed && Defaults[.enableHaptics] {
                haptics.toggle()
            }
            
            // A HUD no longer blocks hover-to-open, except when its own expansion put the notch under the cursor
            let hoverCausedBySneakPeek = coordinator.sneakPeek.show
                && Date().timeIntervalSince(coordinator.sneakPeekShownAt) < 0.4
            guard vm.notchState == .closed,
                  !hoverCausedBySneakPeek,
                  !blocksHoverToOpen,
                  Defaults[.openNotchOnHover] else { return }
            
            hoverTask = Task {
                try? await Task.sleep(for: .seconds(Defaults[.minimumHoverDuration]))
                guard !Task.isCancelled else { return }
                
                await MainActor.run {
                    guard self.vm.notchState == .closed,
                          self.isHovering,
                          !self.blocksHoverToOpen else { return }
                    
                    if self.coordinator.expandingView.show {
                        self.coordinator.toggleExpandingView(status: false, type: self.coordinator.expandingView.type)
                    }
                    self.openForUser()
                }
            }
        } else {
            coordinator.setExpandingViewHover(false, screenUUID: hoverKey)
            hoverTask = Task {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                
                await MainActor.run {
                    withAnimation(animationSpring) {
                        self.isHovering = false
                    }
                    
                    let isMenuTracking = RunLoop.main.currentMode != .default && RunLoop.main.currentMode != nil
                    if self.vm.notchState == .open
                        && !isMenuTracking
                        && NSEvent.pressedMouseButtons == 0
                        && !self.vm.anyDropZoneTargeting
                        && !self.vm.isBatteryPopoverActive
                        && !SharingStateManager.shared.preventNotchClose {
                        self.vm.close()
                    }
                }
            }
        }
    }

    private func isPointerOutsideOpenNotch() -> Bool {
        guard let screen = getScreenFrame(vm.screenUUID) else { return false }
        let margin: CGFloat = 8
        let width = vm.notchSize.width + margin * 2
        let height = vm.notchSize.height + vm.chinHeight + margin
        let area = NSRect(x: screen.midX - width / 2, y: screen.maxY - height, width: width, height: height + margin)
        return !area.contains(NSEvent.mouseLocation)
    }

    // MARK: - Gesture Handling

    /// Progressive Apple-style rubber-band damping (c = 0.55) for soft boundary resistance.
    private func rubberBand(_ offset: CGFloat, dimension: CGFloat, constant: CGFloat = 0.55) -> CGFloat {
        guard dimension > 0, offset != 0 else { return 0 }
        let magnitude = abs(offset)
        let damped = (magnitude * dimension * constant) / (dimension + constant * magnitude)
        return offset >= 0 ? damped : -damped
    }

    private func handleDownGesture(translation: CGFloat, phase: NSEvent.Phase) {
        if phase == .ended || phase == .cancelled {
            withAnimation(gestureReleaseSpring) { gestureProgress = .zero }
            return
        }
        guard vm.notchState == .closed else { return }

        let sensitivity = max(Defaults[.gestureSensitivity], 1)
        let rawProgress = (translation / sensitivity) * 18

        if !reduceMotion {
            gestureProgress = rubberBand(rawProgress, dimension: 16)
        }

        if translation > sensitivity {
            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
            withAnimation(gestureReleaseSpring) {
                gestureProgress = .zero
            }
            openForUser()
        }
    }

    private func handleUpGesture(translation: CGFloat, phase: NSEvent.Phase) {
        if phase == .ended || phase == .cancelled {
            withAnimation(gestureReleaseSpring) {
                gestureProgress = .zero
            }
            return
        }
        guard vm.notchState == .open && !vm.isHoveringCalendar else { return }

        let sensitivity = max(Defaults[.gestureSensitivity], 1)
        let rawProgress = (translation / sensitivity) * 18

        if !reduceMotion {
            gestureProgress = -rubberBand(rawProgress, dimension: 16)
        }

        if translation > sensitivity {
            withAnimation(animationSpring) {
                isHovering = false
            }
            if !SharingStateManager.shared.preventNotchClose {
                withAnimation(gestureReleaseSpring) {
                    gestureProgress = .zero
                }
                vm.close()
            }

            if Defaults[.enableHaptics] {
                haptics.toggle()
            }
        }
    }
}

struct FullScreenDropDelegate: DropDelegate {
    @Binding var isTargeted: Bool
    let onDrop: () -> Void

    func dropEntered(info _: DropInfo) {
        isTargeted = true
    }

    func dropExited(info _: DropInfo) {
        isTargeted = false
    }

    func performDrop(info _: DropInfo) -> Bool {
        isTargeted = false
        onDrop()
        return true
    }

}

struct GeneralDropTargetDelegate: DropDelegate {
    @Binding var isTargeted: Bool

    func dropEntered(info: DropInfo) {
        isTargeted = true
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        return DropProposal(operation: .cancel)
    }

    func performDrop(info: DropInfo) -> Bool {
        return false
    }
}

#Preview {
    let vm = BoringViewModel()
    vm.open()
    return ContentView()
        .environmentObject(vm)
        .frame(width: vm.notchSize.width, height: vm.notchSize.height)
}
