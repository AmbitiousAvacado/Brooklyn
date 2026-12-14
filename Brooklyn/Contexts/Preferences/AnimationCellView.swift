//
//  AnimationCellView.swift
//  BrooklynApplication
//
//  Created by Pedro Carrasco on 19/02/2019.
//  Copyright © 2019 Pedro Carrasco. All rights reserved.
//

import Cocoa

// MARK: - AnimationCellView
final class AnimationCellView: NSTableCellView {
    
    // MARK: Outlets
    @IBOutlet private weak var button: NSButton!
    
    // MARK: Properties
    var title: String { return textField?.stringValue ?? "" }
    var state: NSControl.StateValue {
        get { return button.state }
        set { button.state = newValue }
    }
    var onToogle: (() -> ())?
}

// MARK: - Configuration
extension AnimationCellView {

    func configure(with title: String, state: NSControl.StateValue, isSelectAll: Bool = false) {
        textField?.stringValue = title
        // Cells are reused, so every row sets what the Select All row changes.
        textField?.font = isSelectAll ? .boldSystemFont(ofSize: NSFont.systemFontSize) : .systemFont(ofSize: NSFont.systemFontSize)
        button.allowsMixedState = isSelectAll
        button.state = state
        button.setAccessibilityLabel(title)
    }
}

// MARK: - Actions
extension AnimationCellView {
    
    @IBAction private func buttonAction(_ sender: NSButton) {
        onToogle?()
    }
    
    func spacebarAction() {
        button.state = button.state == .on ? .off : .on
        buttonAction(button)
    }
}
