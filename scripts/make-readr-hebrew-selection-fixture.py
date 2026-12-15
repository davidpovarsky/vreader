#!/usr/bin/env python3
"""Generate readr-hebrew-selection.pdf using Cairo, PangoCairo and DejaVu Sans.

Usage on Linux: python3 scripts/make-readr-hebrew-selection-fixture.py /path/readr-hebrew-selection.pdf
"""

import argparse
import ctypes as c
from ctypes.util import find_library
import os
from pathlib import Path


def load(name):
    filename = find_library(name)
    if not filename:
        raise SystemExit(f"Missing shared library: {name}")
    return c.CDLL(filename)


def symbol(library, name, result, *args):
    function = getattr(library, name)
    function.restype = result
    function.argtypes = args
    return function


def generate(path):
    cairo = load("cairo")
    pango = load("pango-1.0")
    pangocairo = load("pangocairo-1.0")
    gobject = load("gobject-2.0")
    ptr, string, number = c.c_void_p, c.c_char_p, c.c_double

    pdf_surface = symbol(cairo, "cairo_pdf_surface_create", ptr, string, number, number)
    metadata = symbol(cairo, "cairo_pdf_surface_set_metadata", None, ptr, c.c_int, string)
    create = symbol(cairo, "cairo_create", ptr, ptr)
    finish = symbol(cairo, "cairo_surface_finish", None, ptr)
    surface_status = symbol(cairo, "cairo_surface_status", c.c_int, ptr)
    context_status = symbol(cairo, "cairo_status", c.c_int, ptr)
    status_string = symbol(cairo, "cairo_status_to_string", string, c.c_int)
    move_to = symbol(cairo, "cairo_move_to", None, ptr, number, number)
    begin_tag = symbol(cairo, "cairo_tag_begin", None, ptr, string, string)
    end_tag = symbol(cairo, "cairo_tag_end", None, ptr, string)
    show_page = symbol(cairo, "cairo_show_page", None, ptr)
    destroy = symbol(cairo, "cairo_destroy", None, ptr)
    destroy_surface = symbol(cairo, "cairo_surface_destroy", None, ptr)

    create_layout = symbol(pangocairo, "pango_cairo_create_layout", ptr, ptr)
    show_layout = symbol(pangocairo, "pango_cairo_show_layout", None, ptr, ptr)
    font_from_string = symbol(pango, "pango_font_description_from_string", ptr, string)
    free_font = symbol(pango, "pango_font_description_free", None, ptr)
    set_font = symbol(pango, "pango_layout_set_font_description", None, ptr, ptr)
    set_text = symbol(pango, "pango_layout_set_text", None, ptr, string, c.c_int)
    measure = symbol(pango, "pango_layout_get_pixel_size", None, ptr, c.POINTER(c.c_int), c.POINTER(c.c_int))
    unref = symbol(gobject, "g_object_unref", None, ptr)

    surface = pdf_surface(os.fsencode(path), 420, 484)
    # Cairo metadata keys 5 and 6 are the creation and modification dates.
    for key in (5, 6):
        metadata(surface, key, b"2026-01-01T00:00:00Z")
    context = create(surface)
    layout = create_layout(context)
    font = font_from_string(b"DejaVu Sans 30px")
    try:
        set_font(layout, font)

        def line(text, x, y, *, right_aligned=False):
            set_text(layout, text.encode("utf-8"), -1)
            if right_aligned:
                width = c.c_int()
                measure(layout, c.byref(width), None)
                x -= width.value
            move_to(context, x, y)
            show_layout(context, layout)

        # No drawn calibration marks are needed. The links' authored rectangles
        # provide the live PDF page-to-window transform, outside all text.
        for destination, rect in ((2, "16 23 8 8"), (3, "388 315 8 8")):
            begin_tag(context, b"Link", f"page={destination} rect=[{rect}]".encode("ascii"))
            end_tag(context, b"Link")

        line("DragStart", 40, 64)
        line("שָׁלוֹם עוֹלָם", 326, 113, right_aligned=True)
        line("בְּרֵאשִׁית אוֹר", 326, 162, right_aligned=True)
        line("DragEnd", 244, 212)
        line("NoteAnchor", 40, 284)
        show_page(context)
        for page in (2, 3):
            line(f"Calibration destination {page}", 40, 64)
            show_page(context)

        finish(surface)
        error = context_status(context) or surface_status(surface)
        if error:
            raise RuntimeError(status_string(error).decode("utf-8"))
    finally:
        free_font(font)
        unref(layout)
        destroy(context)
        destroy_surface(surface)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    generate(parser.parse_args().output)
