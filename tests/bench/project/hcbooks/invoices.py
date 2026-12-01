"""Invoices: numbering, lines, totals, due dates, paying and voiding."""

import datetime
from decimal import Decimal

from .clock import parse
from .model import Invoice, Line
from .money import money, vat_on
from .store import BooksError


def parse_items(words):
    """['MUG-01:2', 'TEA-02:1'] -> [('MUG-01', 2), ('TEA-02', 1)]."""
    items = []
    for w in words:
        sku, sep, qty = w.partition(":")
        if not sep or not sku:
            raise BooksError("an item is SKU:QTY, such as MUG-01:2, not %r" % w)
        try:
            n = int(qty)
        except ValueError:
            raise BooksError("the quantity in %r is not a whole number" % w)
        if n <= 0:
            raise BooksError("the quantity in %r must be at least 1" % w)
        items.append((sku, n))
    return items


def next_number(books, year):
    """The next invoice number for YEAR: HC-2026-0001, HC-2026-0002, ..."""
    prefix = "HC-%d-" % year
    used = [int(i.number[len(prefix):]) for i in books.invoices if i.number.startswith(prefix)]
    return "%s%04d" % (prefix, max(used, default=0) + 1)


def unit_price(books, customer, product):
    """The net unit price this customer pays: the list price, less the
    trade discount for a trade customer."""
    price = product.price
    if customer.trade:
        rate = Decimal(books.config.get("trade_discount", "0"))
        price = money(price * (1 - rate))
    return price


def create(books, customer_code, items, issued):
    """A new open invoice for CUSTOMER_CODE, dated ISSUED (a date)."""
    from .stock import level

    customer = books.customer(customer_code)
    if not items:
        raise BooksError("an invoice needs at least one item")
    lines = []
    for sku, qty in items:
        product = books.product(sku)
        have = level(books, sku)
        if qty > have:
            raise BooksError("only %d of %s in stock, %d asked for" % (have, sku, qty))
        lines.append(Line(sku=sku, qty=qty, unit_price=unit_price(books, customer, product), vat_exempt=product.vat_exempt))
    inv = Invoice(number=next_number(books, issued.year), customer=customer.code, issued=issued.isoformat(), lines=lines)
    books.invoices.append(inv)
    return inv


def line_net(line):
    return money(line.unit_price * line.qty)


def totals(inv):
    """(net, vat, gross) of an invoice; VAT is worked out line by line."""
    net = sum((line_net(x) for x in inv.lines), money(0))
    vat = sum((vat_on(line_net(x), x.vat_exempt) for x in inv.lines), money(0))
    return net, vat, net + vat


def due_date(books, inv):
    days = int(books.config.get("payment_days", 30))
    return parse(inv.issued) + datetime.timedelta(days=days)


def overdue(books, inv, today):
    return inv.status == "open" and today > due_date(books, inv)


def pay(books, number):
    inv = books.invoice(number)
    if inv.status != "open":
        raise BooksError("%s is %s, not open" % (number, inv.status))
    inv.status = "paid"
    return inv


def void(books, number):
    inv = books.invoice(number)
    if inv.status != "open":
        raise BooksError("only an open invoice can be voided; %s is %s" % (number, inv.status))
    if any(cn.invoice == number for cn in books.credits):
        raise BooksError("%s has a credit note; it cannot be voided" % number)
    inv.status = "void"
    return inv
