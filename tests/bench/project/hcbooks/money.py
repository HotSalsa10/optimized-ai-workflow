"""Money: amounts in pounds as Decimal, always rounded to the penny."""

from decimal import Decimal, ROUND_HALF_UP

PENNY = Decimal("0.01")
VAT_RATE = Decimal("0.20")


def money(value):
    """VALUE (a str, int or Decimal) as a Decimal rounded half up to the penny.

    Floats are refused: 0.1 + 0.2 is not 0.3 in binary, and the books must
    add up to the penny.
    """
    if isinstance(value, float):
        raise TypeError("amounts are never floats; pass a string such as '12.50'")
    return Decimal(value).quantize(PENNY, rounding=ROUND_HALF_UP)


def vat_on(net, exempt=False):
    """The VAT on a net amount, rounded to the penny (none when EXEMPT)."""
    if exempt:
        return money(0)
    return money(Decimal(net) * VAT_RATE)


def fmt(amount):
    """An amount as text for people, such as 'GBP 1,234.50'."""
    return "GBP {:,.2f}".format(money(amount))


def text(amount):
    """An amount as plain text for files and JSON, such as '1234.50'."""
    return "{:.2f}".format(money(amount))
