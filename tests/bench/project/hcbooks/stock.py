"""Stock: the opening count, plus deliveries and adjustments, less what
open and paid invoices sold, plus what credit notes brought back."""

from .model import StockMove
from .store import BooksError


def level(books, sku):
    books.product(sku)  # an unknown SKU is an error, not zero
    n = books.opening.get(sku, 0)
    n += sum(m.qty for m in books.moves if m.sku == sku)
    n -= sum(x.qty for inv in books.invoices if inv.status != "void" for x in inv.lines if x.sku == sku)
    n += sum(x.qty for cn in books.credits for x in cn.lines if x.sku == sku)
    return n


def levels(books):
    return {sku: level(books, sku) for sku in sorted(books.products)}


def low(books):
    """The products at or below their reorder level, as (sku, level, reorder_at)."""
    out = []
    for sku, n in levels(books).items():
        p = books.products[sku]
        if p.reorder_at and n <= p.reorder_at:
            out.append((sku, n, p.reorder_at))
    return out


def move(books, sku, qty, date, reason):
    """Record a delivery (QTY > 0) or an adjustment (QTY < 0, such as breakage)."""
    books.product(sku)
    if qty == 0:
        raise BooksError("a stock move of 0 records nothing")
    if not reason:
        raise BooksError("say why the stock moved (a delivery, breakage, a count)")
    if qty < 0 and level(books, sku) + qty < 0:
        raise BooksError("only %d of %s in stock" % (level(books, sku), sku))
    m = StockMove(date=date.isoformat(), sku=sku, qty=qty, reason=reason)
    books.moves.append(m)
    return m
