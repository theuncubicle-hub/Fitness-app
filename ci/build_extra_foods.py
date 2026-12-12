#!/usr/bin/env python3
"""Adds more foods to the app's built-in food database (barcodes.sqlite from build_barcodes.py).

Usage:
  python3 ci/build_extra_foods.py barcodes.sqlite [off.csv.gz] [menustat.csv]

1. Open Food Facts (ODbL, https://openfoodfacts.org): US grocery products with nutrition facts that
   USDA's list doesn't already have. Added to table b with src = 'off'.
2. MenuStat (NYC Health Department, public data): menu items from large US chain restaurants.
   Stored in table r, newest year per item, with its own name index (table rs).

Each source is optional: if a download fails, the database keeps what it has and the build goes on.
Open Food Facts data stays under the ODbL. This script is the published way to rebuild the merged
database from the original sources.
"""
import csv
import gzip
import io
import os
import re
import sqlite3
import sys
import urllib.request

OFF_URLS = [
    "https://static.openfoodfacts.org/data/en.openfoodfacts.org.products.csv.gz",
]
MENUSTAT_URLS = [
    "https://data.cityofnewyork.us/api/views/qgc5-ecnb/rows.csv?accessType=DOWNLOAD",
    "https://data.cityofnewyork.us/api/v3/views/qgc5-ecnb/export.csv?accessType=DOWNLOAD",
]
UA = {"User-Agent": "BalanceApp-build/1.0 (food database build; github.com/theuncubicle-hub/fitness-app)"}
csv.field_size_limit(10**9)


def download(urls, dest):
    for url in urls:
        try:
            print("downloading", url)
            req = urllib.request.Request(url, headers=UA)
            with urllib.request.urlopen(req, timeout=1800) as r, open(dest, "wb") as out:
                while True:
                    chunk = r.read(1 << 20)
                    if not chunk:
                        break
                    out.write(chunk)
            if os.path.getsize(dest) > 1000:
                return dest
        except Exception as e:  # noqa: BLE001
            print("  failed:", e)
    return None


def tidy(s, limit=120):
    s = " ".join((s or "").split())
    if s and s.upper() == s and any(ch.isalpha() for ch in s):
        s = s.title()
        s = re.sub(r"'S\b", "'s", s)
    return s[:limit]


def num(v):
    try:
        x = float(v)
    except (TypeError, ValueError):
        return None
    return x if x == x else None  # drop NaN


def plausible(kcal, p, c, f):
    """Reject rows with impossible numbers (typos in crowd data)."""
    if kcal is None or not (0 <= kcal <= 900):
        return False
    for v in (p, c, f):
        if v is not None and not (0 <= v <= 100):
            return False
    known = [v for v in (p, c, f) if v is not None]
    if len(known) == 3 and p + c + f > 105:
        return False
    if len(known) == 3 and kcal > 0:
        # energy from macros should be in the same ballpark as the stated calories
        est = 4 * p + 4 * c + 9 * f
        if est > 0 and not (0.5 <= kcal / est <= 1.6) and abs(kcal - est) > 40:
            return False
    return True


# --- Open Food Facts ---------------------------------------------------------

def ensure_src(db):
    cols = {r[1] for r in db.execute("PRAGMA table_info(b)")}
    if "src" not in cols:
        db.execute("ALTER TABLE b ADD COLUMN src TEXT")
    db.execute("UPDATE b SET src = 'usda' WHERE src IS NULL")
    db.commit()


def add_off(db, path):
    existing = set(r[0] for r in db.execute("SELECT upc FROM b"))
    print("USDA products:", len(existing))
    added = 0
    batch = []
    with gzip.open(path, "rt", encoding="utf-8", errors="replace", newline="") as fh:
        reader = csv.DictReader(fh, delimiter="\t")
        need = {"code", "product_name", "energy-kcal_100g"}
        if not need.issubset(reader.fieldnames or []):
            print("Open Food Facts columns changed; skipping. Have:", (reader.fieldnames or [])[:20])
            return 0
        for r in reader:
            tags = r.get("countries_tags") or ""
            if "en:united-states" not in tags:
                continue
            code = re.sub(r"\D", "", r.get("code") or "")
            if not (8 <= len(code) <= 14):
                continue
            upc = int(code)
            if upc in existing:
                continue
            name = tidy(r.get("product_name"))
            if len(name) < 2:
                continue
            kcal = num(r.get("energy-kcal_100g"))
            p, c, f = num(r.get("proteins_100g")), num(r.get("carbohydrates_100g")), num(r.get("fat_100g"))
            if not plausible(kcal, p, c, f):
                continue
            fib, sug = num(r.get("fiber_100g")), num(r.get("sugars_100g"))
            na = num(r.get("sodium_100g"))
            na = na * 1000 if na is not None else None  # g -> mg
            brand = tidy((r.get("brands") or "").split(",")[0], 60)
            grams = num(r.get("serving_quantity"))
            if grams is not None and not (0 < grams <= 2000):
                grams = None
            label = " ".join((r.get("serving_size") or "").split())[:60] or None
            vals = [None if v is None else round(v, 2) for v in (kcal, p, c, f, fib, sug, na)]
            batch.append((upc, name, brand, label, grams, *vals, "off"))
            existing.add(upc)
            if len(batch) >= 20000:
                db.executemany("INSERT INTO b VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)", batch)
                added += len(batch)
                batch = []
    if batch:
        db.executemany("INSERT INTO b VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)", batch)
        added += len(batch)
    db.execute("UPDATE b SET src = 'usda' WHERE src IS NULL")
    db.commit()
    print("Open Food Facts products added:", added)
    return added


# --- MenuStat ----------------------------------------------------------------

def pick(row, *names):
    for n in names:
        if n in row and row[n] not in (None, ""):
            return row[n]
    return None


def add_menustat(db, path):
    db.execute("DROP TABLE IF EXISTS r")
    db.execute("CREATE TABLE r(id INTEGER PRIMARY KEY, restaurant TEXT, name TEXT, label TEXT, grams REAL,"
               " kcal REAL, p REAL, c REAL, f REAL, fib REAL, sug REAL, na REAL, year INTEGER)")
    best = {}
    with open(path, encoding="utf-8", errors="replace", newline="") as fh:
        reader = csv.DictReader(fh)
        # normalise headers: "Item_Name" / "item name" -> "item_name"
        keys = {k: re.sub(r"[^a-z0-9]+", "_", k.lower()).strip("_") for k in (reader.fieldnames or [])}
        print("MenuStat columns:", sorted(keys.values())[:40])
        for raw in reader:
            row = {keys[k]: v for k, v in raw.items() if k in keys}
            rest = tidy(pick(row, "restaurant", "restaurant_name"), 60)
            name = tidy(pick(row, "item_name", "menu_item", "item"), 120)
            if not rest or not name:
                continue
            kcal = num(pick(row, "calories", "energy"))
            if kcal is None or not (0 <= kcal <= 4000):
                continue
            year = int(num(pick(row, "year", "data_year")) or 0)
            p = num(pick(row, "protein", "protein_g"))
            c = num(pick(row, "carbohydrates", "total_carbohydrates", "carbohydrates_g"))
            f = num(pick(row, "total_fat", "fat", "total_fat_g"))
            fib = num(pick(row, "dietary_fiber", "fiber", "dietary_fiber_g"))
            sug = num(pick(row, "sugar", "sugars", "sugar_g"))
            na = num(pick(row, "sodium", "sodium_mg"))
            size = num(pick(row, "serving_size"))
            unit = (pick(row, "serving_size_unit") or "").strip().lower()
            grams = size if size and unit in ("g", "ml", "grams", "milliliters") else None
            label = f"1 item ({size:g} {unit})" if size and unit else "1 item"
            key = (rest.lower(), name.lower())
            if key not in best or year >= best[key][-1]:
                # MenuStat values are per item as served, not per 100 g
                best[key] = (rest, name, label, grams, kcal, p, c, f, fib, sug, na, year)
    db.executemany("INSERT INTO r(restaurant, name, label, grams, kcal, p, c, f, fib, sug, na, year)"
                   " VALUES (?,?,?,?,?,?,?,?,?,?,?,?)", list(best.values()))
    db.execute("DROP TABLE IF EXISTS rs")
    db.execute("CREATE VIRTUAL TABLE rs USING fts5(name, restaurant, content='r', content_rowid='id',"
               " tokenize='porter unicode61 remove_diacritics 2')")
    db.execute("INSERT INTO rs(rs) VALUES('rebuild')")
    db.commit()
    print("MenuStat restaurant items:", len(best))
    return len(best)


def main():
    out = sys.argv[1]
    off = sys.argv[2] if len(sys.argv) > 2 else None
    menu = sys.argv[3] if len(sys.argv) > 3 else None
    db = sqlite3.connect(out)
    ensure_src(db)  # the app reads this column, so it must exist even if a download fails
    if not off:
        off = download(OFF_URLS, "/tmp/off.csv.gz")
    if off:
        try:
            add_off(db, off)
        except Exception as e:  # noqa: BLE001
            print("Open Food Facts step failed, keeping USDA only:", e)
            db.rollback()
    if not menu:
        menu = download(MENUSTAT_URLS, "/tmp/menustat.csv")
    if menu:
        try:
            add_menustat(db, menu)
        except Exception as e:  # noqa: BLE001
            print("MenuStat step failed:", e)
            db.rollback()
    # Rebuild the grocery name index so new products are searchable.
    if db.execute("SELECT 1 FROM sqlite_master WHERE name = 's'").fetchone():
        db.execute("INSERT INTO s(s) VALUES('rebuild')")
        db.execute("INSERT INTO s(s) VALUES('optimize')")
    db.commit()
    db.execute("VACUUM")
    db.close()
    print(f"final size {os.path.getsize(out) / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
