//
//  LoopPlayer.swift
//  Brooklyn
//
//  Created by Pedro Carrasco on 23/02/2019.
//  Copyright © 2019 Pedro Carrasco. All rights reserved.
//

import AVFoundation

// MARK: - LoopPlayer
// Plays a playlist over and over. The playlist lists every play in order, each animation as
// many times as it repeats, and only the next few plays are queued at a time. So the order
// and the repeats always come from the playlist: a clip that fails or is skipped can't
// change what plays the next time round, as re-queuing each clip when it finished could.
final class LoopPlayer: AVQueuePlayer {

    // MARK: Constant
    private enum Constant {
        // The clip on screen and the next two, so AVFoundation can join them without a gap.
        static let queuedItems = 3
        // A clip that becomes current further in than this started early; it is started over.
        static let lateStart = 0.1
    }

    // MARK: Private Properties
    private var playlist = [Animation]()
    private var nextIndex = 0
    private var currentItemObservation: NSKeyValueObservation?

    // MARK: Lifecycle
    init(items: [Animation], numberOfLoops: Int, shouldRandomize: Bool) {
        super.init()
        playlist = (shouldRandomize ? items.shuffled() : items).flatMap {
            Array(repeating: $0, count: max(numberOfLoops, 0) + 1)
        }
        fillQueue()
        observeCurrentItem()
    }

    override init() {
        super.init()
    }
}

// MARK: - Actions
extension LoopPlayer {

    // Loops a single animation (the preview in Preferences).
    func play(_ animation: Animation) {
        playlist = [animation]
        nextIndex = 0
        removeAllItems()
        fillQueue()
    }
}

// MARK: - Queue
private extension LoopPlayer {

    // Tops the queue up from the playlist, going back to its start after the last play.
    func fillQueue() {
        var misses = 0
        while items().count < Constant.queuedItems, !playlist.isEmpty, misses < playlist.count {
            let animation = playlist[nextIndex]
            nextIndex = (nextIndex + 1) % playlist.count
            guard let item = AVPlayerItem(video: animation, extension: .mp4, for: LoopPlayer.self),
                  canInsert(item, after: items().last) else {
                misses += 1
                continue
            }
            insert(item, after: items().last)
        }
    }

    // The current item changes whenever a clip ends, fails or is removed.
    func observeCurrentItem() {
        currentItemObservation = observe(\.currentItem, options: []) { [weak self] _, _ in
            DispatchQueue.main.async { self?.currentItemDidChange() }
        }
    }

    func currentItemDidChange() {
        // CoreMedia sometimes hands over a clip whose clock started while it was being
        // prepared, so only its last moments show: kaleidoscope and cuphead2 every time, and
        // the first clip after the screen saver was paused. Such a clip is started over.
        if let item = currentItem, item.currentTime().seconds > Constant.lateStart {
            item.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero, completionHandler: nil)
        }
        fillQueue()
    }
}
