"""Test helpers: a throwaway copy of the sample books, and the tool run as
a command, with the business date fixed."""

import io
import os
import shutil
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
sys.path.insert(0, PROJECT)

from hcbooks.cli import main  # noqa: E402
from hcbooks.store import Books  # noqa: E402

TODAY = "2026-03-31"


class BooksCase(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="hcbooks-test-")
        self.books_dir = os.path.join(self.tmp, "books")
        shutil.copytree(os.path.join(PROJECT, "books"), self.books_dir)
        self._old_today = os.environ.get("HC_TODAY")
        os.environ["HC_TODAY"] = TODAY

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)
        if self._old_today is None:
            os.environ.pop("HC_TODAY", None)
        else:
            os.environ["HC_TODAY"] = self._old_today

    def books(self):
        return Books.load(self.books_dir)

    def run_cli(self, *args):
        """(exit code, stdout, stderr) of the tool run on the copy."""
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            code = main(["--books", self.books_dir] + list(args))
        return code, out.getvalue(), err.getvalue()
