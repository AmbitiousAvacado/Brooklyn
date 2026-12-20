//
//  PreferencesWindowController.swift
//  BrooklynApplication
//
//  Created by Pedro Carrasco on 19/02/2019.
//  Copyright © 2019 Pedro Carrasco. All rights reserved.
//

import Cocoa
import AVKit

// MARK: - PreferencesWindowController
final class PreferencesWindowController: NSWindowController, NSWindowDelegate {
    
    // MARK: Constant
    private enum Constant {
        static let intercellSpacing = NSSize(width: 0, height: 8)
        static let spacebarKeyCode = 0x31
        // The list's first row is Select All; the animations follow it.
        static let selectAllRow = 0
    }
    
    // MARK: Outlets
    @IBOutlet private weak var animationsTableView: NSTableView!
    @IBOutlet private weak var animationPlayerView: AVPlayerView!
    @IBOutlet private weak var previewLabel: NSTextField!
    @IBOutlet private weak var randomOrderCheckBox: NSButton!
    @IBOutlet private weak var numberOfLoopsPopUp: NSPopUpButton!
    @IBOutlet private weak var currentVersionButton: NSButton!
    
    // MARK: Private Properties
    private let manager = BrooklynManager(mode: .preferences)
}

// MARK: - Lifecycle
extension PreferencesWindowController {
    
    override func windowDidLoad() {
        super.windowDidLoad()
        configure()
    }
    
    override func keyUp(with event: NSEvent) {
        if event.keyCode == Constant.spacebarKeyCode, !event.isARepeat {
            guard !animationsTableView.selectedRowIndexes.isEmpty else { return }
            animationsTableView.selectedRowIndexes.forEach {
                guard $0 >= 0 else { return }
                let selectedCell = animationsTableView.view(atColumn: 0, row: $0, makeIfNecessary: false)
                (selectedCell as? AnimationCellView)?.spacebarAction()
            }
        }
    }
}

// MARK: - Configuration
private extension PreferencesWindowController {
    
    func configure() {
        setupTableView()
        setupPlayer()
        setupLabels()
        setupButtons()
    }
    
    func setupTableView() {
        animationsTableView.dataSource = self
        animationsTableView.delegate = self
        animationsTableView.intercellSpacing = Constant.intercellSpacing
        animationsTableView.allowsMultipleSelection = true
    }
    
    func setupPlayer() {
        animationPlayerView.player = manager.player
        animationPlayerView.player?.play()
    }
    
    func setupLabels() {
        previewLabel.stringValue = manager.selectedAnimations.first?.name ?? ""
        
    }
    
    func setupButtons() {
        numberOfLoopsPopUp.selectItem(at: manager.numberOfLoops)
        randomOrderCheckBox.state = manager.hasRandomOrder ? .on : .off
        currentVersionButton.attributedTitle = NSAttributedString(string: "\(Localizations.Preferences.version) \(manager.currentVersion)")
    }
}

// MARK: - NSTableViewDataSource
extension PreferencesWindowController: NSTableViewDataSource {
    
    func numberOfRows(in tableView: NSTableView) -> Int {
        return manager.availableAnimations.count + 1
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        if row == Constant.selectAllRow {
            let cell = tableView.dequeueCell(for: self, as: AnimationCellView.self)
            cell.configure(with: Localizations.Preferences.selectAll, state: selectAllState, isSelectAll: true)
            cell.onToogle = { [weak self] in self?.toggleSelectAll() }
            return cell
        }
        guard let item = animation(at: row) else { return nil }
        let cell = tableView.dequeueCell(for: self, as: AnimationCellView.self)
        cell.configure(with: item.name, state: manager.selectedAnimations.contains(item) ? .on : .off)
        cell.onToogle = { [weak self] in
            self?.manager.toogle(item)
            self?.refreshCheckBoxes()
        }
        return cell
    }
}

// MARK: - NSTableViewDelegate
extension PreferencesWindowController: NSTableViewDelegate {

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        return row != Constant.selectAllRow
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let selectedAnimation = animation(at: animationsTableView.selectedRow) else { return }
        previewLabel.stringValue = selectedAnimation.name
        manager.player.play(selectedAnimation)
    }
}

// MARK: - Select All
private extension PreferencesWindowController {

    func animation(at row: Int) -> Animation? {
        return manager.availableAnimations[safe: row - 1]
    }

    // Ticked when every animation is selected, a dash when only some are.
    var selectAllState: NSControl.StateValue {
        let selected = Set(manager.selectedAnimations)
        if selected.isEmpty { return .off }
        return selected.isSuperset(of: manager.availableAnimations) ? .on : .mixed
    }

    // Selects every animation, or none when every one is already selected.
    func toggleSelectAll() {
        manager.selectAll(selectAllState != .on)
        refreshCheckBoxes()
    }

    // Updates the checkboxes on screen; rows scrolled into view later read the selection.
    func refreshCheckBoxes() {
        animationsTableView.enumerateAvailableRowViews { rowView, row in
            guard let cell = rowView.view(atColumn: 0) as? AnimationCellView else { return }
            if row == Constant.selectAllRow {
                cell.state = selectAllState
            } else if let item = animation(at: row) {
                cell.state = manager.selectedAnimations.contains(item) ? .on : .off
            }
        }
    }
}

// MARK: - Actions
private extension PreferencesWindowController {
    
    @IBAction func numberOfLoopsAction(_ sender: NSPopUpButtonCell) {
        manager.setNumberOfLoops(to: numberOfLoopsPopUp.indexOfSelectedItem)
    }
    
    @IBAction func randomOrderAction(_ sender: NSButton) {
        manager.toogleHasRandomOrder()
    }
    
    @IBAction func helpAction(_ sender: NSButton) {
        URLType.help.open()
    }
    
    @IBAction func githubAction(_ sender: NSButton) {
        URLType.github.open()
    }
    
    @IBAction func versionAction(_ sender: NSButton) {
        URLType.version.open()
    }
    
    @IBAction func doneAction(_ sender: NSButton) {
        animationsTableView.deselectAll(nil)
        guard let window = window, let parent = window.sheetParent else { return }
        // The sheet is kept for the next time Options is opened, so its preview would
        // otherwise go on playing out of sight.
        manager.player.pause()
        parent.endSheet(window)
    }
}

// MARK: - Preview
extension PreferencesWindowController {

    // Starts the preview again when the sheet is shown again; Done pauses it.
    func resumePreview() {
        manager.player.play()
    }
}
