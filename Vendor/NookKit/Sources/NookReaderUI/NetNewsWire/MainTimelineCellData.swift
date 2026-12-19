// Adapted from NetNewsWire iOS/MainTimeline/Cell/MainTimelineCellData.swift
// Copyright © 2016 Ranchero Software, LLC. Created by Brent Simmons.
import NookKit
import SwiftUI

@MainActor struct MainTimelineCellData {
    enum FeedName { case none, feed, byline }
    enum Thumbnails { case none, small, large }
    static let fullTitleSummaryOnlyMaximumNumberOfLines = 4
    let title: String
    let summary: String
    let dateString: String
    let feedName: String
    let read: Bool
    let starred: Bool
    let byline: String
    let showFeedName: FeedName = .feed
    let iconImage: UIImage? = nil
    let showIcon = false
    let numberOfLines = 4
    let iconSize = CGSize(width: 24, height: 24)
    let thumbnail: UIImage? = nil
    let showThumbnail = false
    let thumbnailsDisplay: Thumbnails = .none
    let fadesReadArticles = true
    let feedNameAndDateAboveTitle = true
    let showsFullTitles = false

    init(article: Article? = nil, feedName: String = "") {
        self.feedName = feedName
        title = String((article?.title ?? "").prefix(512))
        summary = String((article?.summary ?? "").prefix(1024))
        byline = article?.authors.joined(separator: ", ") ?? feedName
        dateString = article?.publishedAt.formatted(date: .numeric, time: .omitted) ?? ""
        read = article?.isRead ?? true
        starred = article?.isStarred ?? false
    }
}

struct NNWTimelineRow: UIViewRepresentable {
    let article: Article
    let feedName: String
    let selected: Bool

    func makeUIView(context: Context) -> MainTimelineCell { MainTimelineCell(frame: .zero) }

    func updateUIView(_ cell: MainTimelineCell, context: Context) {
        cell.cellData = MainTimelineCellData(article: article, feedName: feedName)
        cell.isSelected = selected
        cell.semanticContentAttribute = context.environment.layoutDirection == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: MainTimelineCell, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let attributes = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: 0, section: 0))
        attributes.size = CGSize(width: width, height: 1)
        return uiView.preferredLayoutAttributesFitting(attributes).size
    }
}

struct NNWFeedRow: UIViewRepresentable {
    let title: String
    let symbol: String
    let count: Int
    let selected: Bool

    func makeUIView(context: Context) -> MainFeedCollectionViewCell {
        MainFeedCollectionViewCell(frame: .zero)
    }

    func updateUIView(_ cell: MainFeedCollectionViewCell, context: Context) {
        cell.feedTitle.text = title
        cell.iconImage = UIImage(systemName: symbol) ?? UIImage(systemName: "dot.radiowaves.left.and.right")
        cell.unreadCount = count
        cell.isSelected = selected
        cell.accessibilityLabel = count > 0 ? "\(title), \(count.formatted())" : title
        cell.semanticContentAttribute = context.environment.layoutDirection == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
    }
}
