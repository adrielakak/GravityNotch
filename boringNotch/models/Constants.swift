//
//  Constants.swift
//  boringNotch
//
//  Created by Richard Kunkli on 2024. 10. 17..
//

import SwiftUI
import Defaults

private let availableDirectories = FileManager
    .default
    .urls(for: .documentDirectory, in: .userDomainMask)
let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
let bundleIdentifier = Bundle.main.bundleIdentifier!
let appVersion = "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))"

let temporaryDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
let spacing: CGFloat = 16

struct CustomVisualizer: Codable, Hashable, Equatable, Defaults.Serializable {
    let UUID: UUID
    var name: String
    var url: URL
    var speed: CGFloat = 1.0
}

enum CalendarSelectionState: Codable, Defaults.Serializable {
    case all
    case selected(Set<String>)
}

enum HideNotchOption: String, Defaults.Serializable {
    case always
    case nowPlayingOnly
    case never
}

// Define notification names at file scope
extension Notification.Name {
    static let mediaControllerChanged = Notification.Name("mediaControllerChanged")
}

// Media controller types for selection in settings
enum MediaControllerType: String, CaseIterable, Identifiable, Defaults.Serializable {
    case nowPlaying = "Now Playing"
    case appleMusic = "Apple Music"
    case spotify = "Spotify"
    case youtubeMusic = "YouTube Music"
    
    var id: String { self.rawValue }
}

// Sneak peek styles for selection in settings
enum SneakPeekStyle: String, CaseIterable, Identifiable, Defaults.Serializable {
    case standard = "Default"
    case inline = "Inline"
    
    var id: String { self.rawValue }
}

// Action to perform when Option (⌥) is held while pressing media keys
enum OptionKeyAction: String, CaseIterable, Identifiable, Defaults.Serializable {
    case openSettings = "Open System Settings"
    case showHUD = "Show HUD"
    case none = "No Action"

    var id: String { self.rawValue }
}

// Application language override in Settings -> General
enum AppLanguage: String, CaseIterable, Identifiable, Defaults.Serializable {
    case system = "system"
    case french = "fr"
    case english = "en"

    var id: String { self.rawValue }

    var locale: Locale {
        switch self {
        case .system:
            return .autoupdatingCurrent
        case .french:
            return Locale(identifier: "fr")
        case .english:
            return Locale(identifier: "en")
        }
    }

    var localizedName: String {
        switch self {
        case .system:
            return String(localized: "System")
        case .french:
            return "Français"
        case .english:
            return "English"
        }
    }

    static func apply(_ language: AppLanguage) {
        switch language {
        case .system:
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        case .french, .english:
            UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
        }
        UserDefaults.standard.synchronize()
    }
}

extension Defaults.Keys {
    // MARK: General
    static let appLanguage = Key<AppLanguage>("appLanguage", default: .system)
    static let menubarIcon = Key<Bool>("menubarIcon", default: true)
    static let showOnAllDisplays = Key<Bool>("showOnAllDisplays", default: false)
    static let automaticallySwitchDisplay = Key<Bool>("automaticallySwitchDisplay", default: true)
    static let releaseName = Key<String>("releaseName", default: "Flying Rabbit 🐇🪽")
    
    // MARK: Behavior
    static let minimumHoverDuration = Key<TimeInterval>("minimumHoverDuration", default: 0.3)
    static let enableHaptics = Key<Bool>("enableHaptics", default: true)
    static let openNotchOnHover = Key<Bool>("openNotchOnHover", default: true)
    static let extendHoverArea = Key<Bool>("extendHoverArea", default: false)
    static let notchHeightMode = Key<WindowHeightMode>(
        "notchHeightMode",
        default: WindowHeightMode.matchRealNotchSize
    )
    static let nonNotchHeightMode = Key<WindowHeightMode>(
        "nonNotchHeightMode",
        default: WindowHeightMode.matchMenuBar
    )
    static let nonNotchHeight = Key<CGFloat>("nonNotchHeight", default: 32)
    static let notchHeight = Key<CGFloat>("notchHeight", default: 32)
    //static let openLastTabByDefault = Key<Bool>("openLastTabByDefault", default: false)
    static let showOnLockScreen = Key<Bool>("showOnLockScreen", default: true)
    static let lockScreenMediaPlayer = Key<Bool>("lockScreenMediaPlayer", default: true)
    static let lockScreenShowLyrics = Key<Bool>("lockScreenShowLyrics", default: true)
    static let lockScreenHideMissingLyrics = Key<Bool>("lockScreenHideMissingLyrics", default: true)
    static let lockScreenMediaAmbientGlow = Key<Bool>("lockScreenMediaAmbientGlow", default: true)
    static let lockScreenAnimatedArtwork = Key<Bool>("lockScreenAnimatedArtwork", default: true)
    static let lockScreenPlayerStyle = Key<LockScreenPlayerStyle>("lockScreenPlayerStyle", default: .player)
    /// The full screen lyrics layout keeps its own settings, so switching layouts never resets the other one
    static let lockScreenFullScreenShowLyrics = Key<Bool>("lockScreenFullScreenShowLyrics", default: true)
    static let lockScreenFullScreenLetterAnimation = Key<Bool>("lockScreenFullScreenLetterAnimation", default: true)
    static let lockScreenFullScreenHorizontalPosition = Key<Double>("lockScreenFullScreenHorizontalPosition", default: 0.5)
    static let lockScreenFullScreenVerticalPosition = Key<Double>("lockScreenFullScreenVerticalPosition", default: 0.5)
    /// 0 = far left / bottom, 1 = far right / top of the area the lock screen player can occupy.
    static let lockScreenMediaHorizontalPosition = Key<Double>("lockScreenMediaHorizontalPosition", default: 0.5)
    static let lockScreenMediaVerticalPosition = Key<Double>("lockScreenMediaVerticalPosition", default: 0.16)
    /// Apple Music radio songs that the notch heart added to the library ("title|artist" -> date),
    /// so removing the heart from the notch can take them out again.
    static let heartAddedLibraryTracks = Key<[String: Date]>("heartAddedLibraryTracks", default: [:])
    static let hideFromScreenRecording = Key<Bool>("hideFromScreenRecording", default: false)

    // MARK: Coding Agents Live Activity
    static let enableAgentLiveActivity = Key<Bool>("enableAgentLiveActivity", default: true)
    static let agentSpeechBubbles = Key<Bool>("agentSpeechBubbles", default: true)
    static let prioritizeAgentsOverPausedMusic = Key<Bool>("prioritizeAgentsOverPausedMusic", default: true)
    static let openAgentsTabWhileWorking = Key<Bool>("openAgentsTabWhileWorking", default: false)
    
    // MARK: Appearance
    static let showClipboardTab = Key<Bool>("showClipboardTab", default: true)
    static let clipboardHistoryLimit = Key<Int>("clipboardHistoryLimit", default: 40)
    static let persistClipboardHistory = Key<Bool>("persistClipboardHistory", default: true)
    static let showAgentsTab = Key<Bool>("showAgentsTab", default: true)
    static let showEmojis = Key<Bool>("showEmojis", default: false)
    //static let alwaysShowTabs = Key<Bool>("alwaysShowTabs", default: true)
    static let showMirror = Key<Bool>("showMirror", default: false)
    static let mirrorShape = Key<MirrorShapeEnum>("mirrorShape", default: MirrorShapeEnum.rectangle)
    static let settingsIconInNotch = Key<Bool>("settingsIconInNotch", default: true)
    static let showOCRButton = Key<Bool>("showOCRButton", default: true)
    static let notchTabsOrder = Key<[NotchTabItem]>("notchTabsOrder", default: NotchTabItem.defaultOrder)
    static let notchHeaderRightOrder = Key<[NotchHeaderTool]>("notchHeaderRightOrder", default: NotchHeaderTool.defaultOrder)
    static let notchBorderStyle = Key<NotchBorderStyle>("notchBorderStyle", default: .none)
    static let notchSurfaceStyle = Key<NotchSurfaceStyle>("notchSurfaceStyle", default: .pureBlack)
    static let notchCustomColorData = Key<Data?>("notchCustomColorData", default: nil)
    static let notchTintIntensity = Key<Double>("notchTintIntensity", default: 0.32)
    static let lightingEffect = Key<Bool>("lightingEffect", default: true)
    static let enableShadow = Key<Bool>("enableShadow", default: true)
    static let cornerRadiusScaling = Key<Bool>("cornerRadiusScaling", default: true)

    static let showNotHumanFace = Key<Bool>("showNotHumanFace", default: false)
    static let tileShowLabels = Key<Bool>("tileShowLabels", default: false)
    static let showCalendar = Key<Bool>("showCalendar", default: true)
    static let hideCompletedReminders = Key<Bool>("hideCompletedReminders", default: true)
    static let sliderColor = Key<SliderColorEnum>(
        "sliderUseAlbumArtColor",
        default: SliderColorEnum.white
    )
    static let playerColorTinting = Key<Bool>("playerColorTinting", default: true)
    static let useMusicVisualizer = Key<Bool>("useMusicVisualizer", default: true)
    static let customVisualizers = Key<[CustomVisualizer]>("customVisualizers", default: [])
    static let selectedVisualizer = Key<CustomVisualizer?>("selectedVisualizer", default: nil)
    
    // MARK: Gestures
    static let enableGestures = Key<Bool>("enableGestures", default: true)
    static let closeGestureEnabled = Key<Bool>("closeGestureEnabled", default: true)
    static let gestureSensitivity = Key<CGFloat>("gestureSensitivity", default: 200.0)
    
    // MARK: Media playback
    static let coloredSpectrogram = Key<Bool>("coloredSpectrogram", default: true)
    /// Off by default so first launch never triggers a macOS System Audio permission prompt unexpectedly
    static let realAudioSpectrogram = Key<Bool>("realAudioSpectrogram", default: false)
    static let enableSneakPeek = Key<Bool>("enableSneakPeek", default: false)
    static let sneakPeekStyles = Key<SneakPeekStyle>("sneakPeekStyles", default: .standard)
    static let waitInterval = Key<Double>("waitInterval", default: 3)
    static let showShuffleAndRepeat = Key<Bool>("showShuffleAndRepeat", default: false)
    static let enableLyrics = Key<Bool>("enableLyrics", default: true)
    static let showAutoMixIndicator = Key<Bool>("showAutoMixIndicator", default: true)
    /// LRCLIB for everyone by default; Apple Music (word timing, needs the user signed in) falls back to LRCLIB
    static let lyricsSource = Key<LyricsSource>("lyricsSource", default: .lrclib)
    /// Off by default: tracks without real word/syllable sync render cleanly line-by-line unless opted in
    static let lyricsEstimateWordTiming = Key<Bool>("lyricsEstimateWordTiming", default: false)
    static let musicControlSlots = Key<[MusicControlButton]>(
        "musicControlSlots",
        default: MusicControlButton.defaultLayout
    )
    static let musicControlSlotLimit = Key<Int>(
        "musicControlSlotLimit",
        default: MusicControlButton.defaultLayout.count
    )
    
    // MARK: Battery
    static let showPowerStatusNotifications = Key<Bool>("showPowerStatusNotifications", default: true)
    static let showBatteryIndicator = Key<Bool>("showBatteryIndicator", default: true)
    static let showBatteryPercentage = Key<Bool>("showBatteryPercentage", default: false)
    static let showPowerStatusIcons = Key<Bool>("showPowerStatusIcons", default: true)
    
    // MARK: Downloads
    static let enableDownloadListener = Key<Bool>("enableDownloadListener", default: true)
    static let enableSafariDownloads = Key<Bool>("enableSafariDownloads", default: true)
    static let selectedDownloadIndicatorStyle = Key<DownloadIndicatorStyle>("selectedDownloadIndicatorStyle", default: DownloadIndicatorStyle.progress)
    static let selectedDownloadIconStyle = Key<DownloadIconStyle>("selectedDownloadIconStyle", default: DownloadIconStyle.onlyAppIcon)
    
    // MARK: HUD
    static let hudReplacement = Key<Bool>("hudReplacement", default: true)
    static let hudTapSafetyTimeout = Key<Bool>("hudTapSafetyTimeout", default: false)
    static let lastLaunchedBuild = Key<String>("lastLaunchedBuild", default: "")
    static let showBluetoothAudioLiveActivity = Key<Bool>("showBluetoothAudioLiveActivity", default: true)
    static let showListeningModeLiveActivity = Key<Bool>("showListeningModeLiveActivity", default: true)
    static let showFocusLiveActivity = Key<Bool>("showFocusLiveActivity", default: true)
    static let showUniversalClipboardLiveActivity = Key<Bool>("showUniversalClipboardLiveActivity", default: true)
    static let showInputSourceLiveActivity = Key<Bool>("showInputSourceLiveActivity", default: true)
    static let timerSoundEnabled = Key<Bool>("timerSoundEnabled", default: true)
    static let showTimerButton = Key<Bool>("showTimerButton", default: true)
    static let showCaffeineButton = Key<Bool>("showCaffeineButton", default: true)
    static let timerLastMinutes = Key<Int>("timerLastMinutes", default: 25)
    static let caffeineLastMinutes = Key<Int>("caffeineLastMinutes", default: 60)
    static let inlineHUD = Key<Bool>("inlineHUD", default: true)
    static let enableGradient = Key<Bool>("enableGradient", default: false)
    static let systemEventIndicatorShadow = Key<Bool>("systemEventIndicatorShadow", default: false)
    static let systemEventIndicatorUseAccent = Key<Bool>("systemEventIndicatorUseAccent", default: false)
    static let showOpenNotchHUD = Key<Bool>("showOpenNotchHUD", default: true)
    static let showOpenNotchHUDPercentage = Key<Bool>("showOpenNotchHUDPercentage", default: true)
    static let showClosedNotchHUDPercentage = Key<Bool>("showClosedNotchHUDPercentage", default: false)
    // Option key modifier behaviour for media keys
    static let optionKeyAction = Key<OptionKeyAction>("optionKeyAction", default: OptionKeyAction.openSettings)
    
    // MARK: Shelf
    static let boringShelf = Key<Bool>("boringShelf", default: true)
    static let openShelfByDefault = Key<Bool>("openShelfByDefault", default: true)
    static let shelfTapToOpen = Key<Bool>("shelfTapToOpen", default: true)
    static let quickShareProvider = Key<String>("quickShareProvider", default: QuickShareProvider.defaultProvider.id)
    static let copyOnDrag = Key<Bool>("copyOnDrag", default: false)
    static let autoRemoveShelfItems = Key<Bool>("autoRemoveShelfItems", default: false)
    static let expandedDragDetection = Key<Bool>("expandedDragDetection", default: true)
    
    // MARK: Calendar
    static let calendarSelectionState = Key<CalendarSelectionState>("calendarSelectionState", default: .all)
    static let hideAllDayEvents = Key<Bool>("hideAllDayEvents", default: false)
    static let showFullEventTitles = Key<Bool>("showFullEventTitles", default: false)
    static let autoScrollToNextEvent = Key<Bool>("autoScrollToNextEvent", default: true)
    
    // MARK: Fullscreen Media Detection
    static let hideNotchOption = Key<HideNotchOption>("hideNotchOption", default: .nowPlayingOnly)
    
    // MARK: Media Controller
    static let mediaController = Key<MediaControllerType>("mediaController", default: defaultMediaController)
    
    // MARK: Advanced Settings
    static let useCustomAccentColor = Key<Bool>("useCustomAccentColor", default: false)
    static let customAccentColorData = Key<Data?>("customAccentColorData", default: nil)
    // Show or hide the title bar
    static let hideTitleBar = Key<Bool>("hideTitleBar", default: true)
    
    // Helper to determine the default media controller based on NowPlaying deprecation status
    static var defaultMediaController: MediaControllerType {
        if MusicManager.shared.isNowPlayingDeprecated {
            return .appleMusic
        } else {
            return .nowPlaying
        }
    }

    static let didClearLegacyURLCacheV1 = Key<Bool>("didClearLegacyURLCache_v1", default: false)
}
