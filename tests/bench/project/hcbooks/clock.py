"""The business date. The tool never reads the computer's calendar: the
date is HC_TODAY when set (YYYY-MM-DD), else the books' business_date, so
the same books give the same answers on any day."""

import datetime
import os


def today(config):
    value = os.environ.get("HC_TODAY") or config.get("business_date")
    if not value:
        raise ValueError("no business date: set business_date in config.json or HC_TODAY")
    return parse(value)


def parse(value):
    try:
        return datetime.date.fromisoformat(value)
    except ValueError:
        raise ValueError("not a date (YYYY-MM-DD): %r" % value)


def month_of(iso_date):
    """'2026-03-14' -> '2026-03'."""
    return iso_date[:7]
