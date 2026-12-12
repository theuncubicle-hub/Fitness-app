#!/usr/bin/env python3
"""Builds the app's offline barcode database from USDA FoodData Central Branded Foods (public domain).

Usage:
  python3 ci/build_barcodes.py <output barcodes.sqlite> [local branded csv zip]

Table s: full-text search over b.name and b.brand (FTS5), so products can be found by name too.

Table b (one row per barcode, newest record wins):
  upc    INTEGER PRIMARY KEY  -- digits of the barcode as a number (leading zeros dropped, so UPC-A and EAN-13 match)
  name   TEXT, brand TEXT
  label  TEXT                 -- serving as printed, e.g. "1 cup (240 ml)"
  grams  REAL                 -- serving size in g (or ml)
  kcal, p, c, f, fib, sug, na  -- per 100 g; NULL when the label didn't list it
"""
import csv
import io
import os
import re
import sqlite3
import sys
import urllib.request
import zipfile

PAGE = "https://fdc.nal.usda.gov/download-datasets"
FALLBACKS = [
    "https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_branded_food_csv_2026-10-29.zip",
    "https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_branded_food_csv_2026-04-30.zip",
    "https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_branded_food_csv_2025-12-18.zip",
    "https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_branded_food_csv_2025-04-24.zip",
]
# nutrient_id -> column
NUT = {"1008": "kcal", "2047": "kcal_a", "2048": "kcal_b", "1003": "p", "1005": "c", "1004": "f",
       "1079": "fib", "2000": "sug", "1093": "na"}
COLS = ["kcal", "p", "c", "f", "fib", "sug", "na"]
csv.field_size_limit(10**9)


def get(url, dest):
    req = urllib.request.Request(url, headers={"User-Agent": "BalanceApp-build/1.0"})
    with urllib.request.urlopen(req, timeout=900) as r, open(dest, "wb") as out:
        while True:
            chunk = r.read(1 << 20)
            if not chunk:
                break
            out.write(chunk)


def find_url():
    urls = []
    try:
        req = urllib.request.Request(PAGE, headers={"User-Agent": "BalanceApp-build/1.0"})
        html = urllib.request.urlopen(req, timeout=60).read().decode("utf-8", "ignore")
        found = sorted(set(re.findall(r"FoodData_Central_branded_food_csv_\d{4}-\d{2}-\d{2}\.zip", html)), reverse=True)
        urls += ["https://fdc.nal.usda.gov/fdc-datasets/" + f for f in found]
    except Exception as e:  # noqa: BLE001
        print("download page not readable:", e)
    return urls + FALLBACKS


def tidy(s):
    s = " ".join((s or "").split())
    if s and s.upper() == s and any(ch.isalpha() for ch in s):
        s = s.title()
        s = re.sub(r"'S\b", "'s", s)
    return s[:120]


def member(z, name):
    for n in z.namelist():
        if n.endswith("/" + name) or n == name:
            return z.open(n)
    raise KeyError(name)


def rows(z, name):
    with member(z, name) as raw:
        yield from csv.DictReader(io.TextIOWrapper(raw, encoding="utf-8", newline=""))


def main():
    out = sys.argv[1]
    src = sys.argv[2] if len(sys.argv) > 2 else None
    if not src:
        src = "/tmp/branded.zip"
        for url in find_url():
            try:
                print("downloading", url)
                get(url, src)
                if zipfile.is_zipfile(src):
                    break
            except Exception as e:  # noqa: BLE001
                print("  failed:", e)
        else:
            sys.exit("Could not download USDA Branded Foods")

    z = zipfile.ZipFile(src)
    print("members:", [n for n in z.namelist() if n.endswith(".csv")])

    branded = {}  # fdc_id -> (upc, brand, label, grams, modified)
    for r in rows(z, "branded_food.csv"):
        upc = re.sub(r"\D", "", r.get("gtin_upc") or "")
        if len(upc) < 8 or len(upc) > 14:
            continue
        if (r.get("discontinued_date") or "").strip():
            continue
        if (r.get("market_country") or "United States") not in ("United States", ""):
            continue
        unit = (r.get("serving_size_unit") or "").lower()
        try:
            size = float(r.get("serving_size") or 0)
        except ValueError:
            size = 0
        grams = size if unit in ("g", "grm", "ml", "mlt") and size > 0 else None
        house = " ".join((r.get("household_serving_fulltext") or "").split())
        label = f"{house} ({size:g} {'ml' if unit in ('ml', 'mlt') else 'g'})" if house and grams else (house or (f"{size:g} {unit}" if size else ""))
        brand = tidy(r.get("brand_name") or r.get("brand_owner") or "")
        branded[r["fdc_id"]] = (int(upc), brand, label[:60], grams, r.get("modified_date") or r.get("available_date") or "")
    print("branded rows:", len(branded))

    names = {}
    for r in rows(z, "food.csv"):
        if r["fdc_id"] in branded:
            names[r["fdc_id"]] = tidy(r.get("description"))
    print("names:", len(names))

    nutrients = {}
    for r in rows(z, "food_nutrient.csv"):
        fid = r["fdc_id"]
        col = NUT.get(r.get("nutrient_id", ""))
        if col is None or fid not in branded:
            continue
        try:
            v = float(r["amount"])
        except (TypeError, ValueError):
            continue
        nutrients.setdefault(fid, {})[col] = v
    print("with nutrients:", len(nutrients))

    best = {}  # upc -> (modified, fdc_id)
    for fid, (upc, _b, _l, _g, mod) in branded.items():
        if fid not in names or fid not in nutrients:
            continue
        if upc not in best or mod > best[upc][0]:
            best[upc] = (mod, fid)

    if os.path.exists(out):
        os.remove(out)
    db = sqlite3.connect(out)
    db.execute("PRAGMA page_size=4096")
    db.execute("CREATE TABLE b(upc INTEGER PRIMARY KEY, name TEXT, brand TEXT, label TEXT, grams REAL,"
                " kcal REAL, p REAL, c REAL, f REAL, fib REAL, sug REAL, na REAL)")
    batch = []
    for upc, (_m, fid) in best.items():
        _u, brand, label, grams, _mod = branded[fid]
        n = nutrients[fid]
        kcal = n.get("kcal", n.get("kcal_b", n.get("kcal_a")))
        if kcal is None:
            continue
        vals = [kcal] + [n.get(c) for c in COLS[1:]]
        vals = [None if v is None else round(v, 2) for v in vals]
        batch.append((upc, names[fid], brand, label or None, grams, *vals))
    db.executemany("INSERT INTO b VALUES (?,?,?,?,?,?,?,?,?,?,?,?)", batch)
    db.commit()
    # Name search: a full-text index over product name and brand, pointing back at table b.
    db.execute("CREATE VIRTUAL TABLE s USING fts5(name, brand, content='b', content_rowid='upc',"
               " tokenize='porter unicode61 remove_diacritics 2')")
    db.execute("INSERT INTO s(s) VALUES('rebuild')")
    db.execute("INSERT INTO s(s) VALUES('optimize')")
    db.commit()
    db.execute("VACUUM")
    db.close()
    print(f"wrote {len(batch)} barcodes, {os.path.getsize(out) / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
