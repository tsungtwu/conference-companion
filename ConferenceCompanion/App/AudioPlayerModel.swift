import Foundation
import AVFoundation
import Observation

/// Lightweight AVPlayer wrapper for the Review screen's scrubber + transcript sync.
@MainActor
@Observable
final class AudioPlayerModel {
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var isPlaying = false
    var rate: Float = 1.0 { didSet { if isPlaying { player?.rate = rate } } }

    private var player: AVPlayer?
    private var timeObserver: Any?

    func load(url: URL) {
        unload()
        let item = AVPlayerItem(url: url)
        let p = AVPlayer(playerItem: item)
        player = p
        if let secs = item.asset.duration.seconds as Double?, secs.isFinite { duration = secs }
        Task {
            let d = (try? await item.asset.load(.duration))?.seconds ?? 0
            if d.isFinite, d > 0 { duration = d }
        }
        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = p.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] t in
            Task { @MainActor in
                guard let self else { return }
                self.currentTime = t.seconds
                if let item = self.player?.currentItem,
                   item.duration.seconds.isFinite { self.duration = item.duration.seconds }
            }
        }
    }

    func playPause() {
        guard let player else { return }
        if isPlaying { player.pause() } else { player.play(); player.rate = rate }
        isPlaying.toggle()
    }

    func seek(to time: TimeInterval) {
        player?.seek(to: CMTime(seconds: max(0, time), preferredTimescale: 600),
                     toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = time
    }

    func unload() {
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        timeObserver = nil
        player?.pause()
        player = nil
        isPlaying = false
        currentTime = 0
        duration = 0
    }
}
