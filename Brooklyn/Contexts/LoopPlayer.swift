//
//  LoopPlayer.swift
//  Brooklyn
//
//  Created by Pedro Carrasco on 23/02/2019.
//  Copyright © 2019 Pedro Carrasco. All rights reserved.
//

import AVFoundation

// MARK: - LoopPlayer
final class LoopPlayer: AVQueuePlayer {

    // MARK: Private Properties
    // Every LoopPlayer in the process hears every item's end-of-play notification (one
    // player per display, plus the one in Preferences), so each player keeps the items it
    // queued itself and re-queues only those. Re-queuing other players' items made every
    // queue grow without limit. Only used on the main thread.
    private var ownItems = [ObjectIdentifier: AVPlayerItem]()

    // MARK: Lifecycle
    init(items: [Animation], numberOfLoops: Int, shouldRandomize: Bool) {
        let items = (shouldRandomize ? items.shuffled() : items)
            .reduce(into: [AVPlayerItem]()) {
                guard let item = AVPlayerItem(video: $1, extension: .mp4, for: LoopPlayer.self) else { return }
                $0.append(contentsOf: Array(copy: item, count: numberOfLoops))
            }
            .prepareForQueue()
        
        super.init(items: items)
        own(items)
        observe()
    }
    
    override init() {
        super.init()
    }
    
    
    deinit {
        unobserve()
    }
}

// MARK: - Actions
extension LoopPlayer {
    
    func play(_ animation: Animation) {
        guard let item = AVPlayerItem(video: animation, extension: .mp4, for: LoopPlayer.self) else { return }
        actionAtItemEnd = .none
        removeAllItems()
        ownItems.removeAll()
        let queue = [item].prepareForQueue()
        own(queue)
        queue.forEach {
            insert($0, after: items().last)
        }
        actionAtItemEnd = .advance
    }
}

// MARK: - Observers
private extension LoopPlayer {
    
    func observe() {
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(playerItemDidFinish(_:)),
                                               name: NSNotification.Name.AVPlayerItemDidPlayToEndTime,
                                               object: nil)
    }
    
    func unobserve() {
        NotificationCenter.default.removeObserver(self,
                                                  name: NSNotification.Name.AVPlayerItemDidPlayToEndTime,
                                                  object: nil)
    }
    
    @objc
    func playerItemDidFinish(_ notification: Notification) {
        guard let item = notification.object as? AVPlayerItem else { return }
        // AVFoundation may post this on any thread; the queue is only changed on the main one.
        DispatchQueue.main.async { [weak self] in
            self?.requeue(item)
        }
    }

    // Queues a copy of a finished item after the others, so the selection keeps looping.
    func requeue(_ item: AVPlayerItem) {
        guard ownItems.removeValue(forKey: ObjectIdentifier(item)) != nil,
              let copy = item.copy() as? AVPlayerItem else { return }
        own([copy])
        insert(copy, after: items().last)
    }

    func own(_ items: [AVPlayerItem]) {
        items.forEach { ownItems[ObjectIdentifier($0)] = $0 }
    }
}

// MARK: - AVPlayerItems' Utils
fileprivate extension Array where Element: AVPlayerItem {
    
    func prepareForQueue() -> [AVPlayerItem] {
        if count == 1, let itemCopy = first?.copy() as? AVPlayerItem {
            return self + [itemCopy]
        }
        
        return self
    }
    
    init(copy item: Element, count: Int) {
        let elements = [Int](0...count).compactMap { _ in return item.copy() as? Element }
        self.init(elements)
    }
}
