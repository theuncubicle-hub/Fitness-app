"""Writes <id>_0.jpg and <id>_1.jpg for every move into the given folder."""
import os
import sys
sys.path.insert(0, os.path.dirname(__file__))
from moves import MOVES
from scene import render

out = sys.argv[1]
only = sys.argv[2:]
os.makedirs(out, exist_ok=True)
for mid, move in MOVES.items():
    if only and mid not in only:
        continue
    render(move, os.path.join(out, f"{mid}_0.jpg"), os.path.join(out, f"{mid}_1.jpg"))
print("done", len(MOVES))
