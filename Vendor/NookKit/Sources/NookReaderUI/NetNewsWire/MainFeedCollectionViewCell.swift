//
//  MainFeedCollectionViewCell.swift
//  NetNewsWire-iOS
//
//  Created by Stuart Breckenridge on 23/06/2025.
//  Copyright © 2025 Ranchero Software. All rights reserved.
//

import UIKit

final class MainFeedCollectionViewCell: UICollectionViewCell {
    let feedTitle = UILabel()
    let faviconView = UIImageView()
    let unreadCountLabel = UILabel()
    var iconImage: UIImage? {
        didSet { faviconView.image = iconImage }
    }
    var unreadCount = 0 {
        didSet {
            unreadCountLabel.isHidden = unreadCount == 0
            unreadCountLabel.text = unreadCount.formatted()
            setNeedsUpdateConfiguration()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        faviconView.contentMode = .scaleAspectFit
        unreadCountLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        feedTitle.adjustsFontForContentSizeCategory = true
        unreadCountLabel.adjustsFontForContentSizeCategory = true
        let stack = UIStackView(arrangedSubviews: [faviconView, feedTitle, unreadCountLabel])
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            faviconView.widthAnchor.constraint(equalToConstant: 24),
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            stack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { nil }

	override func updateConfiguration(using state: UICellConfigurationState) {
		var backgroundConfig = UIBackgroundConfiguration.listCell().updated(for: state)

		// Matches the timeline: accent background and white text when the feeds list is first responder,
		// and no highlight while a row is pressed, so the row goes straight to the selected style.
		let isExpanded = traitCollection.horizontalSizeClass == .regular
		let isActiveSelection = state.isSelected && isExpanded && isFocused
		let isHighlighted = state.isHighlighted && !isExpanded
		if state.isHighlighted && !state.isSelected && isExpanded {
			backgroundConfig.backgroundColor = .clear
		}

		switch (isHighlighted || state.isSelected || state.isFocused, traitCollection.userInterfaceIdiom) {
		case _ where isActiveSelection:
			backgroundConfig.backgroundColor = tintColor
			feedTitle.textColor = .white
			feedTitle.font = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: .body).pointSize, weight: .semibold)
			unreadCountLabel.textColor = .white
			unreadCountLabel.font = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: .body).pointSize, weight: .semibold)
			faviconView.tintColor = .white
		case (true, .pad):
			backgroundConfig.backgroundColor = .tertiarySystemFill
			feedTitle.textColor = tintColor
			feedTitle.font = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: .body).pointSize,
											   weight: .semibold)
			unreadCountLabel.textColor = tintColor
			unreadCountLabel.font = UIFont.systemFont(ofSize: UIFont.preferredFont(forTextStyle: .body).pointSize, weight: .semibold)
			faviconView.tintColor = tintColor
		default:
			feedTitle.textColor = .label
			feedTitle.font = UIFont.preferredFont(forTextStyle: .body)
			unreadCountLabel.font = UIFont.preferredFont(forTextStyle: .body)
			unreadCountLabel.textColor = .secondaryLabel
			faviconView.tintColor = tintColor
		}
		self.backgroundConfiguration = backgroundConfig
	}
}
