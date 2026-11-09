#!/usr/bin/env python3
"""Turns the public-domain free-exercise-db (github.com/yuhonas/free-exercise-db)
into the app's bundled exercise library.

Usage: python3 ci/build_exercises.py <path-to-free-exercise-db> <output-folder>

Writes <output-folder>/exercises.json and <output-folder>/ExerciseMedia/<id>_0.jpg, <id>_1.jpg.
Images are shrunk so the whole library stays small enough to ship inside the app.
"""
import json
import os
import re
import sys

from PIL import Image

SKIP_CATEGORIES = {"strongman"}
MAX_WIDTH = 420
QUALITY = 58


def slug(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")


def main(src, out):
    with open(os.path.join(src, "dist", "exercises.json")) as f:
        data = json.load(f)
    media = os.path.join(out, "ExerciseMedia")
    os.makedirs(media, exist_ok=True)
    result = []
    for ex in data:
        if ex.get("category") in SKIP_CATEGORIES:
            continue
        ex_id = slug(ex["id"] if "id" in ex else ex["name"])
        frames = 0
        for i, rel in enumerate(ex.get("images", [])[:2]):
            path = os.path.join(src, "exercises", rel)
            if not os.path.exists(path):
                continue
            img = Image.open(path).convert("RGB")
            if img.width > MAX_WIDTH:
                img = img.resize((MAX_WIDTH, round(img.height * MAX_WIDTH / img.width)), Image.LANCZOS)
            img.save(os.path.join(media, f"{ex_id}_{i}.jpg"), "JPEG", quality=QUALITY, optimize=True, progressive=True)
            frames += 1
        result.append({
            "id": ex_id,
            "name": ex["name"],
            "category": ex.get("category") or "strength",
            "equipment": ex.get("equipment") or "other",
            "level": ex.get("level") or "beginner",
            "primary": ex.get("primaryMuscles") or [],
            "secondary": ex.get("secondaryMuscles") or [],
            "steps": ex.get("instructions") or [],
            "frames": frames,
        })
    result.sort(key=lambda e: e["name"].lower())
    with open(os.path.join(out, "exercises.json"), "w") as f:
        json.dump(result, f, separators=(",", ":"))
    print(f"{len(result)} exercises")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
