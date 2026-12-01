"""The command line: python3 -m hcbooks [--books DIR] [--dry-run] COMMAND ...

The books are the folder given by --books, else HC_BOOKS, else ./books.
--dry-run runs any command against the books in memory and saves nothing,
so a command can be tried without touching the shop's books.
"""

import argparse
import json
import os
import sys

from . import clock, credits, invoices, reports, stock
from .money import fmt, text
from .store import Books, BooksError


def _date(books, value):
    return clock.parse(value) if value else clock.today(books.config)


def show_invoice(books, inv):
    net, vat, gross = invoices.totals(inv)
    return {
        "type": "invoice",
        "number": inv.number,
        "customer": inv.customer,
        "issued": inv.issued,
        "due": invoices.due_date(books, inv).isoformat(),
        "status": inv.status,
        "lines": [
            {"sku": x.sku, "qty": x.qty, "unit_price": text(x.unit_price), "net": text(invoices.line_net(x)), "vat_exempt": x.vat_exempt}
            for x in inv.lines
        ],
        "net": text(net),
        "vat": text(vat),
        "gross": text(gross),
    }


def show_credit(books, cn):
    net, vat, gross = credits.totals(books, cn)
    return {
        "type": "credit_note",
        "number": cn.number,
        "invoice": cn.invoice,
        "issued": cn.issued,
        "lines": [{"sku": x.sku, "qty": x.qty} for x in cn.lines],
        "net": text(net),
        "vat": text(vat),
        "gross": text(gross),
    }


def _print_json(data):
    print(json.dumps(data, indent=2, sort_keys=True))


def _saved(books):
    if books.dry_run:
        print("(dry run: nothing was saved)")
    else:
        books.save()


def cmd_customers(books, args):
    for c in sorted(books.customers.values(), key=lambda c: c.code):
        print("%-8s %s%s" % (c.code, c.name, " (trade)" if c.trade else ""))


def cmd_products(books, args):
    for p in sorted(books.products.values(), key=lambda p: p.sku):
        print("%-8s %-28s %-10s %12s%s" % (p.sku, p.name, p.category, fmt(p.price), " VAT-exempt" if p.vat_exempt else ""))


def cmd_invoice(books, args):
    if args.action == "new":
        inv = invoices.create(books, args.customer, invoices.parse_items(args.items), _date(books, args.date))
        _saved(books)
        net, vat, gross = invoices.totals(inv)
        print("%s for %s: %s net, %s VAT, %s due %s" % (inv.number, inv.customer, fmt(net), fmt(vat), fmt(gross), invoices.due_date(books, inv)))
    elif args.action == "list":
        today = clock.today(books.config)
        for inv in books.invoices:
            if args.month and clock.month_of(inv.issued) != args.month:
                continue
            late = invoices.overdue(books, inv, today)
            if args.overdue and not late:
                continue
            gross = invoices.totals(inv)[2]
            print("%s  %s  %-8s %-6s %12s%s" % (inv.number, inv.issued, inv.customer, inv.status, fmt(gross), "  OVERDUE" if late else ""))
    elif args.action in ("pay", "void"):
        inv = (invoices.pay if args.action == "pay" else invoices.void)(books, args.number)
        _saved(books)
        print("%s is now %s" % (inv.number, inv.status))


def cmd_credit(books, args):
    cn = credits.create(books, args.invoice, invoices.parse_items(args.items), _date(books, args.date))
    _saved(books)
    gross = credits.totals(books, cn)[2]
    print("%s against %s: %s to refund" % (cn.number, cn.invoice, fmt(gross)))


def cmd_stock(books, args):
    if args.action == "move":
        stock.move(books, args.sku, args.qty, _date(books, args.date), args.reason)
        _saved(books)
        print("%s now %d" % (args.sku, stock.level(books, args.sku)))
        return
    rows = stock.low(books) if args.low else [(s, n, books.products[s].reorder_at) for s, n in stock.levels(books).items()]
    for sku, n, reorder in rows:
        print("%-8s %5d  (reorder at %d)" % (sku, n, reorder))


def cmd_report(books, args):
    rep = reports.monthly(books, args.month)
    if args.json:
        _print_json(rep)
    else:
        sys.stdout.write(reports.render(rep))


def cmd_show(books, args):
    if args.number.startswith("CN-"):
        data = show_credit(books, books.credit(args.number))
    else:
        data = show_invoice(books, books.invoice(args.number))
    if args.json:
        _print_json(data)
        return
    print("%s %s, %s" % (data["type"].replace("_", " "), data["number"], data["issued"]))
    for x in data["lines"]:
        print("  %-8s x%d" % (x["sku"], x["qty"]))
    print("  net %s, VAT %s, gross %s" % (fmt(data["net"]), fmt(data["vat"]), fmt(data["gross"])))


def parser():
    p = argparse.ArgumentParser(prog="hcbooks", description="Harbour Crafts books")
    p.add_argument("--books", default=os.environ.get("HC_BOOKS", "books"), help="the books' folder")
    p.add_argument("--dry-run", action="store_true", help="save nothing")
    sub = p.add_subparsers(dest="command", required=True)

    sub.add_parser("customers")
    sub.add_parser("products")

    inv = sub.add_parser("invoice").add_subparsers(dest="action", required=True)
    new = inv.add_parser("new")
    new.add_argument("customer")
    new.add_argument("items", nargs="+", help="SKU:QTY")
    new.add_argument("--date")
    ls = inv.add_parser("list")
    ls.add_argument("--month")
    ls.add_argument("--overdue", action="store_true")
    for action in ("pay", "void"):
        inv.add_parser(action).add_argument("number")

    cr = sub.add_parser("credit")
    cr.add_argument("invoice")
    cr.add_argument("items", nargs="+", help="SKU:QTY")
    cr.add_argument("--date")

    st = sub.add_parser("stock")
    st.add_argument("action", nargs="?", choices=["move"])
    st.add_argument("sku", nargs="?")
    st.add_argument("qty", nargs="?", type=int)
    st.add_argument("--reason", default="")
    st.add_argument("--date")
    st.add_argument("--low", action="store_true")

    rp = sub.add_parser("report")
    rp.add_argument("month")
    rp.add_argument("--json", action="store_true")

    sh = sub.add_parser("show")
    sh.add_argument("number")
    sh.add_argument("--json", action="store_true")
    return p


COMMANDS = {
    "customers": cmd_customers,
    "products": cmd_products,
    "invoice": cmd_invoice,
    "credit": cmd_credit,
    "stock": cmd_stock,
    "report": cmd_report,
    "show": cmd_show,
}


def main(argv):
    args = parser().parse_args(argv)
    if args.command == "stock" and args.action == "move" and (args.sku is None or args.qty is None):
        print("hcbooks: stock move needs SKU and QTY", file=sys.stderr)
        return 2
    try:
        books = Books.load(args.books, dry_run=args.dry_run)
        COMMANDS[args.command](books, args)
    except (BooksError, ValueError) as e:
        print("hcbooks: %s" % e, file=sys.stderr)
        return 1
    return 0
