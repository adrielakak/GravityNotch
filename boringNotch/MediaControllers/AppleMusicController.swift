//
//  AppleMusicController.swift
//  boringNotch
//
//  Created by Alexander on 2025-03-29.
//

import Foundation
import ImageIO
import Combine
import Defaults
import SwiftUI

class AppleMusicController: MediaControllerProtocol {
    // MARK: - Properties
    @Published private var playbackState: PlaybackState = PlaybackState(
        bundleIdentifier: "com.apple.Music",
        playbackRate: 1
    )
    
    var playbackStatePublisher: AnyPublisher<PlaybackState, Never> {
        $playbackState.eraseToAnyPublisher()
    }

    var supportsVolumeControl: Bool {
        return true
    }

    var supportsFavorite: Bool {
        return true
    }

    private var notificationTask: Task<Void, Never>?
    private var terminationObserver: NSObjectProtocol?
    private var positionResyncTask: Task<Void, Never>?
    private var periodicSyncTask: Task<Void, Never>?
    private var artworkRetryTask: Task<Void, Never>?
    private var artworkCheckTask: Task<Void, Never>?
    /// On a quick skip, Music can attach the cover it was still downloading for the previous track to the
    /// new one, and keeps answering it for that track. MediaRemote has the right one: remember the swap.
    private var correctedArtwork: (title: String, album: String, wrong: Data, right: Data)?
    // Spamming next track used to start dozens of overlapping refreshes. Only one runs at a time,
    // later requests just ask it to run once more.
    private var isRefreshing = false
    private var refreshRequested = false
    /// Favoriting a radio track adds it to the library in the background: until that copy exists,
    /// Music still reports it as not favorited. Keep the requested value for a few seconds.
    private var pendingFavorite: (title: String, value: Bool, until: Date)?
    
    // MARK: - Initialization
    // The state and the tasks are only touched on the main actor: they used to be mutated from several
    // cooperative threads at once, which crashed while releasing a replaced Task.
    init() {
        setupPlaybackStateChangeObserver()
        setupTerminationObserver()
        setupPeriodicSync()
        Task { @MainActor [weak self] in
            guard let self, self.isActive() else { return }
            await self.updatePlaybackInfo()
        }
    }
    
    private func setupPlaybackStateChangeObserver() {
        notificationTask = Task { @MainActor [weak self] in
            let notifications = DistributedNotificationCenter.default().notifications(
                named: NSNotification.Name("com.apple.Music.playerInfo")
            )
            
            for await notification in notifications {
                guard let self else { return }
                if (notification.userInfo?["Player State"] as? String) == "Stopped" || !self.isActive() {
                    self.resetToIdleState()
                    continue
                }
                await self.updatePlaybackInfo()
            }
        }
    }

    private func setupTerminationObserver() {
        terminationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier == "com.apple.Music" else { return }
            MainActor.assumeIsolated {
                self?.resetToIdleState()
            }
        }
    }

    @MainActor
    private func resetToIdleState() {
        positionResyncTask?.cancel()
        positionResyncTask = nil
        artworkRetryTask?.cancel()
        artworkRetryTask = nil
        artworkCheckTask?.cancel()
        artworkCheckTask = nil
        playbackState = .idle(bundleIdentifier: "com.apple.Music")
    }
    
    deinit {
        notificationTask?.cancel()
        if let terminationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(terminationObserver)
        }
        positionResyncTask?.cancel()
        periodicSyncTask?.cancel()
        artworkRetryTask?.cancel()
        artworkCheckTask?.cancel()
    }

    // Music stays silent on seeks, restarts and some track changes (notably from the lock screen), so the
    // displayed position would keep running as if nothing happened. A light poll keeps it honest.
    private func setupPeriodicSync() {
        periodicSyncTask = Task { @MainActor [weak self] in
            var idleTicks = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self else { return }
                guard self.isActive() else { continue }
                // Paused or stopped, Music announces a resume itself: a check every 10 s is enough
                // as a safety net, instead of waking Music every 2 s for hours
                if !self.playbackState.isPlaying {
                    idleTicks += 1
                    guard idleTicks >= 5 else { continue }
                }
                idleTicks = 0
                await self.syncWithPlayer()
            }
        }
    }

    // Compiling an AppleScript is far more expensive than running it, so the poll keeps one compiled
    // script. It runs on the shared AppleScript queue: two scripts running at once crash AppleEvents.
    private var compiledSyncScript: NSAppleScript?

    private func runSyncScript() async -> NSAppleEventDescriptor? {
        await withCheckedContinuation { continuation in
            AppleScriptHelper.queue.async { [weak self] in
                guard let self else {
                    continuation.resume(returning: nil)
                    return
                }
                if self.compiledSyncScript == nil {
                    let script = NSAppleScript(source: """
                    tell application "Music"
                        if it is running then
                            try
                                return {player position, name of current track, (player state is playing)}
                            on error
                                return {0, "", false}
                            end try
                        end if
                        return {0, "", false}
                    end tell
                    """)
                    var compileError: NSDictionary?
                    if script?.compileAndReturnError(&compileError) == true {
                        self.compiledSyncScript = script
                    }
                }
                var error: NSDictionary?
                continuation.resume(returning: self.compiledSyncScript?.executeAndReturnError(&error))
            }
        }
    }

    @MainActor
    private func syncWithPlayer() async {
        guard let descriptor = await runSyncScript(),
              descriptor.numberOfItems >= 3 else { return }
        let actual = descriptor.atIndex(1)?.doubleValue ?? 0
        let title = descriptor.atIndex(2)?.stringValue ?? ""
        let isPlaying = descriptor.atIndex(3)?.booleanValue ?? false

        let state = self.playbackState
        if (!title.isEmpty && title != state.title) || isPlaying != state.isPlaying {
            await updatePlaybackInfo()
            return
        }
        guard isPlaying else { return }
        let expected = state.currentTime + state.playbackRate * Date().timeIntervalSince(state.lastUpdated)
        if abs(expected - actual) > 0.5 {
            var corrected = state
            corrected.currentTime = actual
            corrected.lastUpdated = Date()
            self.playbackState = corrected
        }
    }
    
    // MARK: - Protocol Implementation
    func play() async {
        await executeCommand("play")
    }
    
    func pause() async {
        await executeCommand("pause")
    }
    
    func togglePlay() async {
        await executeCommand("playpause")
    }
    
    func nextTrack() async {
        await executeCommand("next track")
        try? await Task.sleep(for: .milliseconds(200))
        await updatePlaybackInfo()
    }
    
    func previousTrack() async {
        // "back track" restarts the current song, or goes to the previous one when already at its start.
        // "previous track" does nothing on the first track of a playlist.
        await executeCommand("back track")
        try? await Task.sleep(for: .milliseconds(200))
        await updatePlaybackInfo()
    }
    
    func seek(to time: Double) async {
        await executeCommand("set player position to \(time)")
        await updatePlaybackInfo()
    }
    
    func toggleShuffle() async {
        await executeCommand("set shuffle enabled to not shuffle enabled")
        try? await Task.sleep(for: .milliseconds(150))
        await updatePlaybackInfo()
    }
    
    func toggleRepeat() async {
        await executeCommand("""
            if song repeat is off then
                set song repeat to all
            else if song repeat is all then
                set song repeat to one
            else
                set song repeat to off
            end if
            """)
        try? await Task.sleep(for: .milliseconds(150))
        await updatePlaybackInfo()
    }
    
    func setVolume(_ level: Double) async {
        let clampedLevel = max(0.0, min(1.0, level))
        let volumePercentage = Int(clampedLevel * 100)
        await executeCommand("set sound volume to \(volumePercentage)")
        try? await Task.sleep(for: .milliseconds(150))
        await updatePlaybackInfo()
    }
    
    func isActive() -> Bool {
        let runningApps = NSWorkspace.shared.runningApplications
        return runningApps.contains { $0.bundleIdentifier == "com.apple.Music" }
    }

    func setFavorite(_ favorite: Bool) async {
        let (title, artist) = await MainActor.run { () -> (String, String) in
            pendingFavorite = (playbackState.title, favorite, Date().addingTimeInterval(15))
            return (playbackState.title, playbackState.artist)
        }
        // Favoriting a radio track adds it to the library. Taking the heart back from here removes
        // it again, but only for songs this heart added: songs already in the library stay.
        let trackKey = "\(title)|\(artist)"
        let removeFromLibrary = !favorite && Defaults[.heartAddedLibraryTracks][trackKey] != nil
        // Radio and streamed tracks are URL tracks: setting them works, but their state is only
        // readable on the library copy, so use that copy once it exists.
        let value = favorite ? "true" : "false"
        let script = """
        tell application \"Music\"
            try
                set t to current track
                if class of t is URL track then
                    -- A whose clause cannot reference another object's properties, copy them first
                    set trackName to name of t
                    set trackArtist to artist of t
                    set libraryCopies to (every track of library playlist 1 whose name is trackName and artist is trackArtist)
                    if (count of libraryCopies) > 0 then
                        set libraryCopy to item 1 of libraryCopies
                        set favorited of libraryCopy to \(value)
                        if \(removeFromLibrary ? "true" : "false") then delete libraryCopy
                        return "library"
                    end if
                    set favorited of t to \(value)
                    return "added"
                end if
                set favorited of t to \(value)
                return "track"
            on error
                return "error"
            end try
        end tell
        """
        let outcome = (try? await AppleScriptHelper.execute(script))?.stringValue
        if favorite && outcome == "added" {
            Defaults[.heartAddedLibraryTracks][trackKey] = Date()
        } else if !favorite && outcome == "library" {
            Defaults[.heartAddedLibraryTracks][trackKey] = nil
        }
        try? await Task.sleep(for: .milliseconds(150))
        await updatePlaybackInfo()
    }
    
    @MainActor
    func updatePlaybackInfo() async {
        guard isActive() else {
            resetToIdleState()
            return
        }
        guard !isRefreshing else {
            refreshRequested = true
            return
        }
        isRefreshing = true
        repeat {
            refreshRequested = false
            await refreshPlaybackInfo()
        } while refreshRequested && isActive()
        isRefreshing = false
    }

    @MainActor
    private func refreshPlaybackInfo() async {
        guard let descriptor = try? await fetchPlaybackInfoAsync() else { return }
        // Music quit while the script ran: its answer would bring the closed player back as playing
        guard isActive(), descriptor.numberOfItems >= 11 else { return }
        var updatedState = self.playbackState
        
        updatedState.isPlaying = descriptor.atIndex(1)?.booleanValue ?? false
        updatedState.title = descriptor.atIndex(2)?.stringValue ?? "Unknown"
        updatedState.artist = descriptor.atIndex(3)?.stringValue ?? "Unknown"
        updatedState.album = descriptor.atIndex(4)?.stringValue ?? "Unknown"
        updatedState.currentTime = descriptor.atIndex(5)?.doubleValue ?? 0
        updatedState.duration = descriptor.atIndex(6)?.doubleValue ?? 0
        updatedState.isShuffled = descriptor.atIndex(7)?.booleanValue ?? false
        let repeatModeValue = descriptor.atIndex(8)?.int32Value ?? 0
        updatedState.repeatMode = RepeatMode(rawValue: Int(repeatModeValue)) ?? .off
        let volumePercentage = descriptor.atIndex(9)?.int32Value ?? 50
        updatedState.volume = Double(volumePercentage) / 100.0
        let sameTrack = updatedState.title == self.playbackState.title
            && updatedState.artist == self.playbackState.artist
            && updatedState.album == self.playbackState.album
        let previousArtwork = self.playbackState.artwork
        let albumChanged = !updatedState.album.isEmpty && updatedState.album != self.playbackState.album
        var staleFromPreviousAlbum = false
        if let artwork = descriptor.atIndex(10)?.data, !artwork.isEmpty {
            if let corrected = correctedArtwork, corrected.title == updatedState.title,
               corrected.album == updatedState.album, corrected.wrong == artwork {
                updatedState.artwork = corrected.right
            } else if !sameTrack && albumChanged && artwork == previousArtwork {
                // AppleScript returned the previous album's bytes right after a skip: avoid flashing the wrong cover.
                // Check MediaRemote and the in-memory catalog cache immediately; otherwise defer to fast retry.
                staleFromPreviousAlbum = true
                if let instantMR = await Self.fetchArtworkFromMediaRemote(title: updatedState.title, album: updatedState.album),
                   !Self.looksAlike(artwork, instantMR) {
                    self.correctedArtwork = (updatedState.title, updatedState.album, artwork, instantMR)
                    updatedState.artwork = instantMR
                    staleFromPreviousAlbum = false
                } else if let instantCached = await AppleMusicWebCatalog.shared.cachedArtworkData(
                    title: updatedState.title,
                    artist: updatedState.artist,
                    album: updatedState.album
                ), !Self.looksAlike(artwork, instantCached) {
                    self.correctedArtwork = (updatedState.title, updatedState.album, artwork, instantCached)
                    updatedState.artwork = instantCached
                    staleFromPreviousAlbum = false
                } else {
                    updatedState.artwork = nil
                }
            } else {
                updatedState.artwork = artwork
            }
        } else if !sameTrack {
            // Streamed Apple Music catalog tracks frequently return 0 artworks via AppleScript even though
            // MediaRemote already holds the full cover in memory: query MediaRemote + catalog cache right away.
            if let instantMR = await Self.fetchArtworkFromMediaRemote(title: updatedState.title, album: updatedState.album),
               !(albumChanged && previousArtwork != nil && Self.looksAlike(previousArtwork!, instantMR)) {
                updatedState.artwork = instantMR
            } else if let instantCached = await AppleMusicWebCatalog.shared.cachedArtworkData(
                title: updatedState.title,
                artist: updatedState.artist,
                album: updatedState.album
            ), !(albumChanged && previousArtwork != nil && Self.looksAlike(previousArtwork!, instantCached)) {
                updatedState.artwork = instantCached
            } else {
                updatedState.artwork = nil
                staleFromPreviousAlbum = albumChanged && previousArtwork != nil
            }
        }
        var lovedState = descriptor.atIndex(11)?.booleanValue ?? false
        if let pending = pendingFavorite {
            if pending.title == updatedState.title, Date() < pending.until, lovedState != pending.value {
                lovedState = pending.value
            } else {
                pendingFavorite = nil
            }
        }
        updatedState.isFavorite = lovedState
        updatedState.lastUpdated = Date()
        let needsPositionResync = updatedState.title != self.playbackState.title
            || updatedState.artist != self.playbackState.artist
            || (updatedState.isPlaying && !self.playbackState.isPlaying)
        let newMusicArtwork = updatedState.artwork != nil
            && (!sameTrack || updatedState.artwork != self.playbackState.artwork)
            && updatedState.artwork != correctedArtwork?.right
        self.playbackState = updatedState
        if newMusicArtwork {
            scheduleArtworkCheck(staleFromPreviousAlbum: staleFromPreviousAlbum)
        }

        if needsPositionResync {
            schedulePositionResync()
        }
        if updatedState.artwork == nil {
            if !sameTrack || artworkRetryTask == nil {
                scheduleArtworkRetry(avoidingStale: staleFromPreviousAlbum ? previousArtwork : nil)
            }
        } else {
            artworkRetryTask?.cancel()
            artworkRetryTask = nil
        }
    }

    // Streamed tracks are announced before Music has downloaded their cover, and nothing is sent once
    // it arrives. Ask again for a while until the artwork shows up. For some catalog tracks AppleScript
    // never exposes any artwork at all, while MediaRemote does have it, so ask both.
    @MainActor
    private func scheduleArtworkRetry(avoidingStale staleArtwork: Data? = nil) {
        artworkRetryTask?.cancel()
        let title = playbackState.title
        let artist = playbackState.artist
        let album = playbackState.album

        artworkRetryTask = Task { [weak self] in
            var triedCatalog = false
            let delays: [Double] = staleArtwork != nil
                ? [0.08, 0.25, 0.55, 1.0, 1.8, 3.0, 5.0]
                : [0.18, 0.45, 0.85, 1.4, 2.0, 3.0, 5.0, 8.0]
            for (attempt, delay) in delays.enumerated() {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, let self else { return }
                guard self.playbackState.title == title, self.playbackState.artist == artist,
                      self.playbackState.artwork == nil else { return }
                guard self.isActive() else { continue }

                var artwork = await self.fetchArtworkFromMusic(title: title)
                if let staleArtwork, let candidate = artwork, Self.looksAlike(staleArtwork, candidate) {
                    artwork = nil
                }
                let fromMusic = artwork != nil
                if artwork == nil {
                    if let mr = await Self.fetchArtworkFromMediaRemote(title: title, album: album) {
                        if let staleArtwork, Self.looksAlike(staleArtwork, mr) {
                            // MediaRemote hasn't updated past the previous track's cover yet
                        } else {
                            artwork = mr
                        }
                    }
                }
                if artwork == nil, !triedCatalog {
                    triedCatalog = true
                    artwork = await AppleMusicWebCatalog.shared.artworkData(title: title, artist: artist, album: album)
                }
                guard let artwork else { continue }
                guard !Task.isCancelled, self.playbackState.title == title,
                      self.playbackState.artwork == nil else { return }

                if let staleArtwork, !fromMusic {
                    self.correctedArtwork = (title, album, staleArtwork, artwork)
                }
                var updated = self.playbackState
                updated.artwork = artwork
                self.playbackState = updated
                self.artworkRetryTask = nil
                if fromMusic {
                    self.scheduleArtworkCheck(staleFromPreviousAlbum: false)
                }
                return
            }
            if !Task.isCancelled { self?.artworkRetryTask = nil }
        }
    }

    // Cross-checks the cover Music gave against MediaRemote (and falls back to the Apple Music catalog when
    // MediaRemote is owned by another app such as Safari/Netflix). They differ in size/format, so they are
    // compared as tiny thumbnails.
    @MainActor
    private func scheduleArtworkCheck(staleFromPreviousAlbum: Bool = false) {
        artworkCheckTask?.cancel()
        let title = playbackState.title
        let artist = playbackState.artist
        let album = playbackState.album

        artworkCheckTask = Task { [weak self] in
            var triedCatalog = false
            let delays: [Double] = staleFromPreviousAlbum
                ? [0.25, 0.5, 0.9, 1.5, 2.5, 4.0]
                : [0.4, 0.6, 1.0, 1.5, 2.0, 3.0, 5.0]
            for (attempt, delay) in delays.enumerated() {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, let self else { return }
                guard self.playbackState.title == title, self.playbackState.album == album,
                      let shown = self.playbackState.artwork else { return }
                guard self.isActive() else { continue }

                var reference = await Self.fetchArtworkFromMediaRemote(title: title, album: album)
                // If AppleScript handed us the previous album's cover, Music may finish downloading
                // the real one a second later — re-check AppleScript too.
                if reference == nil, staleFromPreviousAlbum,
                   let fresh = await self.fetchArtworkFromMusic(title: title),
                   fresh != shown {
                    reference = fresh
                }
                // If MediaRemote is occupied by another app (e.g. Safari/Netflix), cross-check via
                // the Apple Music catalog so a stale cover is still detected and replaced.
                if reference == nil, !triedCatalog, (staleFromPreviousAlbum || attempt >= 1) {
                    triedCatalog = true
                    reference = await AppleMusicWebCatalog.shared.artworkData(title: title, artist: artist, album: album)
                }
                guard let reference else { continue }

                let alike = await Task.detached(priority: .utility) {
                    Self.looksAlike(shown, reference)
                }.value
                guard !Task.isCancelled, self.playbackState.title == title,
                      self.playbackState.album == album, self.playbackState.artwork == shown else { return }
                if !alike {
                    self.correctedArtwork = (title, album, shown, reference)
                    var updated = self.playbackState
                    updated.artwork = reference
                    self.playbackState = updated
                }
                self.artworkCheckTask = nil
                return
            }
            if !Task.isCancelled { self?.artworkCheckTask = nil }
        }
    }

    private nonisolated static func looksAlike(_ first: Data, _ second: Data) -> Bool {
        guard let a = thumbnailPixels(first), let b = thumbnailPixels(second) else { return true }
        let total = zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        return Double(total) / Double(a.count) < 14
    }

    private nonisolated static func thumbnailPixels(_ data: Data) -> [UInt8]? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceThumbnailMaxPixelSize: 64] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
        else { return nil }
        let side = 12
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side,
                                          bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? pixels : nil
    }

    private func fetchArtworkFromMusic(title: String) async -> Data? {
        guard let descriptor = try? await AppleScriptHelper.execute("""
                tell application "Music"
                    if it is running then
                        try
                            return {name of current track, data of artwork 1 of current track}
                        on error
                            return {"", ""}
                        end try
                    end if
                    return {"", ""}
                end tell
                """),
              descriptor.numberOfItems >= 2,
              descriptor.atIndex(1)?.stringValue == title,
              let artwork = descriptor.atIndex(2)?.data, !artwork.isEmpty
        else { return nil }
        return artwork
    }

    private static func fetchArtworkFromMediaRemote(title: String, album: String? = nil) async -> Data? {
        guard let payload = await NowPlayingController.fetchCurrentPayload(),
              payload.title == title,
              album == nil || payload.album == nil || payload.album == album,
              (payload.parentApplicationBundleIdentifier ?? payload.bundleIdentifier) == "com.apple.Music",
              let artworkString = payload.artworkData,
              let artwork = Data(base64Encoded: artworkString.trimmingCharacters(in: .whitespacesAndNewlines)),
              !artwork.isEmpty
        else { return nil }
        return artwork
    }

    // Music announces a track as playing while it is still buffering, and sends nothing when the
    // audio really starts. Poll the player position for a few seconds and realign when it drifts.
    @MainActor
    private func schedulePositionResync() {
        positionResyncTask?.cancel()
        let title = playbackState.title

        positionResyncTask = Task { [weak self] in
            for delay in [0.6, 0.8, 1.0, 1.5, 2.0, 3.0, 4.0] {
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, let self, self.playbackState.title == title else { return }
                guard self.playbackState.isPlaying, self.isActive(),
                      let descriptor = try? await AppleScriptHelper.execute("""
                        tell application "Music"
                            if it is running then return player position
                        end tell
                        """),
                      descriptor.descriptorType != typeNull
                else { continue }
                guard !Task.isCancelled, self.playbackState.title == title else { return }

                let actual = descriptor.doubleValue
                let state = self.playbackState
                let expected = state.currentTime
                    + state.playbackRate * Date().timeIntervalSince(state.lastUpdated)
                if abs(expected - actual) > 0.3 {
                    var corrected = state
                    corrected.currentTime = actual
                    corrected.lastUpdated = Date()
                    self.playbackState = corrected
                }
            }
        }
    }
    
    // MARK: - Private Methods
    
    private func executeCommand(_ command: String) async {
        let script = "tell application \"Music\" to \(command)"
        try? await AppleScriptHelper.executeVoid(script)
    }
    
    private func fetchPlaybackInfoAsync() async throws -> NSAppleEventDescriptor? {
        let script = """
        tell application "Music"
            if it is running then
                try
                    set playerState to player state is playing
                    set currentTrackName to name of current track
                    set currentTrackArtist to artist of current track
                    set currentTrackAlbum to album of current track
                    set trackPosition to player position
                    set trackDuration to duration of current track
                    set shuffleState to shuffle enabled
                    set repeatState to song repeat
                    if repeatState is off then
                        set repeatValue to 1
                    else if repeatState is one then
                        set repeatValue to 2
                    else if repeatState is all then
                        set repeatValue to 3
                    end if

                    try
                        set artData to data of artwork 1 of current track
                    on error
                        set artData to ""
                    end try
                    
                    set currentVolume to sound volume
                    set favoriteState to favorited of current track
                    -- Radio and streamed tracks always answer false: their state lives on the library copy
                    if class of current track is URL track then
                        try
                            set libraryCopies to (every track of library playlist 1 whose name is currentTrackName and artist is currentTrackArtist)
                            if (count of libraryCopies) > 0 then set favoriteState to favorited of item 1 of libraryCopies
                        end try
                    end if
                    return {playerState, currentTrackName, currentTrackArtist, currentTrackAlbum, trackPosition, trackDuration, shuffleState, repeatValue, currentVolume, artData, favoriteState}
                on error
                    return {false, "Not Playing", "Unknown", "Unknown", 0, 0, false, 0, 50, "", false}
                end try
            end if
            return {false, "Not Playing", "Unknown", "Unknown", 0, 0, false, 0, 50, "", false}
        end tell
        """
        
        return try await AppleScriptHelper.execute(script)
    }
    
}
