//
//  AudioChainBadgeView.swift
//  boringNotch
//
//  Apple-native factual CoreAudio hardware chain badge for NotchHomeView (.compact)
//  and the Lock Screen player (.lockScreen).
//

import Defaults
import SwiftUI

public extension Defaults.Keys {
    static let showAudioChainBadge = Key<Bool>("showAudioChainBadge", default: true)
}

/// Crisp, strictly factual CoreAudio output chain badge showing transport SF Symbol + tabular hardware rate/depth.
public struct AudioChainBadgeView: View {
    public enum Style: Equatable, Sendable {
        /// Tight pill for `NotchHomeView` (e.g. `48 kHz` or `96 kHz · 24-bit`, full device in hover tooltip).
        case compact
        /// Full hardware readout for the Lock Screen player (e.g. `AirPods Pro · 48 kHz`, `USB DAC · 96 kHz · 24-bit`).
        case lockScreen
    }

    public let style: Style
    public var accentColor: Color?
    public var previewSnapshot: AudioChainSnapshot?
    public var onTap: (() -> Void)?

    @Default(.showAudioChainBadge) private var showAudioChainBadge
    @ObservedObject private var monitor = CoreAudioChainMonitor.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var observerToken: UUID?
    @State private var isHovered: Bool = false

    public init(
        style: Style = .compact,
        accentColor: Color? = nil,
        previewSnapshot: AudioChainSnapshot? = nil,
        onTap: (() -> Void)? = nil
    ) {
        self.style = style
        self.accentColor = accentColor
        self.previewSnapshot = previewSnapshot
        self.onTap = onTap
    }

    private var activeSnapshot: AudioChainSnapshot? {
        previewSnapshot ?? monitor.snapshot
    }

    private var formatStyle: AudioChainBadgeFormatStyle {
        switch style {
        case .compact:
            return .compact
        case .lockScreen:
            return .full
        }
    }

    private var formattedText: String {
        guard let snapshot = activeSnapshot else { return "" }
        return CoreAudioFormatFormatter.format(snapshot, style: formatStyle)
    }

    private var fullTooltipText: String {
        guard let snapshot = activeSnapshot else { return "" }
        return CoreAudioFormatFormatter.format(snapshot, style: .full, maxDeviceNameLength: 48)
    }

    public var body: some View {
        Group {
            if showAudioChainBadge,
               let snapshot = activeSnapshot,
               !formattedText.isEmpty {
                badgeContent(for: snapshot)
                    .help(fullTooltipText)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(CoreAudioFormatFormatter.accessibilitySummary(for: snapshot))
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(
            reduceMotion ? .easeInOut(duration: 0.14) : .spring(response: 0.30, dampingFraction: 0.96),
            value: formattedText
        )
        .onAppear {
            syncObserverToken(isVisible: true)
        }
        .onDisappear {
            syncObserverToken(isVisible: false)
        }
        .onChange(of: showAudioChainBadge) { _, enabled in
            syncObserverToken(isVisible: enabled)
        }
    }

    @ViewBuilder
    private func badgeContent(for snapshot: AudioChainSnapshot) -> some View {
        let label = badgeLabel(for: snapshot)
        if let onTap {
            Button(action: onTap) {
                label
            }
            .buttonStyle(AudioChainBadgePressStyle(reduceMotion: reduceMotion))
            .onHover { hovering in
                isHovered = hovering
            }
        } else {
            label
                .onHover { hovering in
                    isHovered = hovering
                }
        }
    }

    private func badgeLabel(for snapshot: AudioChainSnapshot) -> some View {
        let isLockScreen = style == .lockScreen
        let symbolName = snapshot.transportKind.sfSymbolName(deviceName: snapshot.deviceName)
        let iconTint: Color = accentColor?.opacity(0.92) ?? Color.white.opacity(isLockScreen ? 0.78 : 0.74)
        let textTint: Color = Color.white.opacity(isLockScreen ? 0.86 : 0.80)
        let fillOpacity: Double = {
            if isHovered && onTap != nil {
                return isLockScreen ? 0.15 : 0.13
            }
            return isLockScreen ? 0.09 : 0.075
        }()
        let borderOpacity: Double = {
            if isHovered && onTap != nil {
                return isLockScreen ? 0.24 : 0.22
            }
            return isLockScreen ? 0.15 : 0.12
        }()

        return HStack(spacing: isLockScreen ? 5 : 4) {
            Image(systemName: symbolName)
                .font(.system(size: isLockScreen ? 10 : 8.5, weight: .semibold))
                .foregroundStyle(iconTint)
                .imageScale(.small)

            Text(verbatim: formattedText)
                .font(.system(size: isLockScreen ? 10.5 : 9.5, weight: .medium))
                .monospacedDigit()
                .tracking(isLockScreen ? -0.08 : -0.10)
                .foregroundStyle(textTint)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, isLockScreen ? 8 : 6)
        .padding(.vertical, isLockScreen ? 3.5 : 2.5)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white.opacity(fillOpacity))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(borderOpacity), lineWidth: isLockScreen ? 0.7 : 0.6)
                )
        )
        .contentShape(Capsule(style: .continuous))
    }

    private func syncObserverToken(isVisible: Bool) {
        guard previewSnapshot == nil else { return }
        let shouldObserve = isVisible && showAudioChainBadge
        if shouldObserve {
            if observerToken == nil {
                observerToken = monitor.beginObserving()
            }
        } else if let token = observerToken {
            monitor.endObserving(token)
            observerToken = nil
        }
    }
}

private struct AudioChainBadgePressStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.10),
                value: configuration.isPressed
            )
    }
}
