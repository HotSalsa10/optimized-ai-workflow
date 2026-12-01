"""The books: a folder of JSON files, read whole and written whole.

A save writes each file to a temporary name beside it and renames it into
place, so a crash never leaves half a file. With dry_run set, save does
nothing: the command's result is shown and the books stay as they were.
"""

import json
import os

from .model import CreditNote, Customer, Invoice, Product, StockMove

FILES = ("config", "customers", "products", "invoices", "credits", "stock")


class BooksError(Exception):
    pass


class Books:
    def __init__(self, folder, dry_run=False):
        self.folder = folder
        self.dry_run = dry_run
        self.config = {}
        self.customers = {}
        self.products = {}
        self.invoices = []
        self.credits = []
        self.opening = {}
        self.moves = []

    # --- reading ---

    def _read(self, name):
        path = os.path.join(self.folder, name + ".json")
        try:
            with open(path, encoding="utf-8") as f:
                return json.load(f)
        except FileNotFoundError:
            raise BooksError("the books have no %s.json in %s" % (name, self.folder))
        except json.JSONDecodeError as e:
            raise BooksError("%s.json cannot be read: %s" % (name, e))

    @classmethod
    def load(cls, folder, dry_run=False):
        b = cls(folder, dry_run=dry_run)
        b.config = b._read("config")
        b.customers = {c.code: c for c in map(Customer.from_dict, b._read("customers"))}
        b.products = {p.sku: p for p in map(Product.from_dict, b._read("products"))}
        b.invoices = [Invoice.from_dict(x) for x in b._read("invoices")]
        b.credits = [CreditNote.from_dict(x) for x in b._read("credits")]
        stock = b._read("stock")
        b.opening = {k: int(v) for k, v in stock.get("opening", {}).items()}
        b.moves = [StockMove.from_dict(x) for x in stock.get("moves", [])]
        return b

    # --- lookups ---

    def customer(self, code):
        if code not in self.customers:
            raise BooksError("no customer %s" % code)
        return self.customers[code]

    def product(self, sku):
        if sku not in self.products:
            raise BooksError("no product %s" % sku)
        return self.products[sku]

    def invoice(self, number):
        for inv in self.invoices:
            if inv.number == number:
                return inv
        raise BooksError("no invoice %s" % number)

    def credit(self, number):
        for cn in self.credits:
            if cn.number == number:
                return cn
        raise BooksError("no credit note %s" % number)

    # --- writing ---

    def _write(self, name, data):
        path = os.path.join(self.folder, name + ".json")
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2, sort_keys=True)
            f.write("\n")
        os.replace(tmp, path)

    def save(self):
        if self.dry_run:
            return False
        self._write("customers", [c.to_dict() for c in self.customers.values()])
        self._write("products", [p.to_dict() for p in self.products.values()])
        self._write("invoices", [i.to_dict() for i in self.invoices])
        self._write("credits", [c.to_dict() for c in self.credits])
        self._write(
            "stock",
            {"opening": dict(sorted(self.opening.items())), "moves": [m.to_dict() for m in self.moves]},
        )
        return True
