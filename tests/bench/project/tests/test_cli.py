import json
import os
import unittest

from helpers import BooksCase


class CliTest(BooksCase):
    def test_dry_run_saves_nothing(self):
        path = os.path.join(self.books_dir, "invoices.json")
        with open(path) as f:
            before = f.read()
        code, out, err = self.run_cli("--dry-run", "invoice", "new", "WALK", "MUG-01:1")
        self.assertEqual(code, 0, err)
        self.assertIn("nothing was saved", out)
        with open(path) as f:
            self.assertEqual(f.read(), before)

    def test_new_invoice_is_saved(self):
        code, out, err = self.run_cli("invoice", "new", "WALK", "MUG-01:1")
        self.assertEqual(code, 0, err)
        self.assertIn("HC-2026-0011", out)
        self.assertEqual(self.books().invoice("HC-2026-0011").customer, "WALK")

    def test_show_json(self):
        code, out, err = self.run_cli("show", "HC-2026-0007", "--json")
        self.assertEqual(code, 0, err)
        data = json.loads(out)
        self.assertEqual((data["status"], data["due"], data["gross"]), ("open", "2026-03-28", "235.63"))

    def test_unknown_customer_is_an_error(self):
        code, out, err = self.run_cli("invoice", "new", "NOPE", "MUG-01:1")
        self.assertEqual(code, 1)
        self.assertIn("no customer NOPE", err)


if __name__ == "__main__":
    unittest.main()
