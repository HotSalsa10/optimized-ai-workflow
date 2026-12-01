"""tinytable 1.2.0: plain-text tables for terminal reports.

Copyright (c) the tinytable authors. MIT licence: see LICENSE beside this
file. Vendored as released; do not edit. Local changes belong in the
calling code, so that an upgrade is a plain copy of the next release.
"""

__version__ = "1.2.0"

LEFT = "left"
RIGHT = "right"


def _cell(value):
    if value is None:
        return ""
    return str(value)


def render(headers, rows, align=None, title=None):
    """Render HEADERS and ROWS (lists of cells) as a text table.

    ALIGN is a list of LEFT or RIGHT, one per column (LEFT when missing).
    Returns the table as one string ending with a newline.
    """
    headers = [_cell(h) for h in headers]
    rows = [[_cell(c) for c in row] for row in rows]
    ncols = len(headers)
    for row in rows:
        if len(row) != ncols:
            raise ValueError("every row needs %d cells, got %d" % (ncols, len(row)))
    align = list(align or [])
    align += [LEFT] * (ncols - len(align))
    widths = [len(h) for h in headers]
    for row in rows:
        for i, cell in enumerate(row):
            widths[i] = max(widths[i], len(cell))

    def line(cells):
        out = []
        for i, cell in enumerate(cells):
            if align[i] == RIGHT:
                out.append(cell.rjust(widths[i]))
            else:
                out.append(cell.ljust(widths[i]))
        return "  ".join(out).rstrip()

    parts = []
    if title:
        parts.append(title)
    parts.append(line(headers))
    parts.append("  ".join("-" * w for w in widths))
    parts.extend(line(row) for row in rows)
    return "\n".join(parts) + "\n"
