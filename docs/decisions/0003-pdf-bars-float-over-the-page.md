# 0003: PDF bars float over the page

**Status:** accepted, 2026-12-22, owner request (with an Apple Books screenshot as the reference).

- The page fills the window. The top bar has no surface: its buttons are system glass, and the
  page blurs behind them through the system's soft scroll edge effect. The automatic style was
  tried: it filled the bar with the reader's page colour and looked opaque over a white page.
- The thumbnail strip is a floating glass capsule. The page shows around it.
- The page number is its own glass capsule just below the top bar at the left, "212 of 526". It was
  at the end of the thumbnail strip's row before.
- Opening or closing the strip leaves the page where it is. PDFKit scrolls to the top of the current
  page whenever the strip is laid out, so that request is ignored. The cost: a tap on the thumbnail
  of the page already in view does not scroll to its top.

## Scrolling books (2026-12-23, owner request)

- Text, Markdown and EPUB in the scrolling layout get the same bars. The solid bar cut their lines
  at its edge. The progress row and the chapter title become glass capsules.
- Pages that end between the bars (the single page layout, Kindle books, the PDF reading view) keep
  solid bars: nothing scrolls there, so a transparent bar would show nothing or cover a line.
- The scrolling EPUB fills the window and keeps the bars' room as padding inside its scroller. The
  room is constant, so showing or hiding the bars does not move the text.
- Articles in the Yuedu reader also run behind the top bar, for the same reason. The Nook reader
  already did.

This deviates from the Readr and Yuedu sources of these views, whose bars have a material.
