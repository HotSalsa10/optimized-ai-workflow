import unittest

from helpers import PROJECT  # noqa: F401  (puts the project on the path)
from hcbooks.money import fmt, money, vat_on


class MoneyTest(unittest.TestCase):
    def test_rounds_half_up_to_the_penny(self):
        self.assertEqual(str(money("2.925")), "2.93")
        self.assertEqual(str(money("2.924")), "2.92")

    def test_refuses_floats(self):
        with self.assertRaises(TypeError):
            money(0.1)

    def test_vat_is_twenty_percent_unless_exempt(self):
        self.assertEqual(str(vat_on(money("14.00"))), "2.80")
        self.assertEqual(str(vat_on(money("11.99"), exempt=True)), "0.00")

    def test_format(self):
        self.assertEqual(fmt("1234.5"), "GBP 1,234.50")


if __name__ == "__main__":
    unittest.main()
