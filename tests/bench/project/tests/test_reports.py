import json
import unittest

from helpers import BooksCase
from hcbooks import reports


class ReportTest(BooksCase):
    def test_march(self):
        rep = reports.monthly(self.books(), "2026-03")
        self.assertEqual((rep["invoices"], rep["credit_notes"]), (3, 1))
        self.assertEqual((rep["net"], rep["vat"], rep["gross"]), ("323.29", "62.26", "385.55"))

    def test_void_invoices_are_left_out(self):
        rep = reports.monthly(self.books(), "2026-02")
        self.assertEqual(rep["invoices"], 3)

    def test_bad_month(self):
        with self.assertRaises(ValueError):
            reports.monthly(self.books(), "March")

    def test_json_from_the_command_line_is_stable(self):
        code, out, err = self.run_cli("report", "2026-03", "--json")
        self.assertEqual(code, 0, err)
        self.assertEqual(json.loads(out)["gross"], "385.55")
        self.assertEqual(out, self.run_cli("report", "2026-03", "--json")[1])


if __name__ == "__main__":
    unittest.main()
