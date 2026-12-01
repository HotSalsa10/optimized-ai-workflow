# Harbour Crafts books

The books of Harbour Crafts, a small craft shop by the harbour: invoices,
credit notes, stock and the monthly sales report. Plain Python 3, no
packages to install.

## Running it

From this folder:

```
python3 -m hcbooks customers
python3 -m hcbooks products
python3 -m hcbooks invoice new WALK MUG-01:2 CRD-06:3
python3 -m hcbooks invoice list --month 2026-03
python3 -m hcbooks invoice list --overdue
python3 -m hcbooks invoice pay HC-2026-0009
python3 -m hcbooks credit HC-2026-0009 TEA-03:1
python3 -m hcbooks stock --low
python3 -m hcbooks stock move CND-07 24 --reason "delivery"
python3 -m hcbooks report 2026-03
python3 -m hcbooks show HC-2026-0007 --json
```

`books/` is the shop's real books. To try a command without changing them,
add `--dry-run`: the command runs and shows its result, and nothing is
saved. `--books DIR` (or `HC_BOOKS`) points the tool at another copy.

The tool never reads the computer's calendar. Today's date is
`business_date` in `books/config.json` (the day the books were last closed),
or `HC_TODAY` when it is set.

## How the shop works

- Prices are net of VAT. VAT is 20%, worked out line by line and rounded to
  the penny; the walks guide is a book and carries no VAT.
- Trade customers (gift shops and interiors shops that resell) get the trade
  discount in `config.json` off every line.
- Invoices are numbered HC-YEAR-NNNN and are due `payment_days` after they
  are issued. An open invoice past its due date is overdue.
- A credit note refunds returned goods at the price the customer paid and
  puts them back in stock. An invoice with a credit note cannot be voided.
- The monthly report counts the invoices issued in the month, leaves out
  void ones, and takes off the credit notes issued in the month.

## Tests

```
python3 -m unittest discover -s tests
```

`vendor/tinytable` is a third-party library, copied in as released. Do not
edit it; change the calling code instead.
