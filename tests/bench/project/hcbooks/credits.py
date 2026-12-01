"""Credit notes: goods returned against an invoice, refunded at the price
the customer paid. A credit note puts the goods back in stock."""

from .model import CreditLine, CreditNote
from .money import money, vat_on
from .store import BooksError


def next_number(books, year):
    prefix = "CN-%d-" % year
    used = [int(c.number[len(prefix):]) for c in books.credits if c.number.startswith(prefix)]
    return "%s%04d" % (prefix, max(used, default=0) + 1)


def credited(books, invoice_number, sku):
    """How many of SKU have already been credited against the invoice."""
    return sum(x.qty for c in books.credits if c.invoice == invoice_number for x in c.lines if x.sku == sku)


def create(books, invoice_number, items, issued):
    inv = books.invoice(invoice_number)
    if inv.status == "void":
        raise BooksError("%s is void; there is nothing to credit" % invoice_number)
    invoiced = {}
    for line in inv.lines:
        invoiced[line.sku] = invoiced.get(line.sku, 0) + line.qty
    lines = []
    for sku, qty in items:
        if sku not in invoiced:
            raise BooksError("%s was not on %s" % (sku, invoice_number))
        left = invoiced[sku] - credited(books, invoice_number, sku)
        if qty > left:
            raise BooksError("only %d of %s left to credit on %s" % (left, sku, invoice_number))
        lines.append(CreditLine(sku=sku, qty=qty))
    cn = CreditNote(number=next_number(books, issued.year), invoice=inv.number, issued=issued.isoformat(), lines=lines)
    books.credits.append(cn)
    return cn


def price_of(inv, sku):
    """The net unit price and VAT exemption of SKU on the invoice."""
    for line in inv.lines:
        if line.sku == sku:
            return line.unit_price, line.vat_exempt
    raise BooksError("%s was not on %s" % (sku, inv.number))


def totals(books, cn):
    """(net, vat, gross) of a credit note, positive amounts."""
    inv = books.invoice(cn.invoice)
    net = money(0)
    vat = money(0)
    for x in cn.lines:
        price, exempt = price_of(inv, x.sku)
        line_net = money(price * x.qty)
        net += line_net
        vat += vat_on(line_net, exempt)
    return net, vat, net + vat
