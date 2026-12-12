"""Turns a move (props + two poses) into two matching frames."""
from figure import Canvas, Figure, FLOOR, W, MAT, PROP, PROP_EDGE, FLOOR_C, ACCENT, NEAR, FAR


def render(move, out0, out1):
    poses = move["poses"]
    figs = [Figure(p) for p in poses]
    floor = move.get("floor", FLOOR)
    # Ground each frame on its own (a calf raise lifts the body); centre both with frame 1's offset.
    for i, f in enumerate(figs):
        lift = poses[i].get("lift", 0)
        f.shift(0, floor - f.lowest() - lift)
    x0, _, x1, _ = figs[0].bounds()
    dx = W / 2 - (x0 + x1) / 2 + move.get("dx", 0)
    for f in figs:
        f.shift(dx, 0)
    # Optionally line a joint of a later frame up with the same joint in frame 1 (a foot staying on a step).
    for i, p in enumerate(poses[1:], 1):
        if "align" in p:
            j, extra = p["align"] if isinstance(p["align"], tuple) else (p["align"], 0)
            figs[i].shift(figs[0].joints[j][0] - figs[i].joints[j][0] + extra, 0)
    for i, (f, out) in enumerate(zip(figs, (out0, out1))):
        c = Canvas()
        c.rect(-10, FLOOR, W + 10, 300, (233, 238, 237), radius=0)
        c.line((-10, FLOOR), (W + 10, FLOOR), 2, FLOOR_C)
        for prop in move.get("props", []):
            draw_prop(c, prop, figs[0], f, floor)
        c.figure(f)
        for extra in move.get("extras", []):
            extra(c, f, i)
        c.save(out)


def draw_prop(c, prop, f0, f, floor):
    kind = prop[0]
    if kind == "mat":
        x0, _, x1, _ = f0.bounds()
        c.rect(x0 - 18, FLOOR - 5, x1 + 18, FLOOR + 3, MAT, radius=3)
    elif kind == "wall":
        side = prop[1] if len(prop) > 1 else "left"
        x0, _, x1, _ = f0.bounds()
        x = x0 - 4 if side == "left" else x1 + 4
        if len(prop) > 2:
            x = prop[2](f0)
        if side == "left":
            c.rect(x - 40, 20, x, FLOOR, PROP, radius=0)
        else:
            c.rect(x, 20, x + 40, FLOOR, PROP, radius=0)
    elif kind == "chair":
        # seat under the hips of the first frame
        hx, hy = f0.joints["hip"]
        seat_y = hy + 9
        fwd = prop[1] if len(prop) > 1 else 1
        x0, x1 = hx - 26, hx + 22
        c.rect(x0, seat_y, x1, seat_y + 7, PROP, PROP_EDGE, radius=2)
        c.line((x0 + 5, seat_y + 7), (x0 + 5, FLOOR), 4, PROP_EDGE)
        c.line((x1 - 5, seat_y + 7), (x1 - 5, FLOOR), 4, PROP_EDGE)
        bx = x0 + 3 if fwd > 0 else x1 - 3
        c.line((bx, seat_y), (bx - 4 * fwd, seat_y - 58), 5, PROP_EDGE)
    elif kind == "step":
        # a low step under a joint of the first frame
        x, top = prop[1](f0)
        width = prop[2] if len(prop) > 2 else 70
        c.rect(x - width / 2, top, x + width / 2, FLOOR, PROP, PROP_EDGE, radius=3)
    elif kind == "plate":
        x, top = prop[1](f0)
        width = prop[2] if len(prop) > 2 else 92
        c.rect(x - width / 2, top, x + width / 2, FLOOR - 1, (90, 104, 112), (60, 70, 76), radius=5)
        c.rect(x - width / 2 + 6, top + 3, x + width / 2 - 6, top + 6, (130, 146, 154), radius=2)
    elif kind == "couch":
        x, top = prop[1](f0)
        c.rect(x - 60, top, x + 30, FLOOR, PROP, PROP_EDGE, radius=8)
        c.rect(x - 70, top - 40, x - 50, FLOOR, PROP, PROP_EDGE, radius=8)
    elif kind == "stairs":
        x = prop[1](f0)
        for i in range(4):
            c.rect(x + i * 34, FLOOR - (i + 1) * 22, x + 200, FLOOR - i * 22, PROP, PROP_EDGE, radius=2)
    elif kind == "topmat":
        x0, y0, x1, y1 = f0.bounds()
        c.rect(x0 - 16, y0 - 16, x1 + 16, y1 + 16, MAT, radius=8)
    elif kind == "towel":
        j = prop[1]
        p = f.joints[j]
        c.rect(p[0] - 14, FLOOR - 4, p[0] + 14, FLOOR, ACCENT, radius=2)
    elif kind == "band":
        a, b = prop[1], prop[2]
        c.line(f.joints[a], f.joints[b], 2.2, ACCENT)


def weight(kind):
    """A small weight held in the near hand."""
    def draw(c, f, i):
        p = f.joints.get("wrn")
        if not p:
            return
        if kind == "kettlebell":
            c.circle((p[0], p[1] + 9), 9, (70, 78, 84))
            c.line((p[0] - 5, p[1] - 1), (p[0] + 5, p[1] - 1), 3, (70, 78, 84))
        elif kind == "backpack":
            c.rect(p[0] - 11, p[1] + 1, p[0] + 11, p[1] + 26, ACCENT, radius=6)
        elif kind == "dumbbell":
            c.line((p[0] - 8, p[1]), (p[0] + 8, p[1]), 4, (70, 78, 84))
            c.circle((p[0] - 8, p[1]), 5, (70, 78, 84))
            c.circle((p[0] + 8, p[1]), 5, (70, 78, 84))
    return draw


def breath(where, grow):
    """A soft ring on the belly or chest: small on the breath out, bigger on the breath in."""
    def draw(c, f, i):
        hip, sh = f.joints["hip"], f.joints["sh"]
        t = 0.3 if where == "belly" else 0.7
        p = (hip[0] + (sh[0] - hip[0]) * t, hip[1] + (sh[1] - hip[1]) * t)
        r = 14 if (i == 0) == grow else 8
        c.circle(p, r, None, outline=ACCENT, width=2)
    return draw


def arrow(frm, to, frame=1):
    def draw(c, f, i):
        if i == frame:
            c.arrow(frm(f), to(f))
    return draw
