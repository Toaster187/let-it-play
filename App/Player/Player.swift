import AVFoundation
import Foundation
import InnerTube
import MediaPlayer
import SwiftUI
import UIKit
import os

/// Playback engine and queue. The Convx counterpart is the Media3 `MusicService`;
/// on iOS the equivalent is an `AVPlayer` plus the now-playing/remote-command
/// centres, which is what makes lock screen, Control Centre, CarPlay-style
/// hardware buttons and the iPad keyboard media keys all work.
@MainActor
@Observable
final class Player {
    enum RepeatMode: String, CaseIterable {
        case off, all, one

        var symbol: String {
            switch self {
            case .off, .all: "repeat"
            case .one: "repeat.1"
            }
        }
    }

    // MARK: - Observable state

    private(set) var queue: [SongItem] = []
    private(set) var currentIndex = 0
    private(set) var isPlaying = false
    private(set) var isLoading = false
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = 0
    private(set) var errorMessage: String?

    var repeatMode: RepeatMode = .off
    private(set) var isShuffled = false
    /// Level the artwork's dominant colour, used to tint the Now Playing
    /// background the way Convx pulls colours from the current artwork.
    private(set) var artworkAccent: Color?

    var current: SongItem? {
        queue.indices.contains(currentIndex) ? queue[currentIndex] : nil
    }

    var hasNext: Bool { currentIndex + 1 < queue.count || repeatMode == .all }
    var progress: Double { duration > 0 ? currentTime / duration : 0 }

    // MARK: - Private

    private let avPlayer = AVPlayer()
    private let log = Logger(subsystem: "app.letitplay", category: "player")
    private var timeObserver: Any?
    // Kept for the lifetime of the app; the player is created once at launch.
    private var endObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var unshuffledQueue: [SongItem] = []
    private var playlistId: String?
    /// Endpoint used to keep an endless radio going once the queue runs dry.
    private var radioContinuation: String?
    private var radioEndpoint: WatchEndpoint?
    private var loadTask: Task<Void, Never>?

    init() {
        configureAudioSession()
        configureRemoteCommands()
        observePlayer()
    }

    // MARK: - Public API

    func play(_ song: SongItem, in songs: [SongItem] = [], playlistId: String? = nil) {
        let list = songs.isEmpty ? [song] : songs
        let index = list.firstIndex { $0.id == song.id } ?? 0
        setQueue(list, startingAt: index, playlistId: playlistId)
    }

    func setQueue(_ songs: [SongItem], startingAt index: Int, playlistId: String? = nil) {
        guard !songs.isEmpty else { return }
        unshuffledQueue = songs
        queue = songs
        currentIndex = min(max(index, 0), songs.count - 1)
        self.playlistId = playlistId
        radioContinuation = nil
        radioEndpoint = current?.endpoint
        if isShuffled { applyShuffle(keepingCurrent: true) }
        loadCurrent(autoPlay: true)
    }

    /// Starts an endless mix around a track — YT Music's "radio", which is
    /// what a plain tap on most shelf items does.
    func startRadio(endpoint: WatchEndpoint) {
        isLoading = true
        loadTask?.cancel()
        loadTask = Task {
            do {
                let result = try await YouTube.shared.next(endpoint: endpoint)
                guard !Task.isCancelled, !result.items.isEmpty else {
                    isLoading = false
                    return
                }
                unshuffledQueue = result.items
                queue = result.items
                currentIndex = result.currentIndex ?? 0
                playlistId = result.playlistId
                radioContinuation = result.continuation
                radioEndpoint = result.endpoint ?? endpoint
                loadCurrent(autoPlay: true)
            } catch {
                isLoading = false
                errorMessage = error.localizedDescription
                log.error("startRadio failed: \(error.localizedDescription)")
            }
        }
    }

    func togglePlayPause() {
        isPlaying ? pause() : resume()
    }

    func resume() {
        guard current != nil else { return }
        if avPlayer.currentItem == nil {
            loadCurrent(autoPlay: true)
            return
        }
        avPlayer.play()
        isPlaying = true
        updateNowPlayingPlaybackState()
    }

    func pause() {
        avPlayer.pause()
        isPlaying = false
        updateNowPlayingPlaybackState()
    }

    func next(userInitiated: Bool = true) {
        if repeatMode == .one, !userInitiated {
            seek(to: 0)
            avPlayer.play()
            return
        }
        if currentIndex + 1 < queue.count {
            currentIndex += 1
            loadCurrent(autoPlay: true)
        } else if repeatMode == .all, !queue.isEmpty {
            currentIndex = 0
            loadCurrent(autoPlay: true)
        } else {
            extendRadioThenAdvance()
        }
    }

    func previous() {
        // Below three seconds, "previous" means the previous track; after
        // that it restarts the current one, like every other music player.
        if currentTime > 3 || currentIndex == 0 {
            seek(to: 0)
            return
        }
        currentIndex -= 1
        loadCurrent(autoPlay: true)
    }

    func play(at index: Int) {
        guard queue.indices.contains(index) else { return }
        currentIndex = index
        loadCurrent(autoPlay: true)
    }

    func remove(at offsets: IndexSet) {
        let currentId = current?.id
        queue.remove(atOffsets: offsets)
        unshuffledQueue.removeAll { song in !queue.contains { $0.id == song.id } }
        if let currentId, let index = queue.firstIndex(where: { $0.id == currentId }) {
            currentIndex = index
        } else if queue.isEmpty {
            stop()
        } else {
            currentIndex = min(currentIndex, queue.count - 1)
            loadCurrent(autoPlay: isPlaying)
        }
    }

    func move(from offsets: IndexSet, to destination: Int) {
        let currentId = current?.id
        queue.move(fromOffsets: offsets, toOffset: destination)
        if let currentId, let index = queue.firstIndex(where: { $0.id == currentId }) {
            currentIndex = index
        }
    }

    func addToQueue(_ songs: [SongItem], playNext: Bool = false) {
        guard !songs.isEmpty else { return }
        if queue.isEmpty {
            setQueue(songs, startingAt: 0)
            return
        }
        let insertionIndex = playNext ? currentIndex + 1 : queue.count
        queue.insert(contentsOf: songs, at: min(insertionIndex, queue.count))
        unshuffledQueue = queue
    }

    func seek(to seconds: Double) {
        let time = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        avPlayer.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = seconds
        updateNowPlayingPlaybackState()
    }

    func toggleShuffle() {
        isShuffled.toggle()
        if isShuffled {
            applyShuffle(keepingCurrent: true)
        } else {
            let currentId = current?.id
            queue = unshuffledQueue
            currentIndex = currentId.flatMap { id in queue.firstIndex { $0.id == id } } ?? 0
        }
    }

    func cycleRepeatMode() {
        repeatMode = switch repeatMode {
        case .off: .all
        case .all: .one
        case .one: .off
        }
    }

    func stop() {
        loadTask?.cancel()
        avPlayer.replaceCurrentItem(with: nil)
        queue = []
        unshuffledQueue = []
        currentIndex = 0
        isPlaying = false
        currentTime = 0
        duration = 0
        artworkAccent = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: - Loading

    private func loadCurrent(autoPlay: Bool) {
        guard let song = current else { return }
        loadTask?.cancel()
        errorMessage = nil
        isLoading = true
        currentTime = 0
        duration = Double(song.duration ?? 0)
        updateNowPlayingInfo()

        loadTask = Task {
            do {
                let stream = try await YouTube.shared.playbackStream(
                    videoId: song.id,
                    playlistId: playlistId
                )
                guard !Task.isCancelled, current?.id == song.id else { return }

                // googlevideo checks the User-Agent against the client that
                // was issued the URL, so the player has to send the same one.
                let asset = AVURLAsset(
                    url: stream.url,
                    options: [
                        "AVURLAssetHTTPHeaderFieldsKey": ["User-Agent": stream.userAgent],
                    ]
                )
                let item = AVPlayerItem(asset: asset)
                observeItem(item)
                avPlayer.replaceCurrentItem(with: item)
                applyLoudnessNormalisation(stream.loudnessDb)
                if let streamDuration = stream.duration, streamDuration > 0 {
                    duration = Double(streamDuration)
                }
                isLoading = false
                if autoPlay {
                    avPlayer.play()
                    isPlaying = true
                }
                updateNowPlayingInfo()
                await YouTube.shared.registerPlayback(stream: stream, playlistId: playlistId)
                await loadArtworkAccent(for: song)
                await prefetchNextStream()
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                isLoading = false
                errorMessage = error.localizedDescription
                log.error("Loading \(song.id) failed: \(error.localizedDescription)")
                // One dead track should not end the listening session.
                if hasNext { next(userInitiated: false) }
            }
        }
    }

    /// Resolving the next track's URL while the current one plays removes the
    /// gap at track changes — the resolved stream is cached inside `YouTube`.
    private func prefetchNextStream() async {
        guard queue.indices.contains(currentIndex + 1) else { return }
        let nextSong = queue[currentIndex + 1]
        _ = try? await YouTube.shared.playbackStream(videoId: nextSong.id, playlistId: playlistId)
    }

    private func extendRadioThenAdvance() {
        guard let endpoint = radioEndpoint else {
            pause()
            return
        }
        isLoading = true
        loadTask = Task {
            defer { isLoading = false }
            guard let result = try? await YouTube.shared.next(
                endpoint: endpoint,
                continuation: radioContinuation
            ) else {
                pause()
                return
            }
            let known = Set(queue.map(\.id))
            let fresh = result.items.filter { !known.contains($0.id) }
            radioContinuation = result.continuation
            guard !fresh.isEmpty else {
                pause()
                return
            }
            queue.append(contentsOf: fresh)
            unshuffledQueue = queue
            currentIndex += 1
            loadCurrent(autoPlay: true)
        }
    }

    private func applyShuffle(keepingCurrent: Bool) {
        guard !queue.isEmpty else { return }
        let currentSong = keepingCurrent ? current : nil
        var shuffled = queue.shuffled()
        if let currentSong, let index = shuffled.firstIndex(where: { $0.id == currentSong.id }) {
            shuffled.swapAt(0, index)
            currentIndex = 0
        }
        queue = shuffled
    }

    /// YouTube reports each track's loudness so clients can level playback.
    /// Without this, a quiet album track is followed by a much louder single.
    private func applyLoudnessNormalisation(_ loudnessDb: Double?) {
        guard let loudnessDb else {
            avPlayer.volume = 1
            return
        }
        avPlayer.volume = Float(min(1, pow(10, -loudnessDb / 20)))
    }

    // MARK: - Observation

    private func observePlayer() {
        timeObserver = avPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                currentTime = time.seconds
                if let itemDuration = avPlayer.currentItem?.duration.seconds,
                   itemDuration.isFinite, itemDuration > 0 {
                    duration = itemDuration
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.next(userInitiated: false)
            }
        }
    }

    private func observeItem(_ item: AVPlayerItem) {
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                let message = item.error?.localizedDescription ?? "Wiedergabe fehlgeschlagen."
                log.error("Item failed: \(message)")
                errorMessage = message
                if hasNext { next(userInitiated: false) }
            }
        }
    }

    // MARK: - System integration

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            // `.playback` is what keeps audio running when the app is
            // backgrounded or the iPad is locked, and mixes correctly with
            // Stage Manager / Split View.
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            log.error("Audio session setup failed: \(error.localizedDescription)")
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            MainActor.assumeIsolated { self?.seek(to: event.positionTime) }
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        guard let song = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artistsText,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        if let album = song.album?.name {
            info[MPMediaItemPropertyAlbumTitle] = album
        }
        if duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        Task { await loadNowPlayingArtwork(for: song) }
    }

    private func updateNowPlayingPlaybackState() {
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func loadNowPlayingArtwork(for song: SongItem) async {
        guard let url = ImageURL.resized(song.thumbnail, size: 544),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data),
              current?.id == song.id
        else { return }
        let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPMediaItemPropertyArtwork] = artwork
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func loadArtworkAccent(for song: SongItem) async {
        guard let url = ImageURL.resized(song.thumbnail, size: 120),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data),
              current?.id == song.id,
              let averaged = image.averageColor
        else { return }
        artworkAccent = Color(uiColor: averaged)
    }
}

extension UIImage {
    /// Average colour of the artwork, used to tint the Now Playing background.
    /// CIAreaAverage does this on the GPU in one pass, so it is cheap enough to
    /// run on every track change.
    var averageColor: UIColor? {
        guard let inputImage = CIImage(image: self) else { return nil }
        let extent = CIVector(
            x: inputImage.extent.origin.x,
            y: inputImage.extent.origin.y,
            z: inputImage.extent.size.width,
            w: inputImage.extent.size.height
        )
        guard let filter = CIFilter(
            name: "CIAreaAverage",
            parameters: [kCIInputImageKey: inputImage, kCIInputExtentKey: extent]
        ), let output = filter.outputImage else { return nil }

        var bitmap = [UInt8](repeating: 0, count: 4)
        let context = CIContext(options: [.workingColorSpace: NSNull()])
        context.render(
            output,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: nil
        )
        return UIColor(
            red: CGFloat(bitmap[0]) / 255,
            green: CGFloat(bitmap[1]) / 255,
            blue: CGFloat(bitmap[2]) / 255,
            alpha: 1
        )
    }
}
