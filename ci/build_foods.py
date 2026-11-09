#!/usr/bin/env python3
"""Builds the app's offline food database from USDA FoodData Central (public domain).

Usage:
  python3 ci/build_foods.py <output foods.json>                 # downloads SR Legacy + Foundation
  python3 ci/build_foods.py <output foods.json> <file.json> ... # uses local USDA JSON files

Each food is stored per 100 g:
  [id, name, group, kcal, protein, carbs, fat, fiber, sugar, sodium_mg, [[portion label, grams], ...]]
"""
import io
import json
import sys
import urllib.request
import zipfile

SOURCES = [
    "https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_foundation_food_json_2026-10-29.zip",
    "https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_sr_legacy_food_json_2018-04.zip",
]

# USDA nutrient numbers
ENERGY = ("208", "957", "958")  # kcal, Atwater general, Atwater specific
NUTRIENTS = {"203": "protein", "205": "carbs", "204": "fat", "291": "fiber", "269": "sugar", "307": "sodium"}
SUGAR_FALLBACK = ("269.3",)


def download(url):
    req = urllib.request.Request(url, headers={"User-Agent": "BalanceApp-build/1.0"})
    with urllib.request.urlopen(req, timeout=300) as r:
        data = r.read()
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        name = next(n for n in z.namelist() if n.endswith(".json"))
        return json.loads(z.read(name))


def foods_in(doc):
    for key in ("SRLegacyFoods", "FoundationFoods"):
        if key in doc:
            return doc[key]
    return []


def tidy(desc):
    # "Cheese, cheddar" stays as-is; just trim odd spacing.
    return " ".join(desc.split())


def portion_label(p):
    amount = p.get("amount") or 1
    amount_txt = ("%g" % amount)
    modifier = (p.get("modifier") or "").strip()
    unit = ((p.get("measureUnit") or {}).get("name") or "").strip()
    desc = (p.get("portionDescription") or "").strip()
    if desc and desc.lower() not in ("quantity not specified",):
        return desc
    if unit and unit.lower() != "undetermined":
        label = f"{amount_txt} {unit}"
        return f"{label}, {modifier}" if modifier and not modifier.isdigit() else label
    if modifier and not modifier.isdigit():
        return f"{amount_txt} {modifier}"
    return ""


def convert(food):
    values = {}
    energy = None
    for n in food.get("foodNutrients", []):
        nut = n.get("nutrient") or {}
        num = str(nut.get("number") or "")
        amount = n.get("amount")
        if amount is None:
            continue
        if num in ENERGY and (nut.get("unitName") or "").lower() == "kcal":
            if energy is None or num == "208":
                energy = amount
        elif num in NUTRIENTS:
            values[NUTRIENTS[num]] = amount
        elif num in SUGAR_FALLBACK and "sugar" not in values:
            values["sugar"] = amount
    if energy is None:
        p, c, f = values.get("protein", 0), values.get("carbs", 0), values.get("fat", 0)
        if p + c + f == 0:
            return None
        energy = 4 * p + 4 * c + 9 * f
    portions = []
    seen = set()
    for p in food.get("foodPortions", []):
        grams = p.get("gramWeight")
        label = portion_label(p)
        if not grams or not label or label in seen:
            continue
        seen.add(label)
        portions.append([label, round(grams, 1)])
    r1 = lambda v: round(v or 0, 1)
    return [
        food.get("fdcId"),
        tidy(food.get("description", "")),
        ((food.get("foodCategory") or {}).get("description") or ""),
        round(energy),
        r1(values.get("protein")), r1(values.get("carbs")), r1(values.get("fat")),
        r1(values.get("fiber")), r1(values.get("sugar")), round(values.get("sodium") or 0),
        portions[:8],
    ]


def main(out, local_files):
    docs = [json.load(open(p)) for p in local_files] if local_files else [download(u) for u in SOURCES]
    rows, names = [], set()
    for doc in docs:
        for food in foods_in(doc):
            row = convert(food)
            if not row or not row[1] or row[1].lower() in names:
                continue
            names.add(row[1].lower())
            rows.append(row)
    rows.sort(key=lambda r: r[1].lower())
    with open(out, "w") as f:
        json.dump(rows, f, separators=(",", ":"), ensure_ascii=False)
    print(f"{len(rows)} foods written to {out}")
    if not local_files and len(rows) < 5000:
        sys.exit(f"Only {len(rows)} foods; the USDA download looks incomplete.")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2:])
