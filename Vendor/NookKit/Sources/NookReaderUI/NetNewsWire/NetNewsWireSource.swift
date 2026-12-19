// Source: https://github.com/Ranchero-Software/NetNewsWire/tree/01063f3460c07affaf11b7edb1302b6e8e46ada9
// iOS-7.4-7252. Adapted iOS/MainFeed/Collection View Cells, iOS/MainTimeline/Cell,
// iOS/Article/ArticleWebView.swift and Shared/Article Rendering/{template.html,core.css,stylesheet.css}.
// SwiftUI supplies navigation. NookKit supplies data, article extraction and persistence.
// Programmatic constraints replace the storyboard. System glyphs replace the Images module.
extension NetNewsWireWorkspace {
    static let licenseText = """
MIT License

Copyright (c) 2002-2025 Brent Simmons

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
"""
}

enum NNWStyle {
    static let css = #"""
/* This makes the leading edge of the article stable.
   <https://discourse.netnewswire.com/t/account-for-layout-shift-from-macos-scrollbar-in-themes/328>
*/

html {
	scrollbar-gutter: stable;
}

/* Keep absolutely positioned feed content from escaping the body and overlapping the title.
   (.article-body is the Biblioteca theme's name for .articleBody.) */

.articleBody,
.article-body {
	position: relative;
}

/* No gap for an empty title: untitled articles, and feeds whose content includes the title. */

.articleTitle:has(a:empty) {
	display: none;
}

pre, code {
	tab-size: 4;
}

/* This is the activity indicator (currently iOS only) that is used while image zooming */

.activityIndicatorWrap {
    position: relative;
}

.activityIndicator {
    z-index: 1;
    width: 64px;
    height: 64px;
    position: absolute;
    top: 50%;
    left: 50%;
    transform: translate(-50%, -50%);
}

/* see removeWpSmiley; this rule is kept in case a wp-smiley is encountered without alt text */

.wp-smiley {
    height: 1em !important;
    max-height: 1em !important;
}

/* Material for MkDocs and Twemoji render emoji and icons in a .twemoji span or img.
   The inline SVGs have no width or height — without the site's stylesheet
   they'd render at full column width. */

.twemoji {
	display: inline-flex;
	height: 1.125em;
	vertical-align: text-top;
}

.twemoji svg {
	width: 1.125em;
	max-height: 100%;
	fill: currentColor;
}

img.twemoji, img.emoji {
	height: 1em !important;
	max-height: 1em !important;
	width: auto;
}

/* Primary media: the article’s main video, audio, or image, from the feed */

.nnw-primary-media {
	margin: 1em 0;
}

.nnw-primary-image {
	margin: 1em 0;
}

.nnw-primary-image img {
	height: auto;
}

.nnw-primary-image-caption {
	margin: 0.5em 0 0;
	font-size: 0.9em;
}

/* Enclosures: audio and video players and images after the article body */

.nnw-enclosures {
	margin-top: 1.5em;
}

.nnw-enclosure {
	margin: 1em 0;
}

.nnw-enclosure audio {
	width: 100%;
}

.nnw-enclosure video,
.nnw-enclosure img {
	height: auto;
}

.nnw-enclosure-caption {
	margin: 0.5em 0 0;
	font-size: 0.9em;
}

/* Hide the external link at the bottom of Daring Fireball posts */

.x-netnewswire-hide {
	display: none;
}

/*Block ads and junk*/

iframe[src*="feedads"],
iframe[src*="doubleclick"],
iframe[src*="plusone.google"],
iframe[src*="slashdot-it.pl"] {
	display: none !important;
}

a[href*=".ads."],
a[href*="feedads"],
a[href*="doubleclick"],
a[href*="//ads."],
a[href*="api.tweetmeme"],
a[href*="delicious.com/post?"],
a[href*="digg.com/submit?"],
a[href*="google.com/bookmarks/mark?"],
a[href*="posterous.com/share?"],
a[href*="tumblr.com/share?"],
a[href*="linkedin.com/shareArticle?"],
a[href*="facebook.com/share.php?"],
a[href*="http://twitter.com/home?"],
a[href*="addtoany.com/share_save"] {
	display: none !important;
}

img[src*=".ads."],
img[src*="//ads."],
img[src*="doubleclick"],
img[src*="feedads"],
img[src*="feedburner"],
img[src*="feedblitz"],
img[src*="share-buttons"],
img[src*="/img/social/"] {
	display: none !important;
}

.social_items {
	display: none !important;
}

/* Mailchimp newsletters end with a follow-our-socials icon wall */

.mcnFollowBlock {
	display: none !important;
}

/* Newsfoot specific styles. Structural styles come first, theme styles second */

.newsfoot-footnote-container {
	position: relative;
	display: inline-block;
	z-index: 9999;
}

.newsfoot-footnote-popover {
	position: absolute;
	display: block;
	padding: 0em 1em;
	margin: 1em 0;
	top: 0.75em;
	max-width: 44em;
	border-radius: 1em;
	box-sizing: border-box;
	opacity: 1;
	transition: opacity 180ms ease-out;
	will-change: opacity;
}

@starting-style {
	.newsfoot-footnote-popover {
		opacity: 0;
	}

	.newsfoot-footnote-popover-inner {
		transform: translateY(-0.35em) scale(0.98);
	}
}

.newsfoot-footnote-popover.is-closing {
	opacity: 0;
	pointer-events: none;
}

.newsfoot-footnote-popover-arrow {
	content: '';
	display: block;
	width: 1em;
	position: absolute;
	top: -0.5em;
	height: 1em !important;
	transform: rotate(45deg);
	z-index:0;
}

.newsfoot-footnote-popover-inner {
	border-radius: calc(1em - 1px);
	padding: 1em;
	position: relative;
	z-index: 1;
	transform: translateY(0) scale(1);
	transform-origin: top center;
	transition: transform 220ms cubic-bezier(0.2, 0.8, 0.2, 1);
}

.newsfoot-footnote-popover.is-closing .newsfoot-footnote-popover-inner {
	transform: translateY(-0.2em) scale(0.985);
}

.newsfoot-footnote-popover-inner :first-child {
	margin-top: 0;
}
.newsfoot-footnote-popover-inner :last-child {
	margin-bottom: 0;
}

.newsfoot-footnote-popover .reversefootnote,
.newsfoot-footnote-popover .footnoteBackLink,
.newsfoot-footnote-popover .footnote-return {
	display: none;
}

sup[id^='fn'] {
	vertical-align: baseline;
}

a.footnote {
	display: inline-block;
	text-decoration: none;
	padding: 0.05em 0.75em;
	border-radius: 1em;
	min-width: 1em;
	text-align: center;
	font-size: 0.8em;
	line-height: 1em;
	position:relative;
	top: -0.1em;
}

@media (prefers-reduced-motion: reduce) {
	.newsfoot-footnote-popover,
	.newsfoot-footnote-popover-inner {
		transition-duration: 0.01ms;
	}
}

/* Shared iOS and macOS CSS rules. Platform specific rules are at the bottom of this file. */

body {
	margin-left: auto;
	margin-right: auto;

	word-wrap: break-word;
	max-width: calc(var(--line-length) * 1em);
}

a {
	text-decoration: none;
}

a:hover {
	text-decoration: underline;
}

.feedlink {
	font-weight: bold;
}

.articleTitle h1 {
	text-wrap: pretty;
}

.headerTable {
	width: 100%;
	height: 68px;
}

.systemMessage {
	position: absolute;
	top: 45%;
	left: 50%;
	transform: translateX(-55%) translateY(-50%);
	-webkit-user-select: none;
	cursor: default;
}

:root {
	/* About 75 characters per line, in units of the article text size */
	--line-length: 36;
	--header-table-border-color: rgba(0, 0, 0, 0.1);
	--header-color: rgba(0, 0, 0, 0.66);
	--body-code-color: #111;
	--code-background-color: #eee;
	--system-message-color: #cbcbcb;
	--article-title-color: CanvasText;
	--article-date-color: rgba(0, 0, 0, 0.5);
	--table-cell-border-color: lightgray;
	--sup-link-color: rgba(255, 255, 255, 0.9);
}

@media(prefers-color-scheme: dark) {
	:root {
		--header-color: rgba(94, 158, 244, 1);
		--body-code-color: #dcdcdc;
		--system-message-color: #5f5f5f;
		--article-date-color: rgba(255, 255, 255, 0.5);
		--table-cell-border-color: dimgray;
		--code-background-color: #333;
	}
}

body .headerTable {
	border-bottom: 1px solid var(--header-table-border-color);
	color: var(--header-color);
}

body .header {
	color: var(--header-color);
}

body .header a:link, .header a:visited {
	color: var(--header-color);
}

body code, body pre {
	color: var(--body-code-color);
}

body > .systemMessage {
	color: var(--system-message-color);
}

.avatar img {
	border-radius: 10px;
}

.feedIcon {
	border-radius: 10px;
}

.rightAlign {
	text-align: end;
}

.leftAlign {
	text-align: start;
}

.articleTitle h1 {
	font-size: 1.5rem;
}

.articleTitle a:link, .articleTitle a:visited {
	color: var(--article-title-color);
}

.articleDateline {
	margin-bottom: 5px;
	font-weight: bold;
	font-variant-caps: all-small-caps;
	letter-spacing: 0.025em;
}

.articleDateline a:link, .articleDateline a:visited {
	color: var(--article-date-color);
}

.articleDatelineTitle {
	margin-bottom: 5px;
	font-weight: bold;
	font-variant-caps: all-small-caps;
}

.articleDatelineTitle a:link, .articleDatelineTitle a:visited {
	color: var(--article-title-color);
}

.externalLink {
	margin-top: 15px;
	margin-bottom: 15px;
	font-size: 0.875em;
	font-style: italic;
	color: var(--article-date-color);
	width: 100%;
	white-space: nowrap;
	overflow: hidden;
	text-overflow: ellipsis;
}

.externalLink:has(a[href=""]) {
	display: none;
}

.externalLink a {
	font-family: ui-monospace, Menlo, Courier, monospace;
	font-size: 0.85em;
	font-variant-caps: normal;
	letter-spacing: 0em;
}

.articleTitle, .articleDateline, .articleDatelineTitle, .articleBody {
	text-autospace: normal;
}

.articleBody {
	margin-top: 20px;
	line-height: 1.6em;
}

.articleBody a:not(.footnote) {
	padding: 0px 1px;
}

h1 {
	line-height: 1.15em;
	font-weight: bold;
	padding-bottom: 0;
	margin-bottom: 5px;
}

pre {
	max-width: 100%;
	margin: 0;
	overflow: auto;
	overflow-y: hidden;
	word-wrap: normal;
	word-break: normal;
	border-radius: 3px;
}

pre {
	line-height: 1.4286em;
}

code, pre {
	font-family: ui-monospace, Menlo, Courier, monospace;
	font-size: 1em;
	-webkit-hyphens: none;
	background: var(--code-background-color);
}

code {
	padding: 1px 2px;
	border-radius: 2px;
}

pre code {
	letter-spacing: -.027em;
	font-size: 0.9375em;
}

.nnw-overflow {
	overflow-x: auto;
}

/*
 Instead of the last-child bits, border-collapse: collapse
 could have been used. However, then the inter-cell borders
 overlap the table border, which looks bad.
 */
.nnw-overflow table {
	margin-bottom: 1px;
	border-spacing: 0;
	font-size: inherit;
	border-collapse: collapse;
}

.nnw-overflow table table {
	margin-bottom: 0;
	border: none;
}

.nnw-overflow td, .nnw-overflow th {
	-webkit-hyphens: none;
	word-break: normal;
	border: 1px solid var(--table-cell-border-color);
	border-top: none;
	border-left: none;
	border-right: none;
	padding: 8px 11px;
	text-align: left;
}

.nnw-overflow tr :matches(td, th):last-child {
	border-right: none;
}

.nnw-overflow :matches(thead, tbody, tfoot):last-child > tr:last-child :matches(td, th) {
	border-bottom: none;
}

.nnw-overflow td pre {
	border: none;
	padding: 0;
}

.nnw-overflow table[border="0"] {
	border-width: 0;
}

img, figure, video, div, object {
	max-width: 100%;
	height: auto !important;
	margin: 0 auto;
}

iframe {
	max-width: 100%;
	margin: 0 auto;
}

iframe.nnw-constrained {
	max-height: 50vw;
}

figure {
	margin-bottom: 1em;
	margin-top: 1em;
}

figcaption {
	margin-top: 0.5em;
	font-size: 0.85em;
	line-height: 1.3em;
	color: var(--article-date-color);
}

sup {
	vertical-align: top;
	position: relative;
	bottom: 0.2rem;
}

sub {
	vertical-align: bottom;
	position: relative;
	top: 0.2rem;
}

hr {
	border: none;
	border-top: 1px solid var(--table-cell-border-color);
}

.iframeWrap {
	position: relative;
	display: block;
	padding-top: 56.25%;
}

.iframeWrap iframe {
	position: absolute;
	top: 0;
	left: 0;
	height: 100% !important;
	width: 100% !important;
}

blockquote {
	margin-inline-start: 0;
	margin-inline-end: 0;
	padding-inline-start: 15px;
	border-inline-start: 3px solid var(--block-quote-border-color);
}

/* Feed Specific */

.feedbin--article-wrap {
	border-top: 1px solid var(--header-table-border-color);
}

/* Newsfoot theme for light mode (default) */
.newsfoot-footnote-popover {
	background: rgb(246, 246, 246);
	border: 2px solid rgba(255, 255, 255, 0.72);
	box-shadow: 0 4px 14px rgba(0, 0, 0, 0.14);
	filter: drop-shadow(0 -0.5px 1.25px rgba(0, 0, 0, 0.13));
	color: #171717;
	padding: 0;
}

.newsfoot-footnote-popover-arrow {
	background: rgb(246, 246, 246);
	border-left: 2px solid rgba(255, 255, 255, 0.72);
	border-top: 2px solid rgba(255, 255, 255, 0.72);
}

.newsfoot-footnote-popover-inner {
	background: rgb(246, 246, 246);
}

body a.footnote,
body a.footnote:visited,
.newsfoot-footnote-popover + a.footnote:hover {
	background: #aaa;
	color: white;
	transition: background-color 200ms ease-out;
}

a.footnote:hover,
.newsfoot-footnote-popover + a.footnote {
	background: #666;
	transition: background-color 200ms ease-out;
}

/* Newsfoot theme for dark mode */
@media screen and (prefers-color-scheme: dark) {
	.newsfoot-footnote-popover {
		background: rgb(38, 38, 40);
		border-color: rgba(255, 255, 255, 0.16);
		box-shadow: 0 4px 14px rgba(0, 0, 0, 0.28);
		filter: none;
		color: rgb(242, 242, 247);
	}

	.newsfoot-footnote-popover-arrow {
		background: rgb(38, 38, 40);
		border-left-color: rgba(255, 255, 255, 0.16);
		border-top-color: rgba(255, 255, 255, 0.16);
	}

	.newsfoot-footnote-popover-inner {
		background: rgb(38, 38, 40);
	}

	body a.footnote,
	body a.footnote:visited,
	.newsfoot-footnote-popover + a.footnote:hover {
		background: #aaa;
		color: white;
		transition: background-color 200ms ease-out;
	}

	a.footnote:hover,
	.newsfoot-footnote-popover + a.footnote {
		background: #666;
		transition: background-color 200ms ease-out;
	}

}

@media (prefers-contrast: more) {
	.newsfoot-footnote-popover {
		border-color: rgba(0, 0, 0, 0.28);
	}

	.newsfoot-footnote-popover-arrow {
		border-left-color: rgba(0, 0, 0, 0.28);
		border-top-color: rgba(0, 0, 0, 0.28);
	}
}

@media (prefers-color-scheme: dark) and (prefers-contrast: more) {
	.newsfoot-footnote-popover {
		border-color: rgba(255, 255, 255, 0.38);
	}

	.newsfoot-footnote-popover-arrow {
		border-left-color: rgba(255, 255, 255, 0.38);
		border-top-color: rgba(255, 255, 255, 0.38);
	}
}

/* iOS Specific */
@supports (-webkit-touch-callout: none) {

	body {
		margin-top: 3px;
		margin-bottom: 20px;
		padding-left: 20px;
		padding-right: 20px;

		word-break: break-word;
		-webkit-hyphens: auto;
		-webkit-text-size-adjust: none;
	}

	:root {
		color-scheme: light dark;
		font: -apple-system-body;
		/* The font-size is replaced at runtime by the dynamic type size */
		font-size: [[font-size]]px;
		--primary-accent-color: #086AEE;
		--secondary-accent-color: #086AEE;
		--block-quote-border-color: rgba(0, 0, 0, 0.25);
		--ios-hover-color: lightgray; /* placeholder */
	}

	@media(prefers-color-scheme: dark) {
		:root {
			--primary-accent-color: #2D80F1;
			--secondary-accent-color: #5E9EF4;
			--block-quote-border-color: rgba(94, 158, 244, 0.75);
			--header-table-border-color: rgba(255, 255, 255, 0.2);
			--ios-hover-color: #444444; /* placeholder */
		}
	}

	body a, body a:visited, body a * {
		color: var(--secondary-accent-color);
	}

	a :is(i, em) {
		color: inherit;
	}

	.externalLink a {
		font-size: inherit;
	}

	.articleBody a:link, .articleBody a:visited, .nnw-enclosure-caption a:link, .nnw-enclosure-caption a:visited {
		text-decoration: underline;
		text-decoration-color: var(--primary-accent-color);
		text-decoration-thickness: 1px;
		text-underline-offset: 2px;
		color: var(--secondary-accent-color);
	}

	.articleBody sup a:link, .articleBody sup a:visited {
		text-decoration: none;
		color: var(--sup-link-color);
	}

	sup .newsfoot-footnote-popover a:link, sup .newsfoot-footnote-popover a:visited {
		text-decoration: underline;
		text-decoration-color: var(--primary-accent-color);
		text-decoration-thickness: 1px;
		text-underline-offset: 2px;
		color: var(--secondary-accent-color);
	}

	body .header {
		font: -apple-system-body;
		font-size: [[font-size]]px;
	}

	body .header a:link, body .header a:visited {
		color: var(--secondary-accent-color);
	}

	.articleBody a:hover, .nnw-enclosure-caption a:hover {
		background: var(--ios-hover-color);
	}

	pre {
		padding: 5px;
	}

}

/* macOS Specific */
@supports not (-webkit-touch-callout: none) {

	body {
		margin-top: 20px;
		margin-bottom: 64px;
		padding-left: 48px;
		padding-right: 48px;
		font-family: -apple-system;
		max-width: calc(var(--line-length) * var(--article-text-size));
	}

	/* The text size class is on .articleBody, so set the size on :root to make the line length follow it */
	:root {
		--article-text-size: 16px;
	}

	:root:has(.articleBody.smallText) {
		--article-text-size: 14px;
	}

	:root:has(.articleBody.mediumText) {
		--article-text-size: 16px;
	}

	:root:has(.articleBody.largeText) {
		--article-text-size: 18px;
	}

	:root:has(.articleBody.xlargeText) {
		--article-text-size: 20px;
	}

	:root:has(.articleBody.xxlargeText) {
		--article-text-size: 22px;
	}

	.articleBody {
		font-size: var(--article-text-size);
	}

	:root {
		color-scheme: light dark;
		--accent-color: rgba( 8, 106, 238, 1);
		--link-underline-color: color-mix(in srgb, var(--accent-color) 40%, transparent);
		--block-quote-border-color: rgba( 0,   0,   0, 0.25);
		--hover-background-color: rgba(60, 146, 251, 1);
	}

	@media(prefers-color-scheme: dark) {
		:root {
			--accent-color: rgba( 94, 158, 244, 1);
			--block-quote-border-color: rgba( 94, 158, 244, 0.50);
			--header-table-border-color: rgba(255, 255, 255, 0.1);
			--hover-background-color: rgba( 41, 121, 213, 1);
		}
	}

	body a, body a:visited, body a * {
		color: var(--accent-color);
	}

	a :is(i, em) {
		color: inherit;
	}

	a u {
	  text-decoration: none;
	}

	.articleTitle h1 {
		font-size: 1.85rem;
	}

	.articleBody a:link, .articleBody a:visited, .nnw-enclosure-caption a:link, .nnw-enclosure-caption a:visited {
		text-decoration: underline;
		text-decoration-color: var(--link-underline-color);
		text-decoration-thickness: 1px;
		text-underline-offset: 3px;
	}

	.articleBody a:has(img),
	.articleBody a:has(img):link,
	.articleBody a:has(img):visited {
		text-decoration: none;
	}

	.articleBody a.footnote:link,
	.articleBody a.footnote:visited,
	.articleBody a.footnote:hover {
		text-decoration: none;
		border-radius: 1em;
	}

	.articleBody a.footnote:hover {
		background: #666;
		color: white;
	}

	.articleBody a:hover, .nnw-enclosure-caption a:hover {
		border-radius: 2px;
		background: var(--hover-background-color);
		color: white;
		text-decoration: none;
	}

	.articleBody a:has(img):hover {
		background: none;
		color: inherit;
		border-radius: 0;
	}
	.articleBody a:hover u {
		color: white;
	}

	pre {
		padding: 10px;
	}

}

.headerTable .leftAlign { text-align: start; }
"""#
}
