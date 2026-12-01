import datetime
import unittest

from helpers import BooksCase
from hcbooks import credits, invoices, stock
from hcbooks.store import BooksError


class InvoiceTest(BooksCase):
    def test_numbers_follow_on_within_the_year(self):
        b = self.books()
        inv = invoices.create(b, "WALK", [("MUG-01", 1)], datetime.date(2026, 3, 31))
        self.assertEqual(inv.number, "HC-2026-0011")
        inv = invoices.create(b, "WALK", [("MUG-01", 1)], datetime.date(2027, 1, 2))
        self.assertEqual(inv.number, "HC-2027-0001")

    def test_trade_customers_get_the_trade_discount(self):
        b = self.books()
        inv = invoices.create(b, "PEBB", [("MUG-01", 2)], datetime.date(2026, 3, 31))
        self.assertEqual(str(inv.lines[0].unit_price), "12.60")

    def test_totals(self):
        b = self.books()
        net, vat, gross = invoices.totals(b.invoice("HC-2026-0008"))
        self.assertEqual((str(net), str(vat), str(gross)), ("25.99", "2.80", "28.79"))

    def test_cannot_sell_more_than_in_stock(self):
        b = self.books()
        with self.assertRaises(BooksError):
            invoices.create(b, "WALK", [("PRT-05", 99)], datetime.date(2026, 3, 31))

    def test_due_date_and_overdue(self):
        b = self.books()
        inv = b.invoice("HC-2026-0007")
        self.assertEqual(invoices.due_date(b, inv).isoformat(), "2026-03-28")
        self.assertTrue(invoices.overdue(b, inv, datetime.date(2026, 3, 31)))

    def test_a_credited_invoice_cannot_be_voided(self):
        b = self.books()
        with self.assertRaises(BooksError):
            invoices.void(b, "HC-2026-0009")


class CreditAndStockTest(BooksCase):
    def test_credit_returns_stock(self):
        b = self.books()
        before = stock.level(b, "CSH-04")
        credits.create(b, "HC-2026-0009", [("CSH-04", 1)], datetime.date(2026, 3, 31))
        self.assertEqual(stock.level(b, "CSH-04"), before + 1)

    def test_cannot_credit_more_than_was_invoiced(self):
        b = self.books()
        with self.assertRaises(BooksError):
            credits.create(b, "HC-2026-0009", [("TEA-03", 7)], datetime.date(2026, 3, 31))


if __name__ == "__main__":
    unittest.main()
