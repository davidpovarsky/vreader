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

This deviates from the Readr and Yuedu sources of these views, whose bars have a material. Text
formats keep the page colour behind their bars; the request was about PDF.
