"""The shop's records: customers, products, invoices, credit notes, stock moves.

Amounts are Decimal in memory and strings ("12.50") in the books' files.
"""

from dataclasses import dataclass, field

from .money import money, text


@dataclass
class Customer:
    code: str
    name: str
    trade: bool = False  # a trade customer buys to resell, at the trade discount

    @classmethod
    def from_dict(cls, d):
        return cls(code=d["code"], name=d["name"], trade=bool(d.get("trade", False)))

    def to_dict(self):
        return {"code": self.code, "name": self.name, "trade": self.trade}


@dataclass
class Product:
    sku: str
    name: str
    category: str
    price: object  # Decimal, the net unit price
    vat_exempt: bool = False
    reorder_at: int = 0

    @classmethod
    def from_dict(cls, d):
        return cls(
            sku=d["sku"],
            name=d["name"],
            category=d["category"],
            price=money(d["price"]),
            vat_exempt=bool(d.get("vat_exempt", False)),
            reorder_at=int(d.get("reorder_at", 0)),
        )

    def to_dict(self):
        return {
            "sku": self.sku,
            "name": self.name,
            "category": self.category,
            "price": text(self.price),
            "vat_exempt": self.vat_exempt,
            "reorder_at": self.reorder_at,
        }


@dataclass
class Line:
    sku: str
    qty: int
    unit_price: object  # Decimal, net, after any discount
    vat_exempt: bool = False

    @classmethod
    def from_dict(cls, d):
        return cls(
            sku=d["sku"],
            qty=int(d["qty"]),
            unit_price=money(d["unit_price"]),
            vat_exempt=bool(d.get("vat_exempt", False)),
        )

    def to_dict(self):
        return {
            "sku": self.sku,
            "qty": self.qty,
            "unit_price": text(self.unit_price),
            "vat_exempt": self.vat_exempt,
        }


@dataclass
class Invoice:
    number: str
    customer: str
    issued: str  # ISO date, YYYY-MM-DD
    lines: list = field(default_factory=list)
    status: str = "open"  # open, paid or void

    @classmethod
    def from_dict(cls, d):
        return cls(
            number=d["number"],
            customer=d["customer"],
            issued=d["issued"],
            lines=[Line.from_dict(x) for x in d.get("lines", [])],
            status=d.get("status", "open"),
        )

    def to_dict(self):
        return {
            "number": self.number,
            "customer": self.customer,
            "issued": self.issued,
            "lines": [x.to_dict() for x in self.lines],
            "status": self.status,
        }


@dataclass
class CreditLine:
    sku: str
    qty: int

    def to_dict(self):
        return {"sku": self.sku, "qty": self.qty}


@dataclass
class CreditNote:
    number: str
    invoice: str
    issued: str
    lines: list = field(default_factory=list)  # CreditLine

    @classmethod
    def from_dict(cls, d):
        return cls(
            number=d["number"],
            invoice=d["invoice"],
            issued=d["issued"],
            lines=[CreditLine(sku=x["sku"], qty=int(x["qty"])) for x in d.get("lines", [])],
        )

    def to_dict(self):
        return {
            "number": self.number,
            "invoice": self.invoice,
            "issued": self.issued,
            "lines": [x.to_dict() for x in self.lines],
        }


@dataclass
class StockMove:
    date: str
    sku: str
    qty: int  # positive in, negative out
    reason: str = ""

    @classmethod
    def from_dict(cls, d):
        return cls(date=d["date"], sku=d["sku"], qty=int(d["qty"]), reason=d.get("reason", ""))

    def to_dict(self):
        return {"date": self.date, "sku": self.sku, "qty": self.qty, "reason": self.reason}
