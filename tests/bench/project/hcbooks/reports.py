"""The monthly sales report: what was invoiced in a month, less what was
credited in it, by product category, with VAT apart."""

import os
import sys

from . import credits, invoices
from .clock import month_of
from .money import fmt, money, text, vat_on

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "vendor"))
import tinytable  # noqa: E402  (vendored; see vendor/tinytable)


def _check_month(month):
    if len(month) != 7 or month[4] != "-" or not (month[:4] + month[5:]).isdigit():
        raise ValueError("a month is YYYY-MM, such as 2026-03, not %r" % month)


def monthly(books, month):
    """The report for MONTH (YYYY-MM) as a dict of plain values."""
    _check_month(month)
    cats = {}

    def add(category, net, vat, sign):
        c = cats.setdefault(category, {"net": money(0), "vat": money(0)})
        c["net"] += sign * net
        c["vat"] += sign * vat

    count = 0
    for inv in books.invoices:
        if inv.status == "void" or month_of(inv.issued) != month:
            continue
        count += 1
        for line in inv.lines:
            net = invoices.line_net(line)
            add(books.product(line.sku).category, net, vat_on(net, line.vat_exempt), 1)

    ncredits = 0
    for cn in books.credits:
        if month_of(cn.issued) != month:
            continue
        ncredits += 1
        inv = books.invoice(cn.invoice)
        for x in cn.lines:
            price, exempt = credits.price_of(inv, x.sku)
            net = money(price * x.qty)
            add(books.product(x.sku).category, net, vat_on(net, exempt), -1)

    rows = []
    total_net = money(0)
    total_vat = money(0)
    for name in sorted(cats):
        c = cats[name]
        rows.append({"category": name, "net": text(c["net"]), "vat": text(c["vat"]), "gross": text(c["net"] + c["vat"])})
        total_net += c["net"]
        total_vat += c["vat"]
    return {
        "month": month,
        "invoices": count,
        "credit_notes": ncredits,
        "categories": rows,
        "net": text(total_net),
        "vat": text(total_vat),
        "gross": text(total_net + total_vat),
    }


def render(report):
    """The report as a table for people."""
    rows = [[r["category"], fmt(r["net"]), fmt(r["vat"]), fmt(r["gross"])] for r in report["categories"]]
    rows.append(["Total", fmt(report["net"]), fmt(report["vat"]), fmt(report["gross"])])
    title = "Sales for %s: %d invoices, %d credit notes" % (report["month"], report["invoices"], report["credit_notes"])
    right = tinytable.RIGHT
    return tinytable.render(["Category", "Net", "VAT", "Gross"], rows, align=[tinytable.LEFT, right, right, right], title=title)
