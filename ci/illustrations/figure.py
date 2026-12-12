"""Draws Balance's exercise illustrations: one simple figure style, two frames per move.

Poses are written as joint angles. Angles are screen directions in degrees:
0 = right, 90 = down, 180 = left, -90 = up. A side-view figure faces right.
"""
import math
from PIL import Image, ImageDraw

W, H = 420, 280          # same size as the bundled demo photos
S = 4                    # draw 4x larger, then scale down for smooth edges
FLOOR = 254

BG = (243, 246, 245)
FLOOR_C = (200, 211, 209)
MAT = (219, 230, 228)
PROP = (186, 197, 195)
PROP_EDGE = (150, 163, 161)
NEAR = (14, 124, 123)    # Balance teal
FAR = (126, 186, 182)
ACCENT = (232, 146, 76)  # small highlight (weights, breath)

L = dict(head=11.5, neck=7, torso=58, ua=30, fa=28, th=49, sh=47, foot=14)
# (start width, end width) for each body segment
WID = dict(torso=(22, 28), ua=(11.5, 9), fa=(9, 7), th=(16, 11.5), sh=(11, 8), foot=(8, 6), neck=(8, 8))
BASE_SCALE = 1.1


def vec(a, n):
    r = math.radians(a)
    return n * math.cos(r), n * math.sin(r)


def add(p, a, n):
    dx, dy = vec(a, n)
    return (p[0] + dx, p[1] + dy)


class Figure:
    """A pose turned into drawable pieces."""

    def __init__(self, pose):
        self.pose = pose
        self.pieces = []     # (layer, kind, data)
        self.points = []     # every joint, for grounding and centering
        view = pose.get("view", "side")
        hip = pose.get("hip", (0.0, 0.0))
        t = pose.get("torso", -90)
        sc = pose.get("scale", 1.0) * BASE_SCALE
        Ls = {k: v * sc for k, v in L.items()}
        self.Ls = Ls
        if view == "side":
            sh = add(hip, t, Ls["torso"] * pose.get("torso_len", 1))
            hips = {"n": hip, "f": hip}
            shs = {"n": sh, "f": sh}
        else:
            # front/back view: shoulders and hips spread across the body
            perp = t + 90
            sh_c = add(hip, t, Ls["torso"] * pose.get("torso_len", 1))
            hw, sw = 12 * sc, 17 * sc
            hips = {"n": add(hip, perp, -hw), "f": add(hip, perp, hw)}
            shs = {"n": add(sh_c, perp, -sw), "f": add(sh_c, perp, sw)}
            self.pieces.append((2, "poly", ([shs["n"], shs["f"], hips["f"], hips["n"]], NEAR)))
            for q in (shs["n"], shs["f"]):
                self.pieces.append((2, "circle", (q, 6.5 * sc, NEAR)))
            for q in (hips["n"], hips["f"]):
                self.pieces.append((2, "circle", (q, 8 * sc, NEAR)))
            sh = sh_c
        self.shs, self.hips = shs, hips
        neck_dir = pose.get("head", t)
        neck_top = add(sh, neck_dir, Ls["neck"])
        head_c = add(neck_top, neck_dir, Ls["head"])
        self.head = head_c
        if view == "side":
            self.pieces.append((2, "line", (hip, sh, WID["torso"][0] * sc, NEAR, WID["torso"][1] * sc)))
        self.pieces.append((2, "line", (sh, neck_top, WID["neck"][0] * sc, NEAR)))
        self.pieces.append((3, "circle", (head_c, Ls["head"], NEAR)))
        self.points += [hip, sh, head_c, (head_c[0], head_c[1] - Ls["head"]), (head_c[0], head_c[1] + Ls["head"])]
        self.joints = {"hip": hip, "sh": sh, "head": head_c}
        for side in ("f", "n"):
            col = FAR if (side == "f" and view == "side") else NEAR
            layer = 1 if side == "f" else 4
            if view != "side":
                layer = 3
            arm = pose.get("arm" + side.upper())
            if arm:
                a1, a2 = arm[0], arm[1]
                s0 = shs[side]
                k = arm[2] if len(arm) > 2 else 1
                el = add(s0, a1, Ls["ua"] * k)
                wr = add(el, a2, Ls["fa"] * k)
                self.pieces.append((layer, "line", (s0, el, WID["ua"][0] * sc, col, WID["ua"][1] * sc)))
                self.pieces.append((layer, "line", (el, wr, WID["fa"][0] * sc, col, WID["fa"][1] * sc)))
                self.pieces.append((layer, "circle", (wr, 5.2 * sc, col)))
                self.points += [el, wr]
                self.joints["el" + side], self.joints["wr" + side] = el, wr
            leg = pose.get("leg" + side.upper())
            if leg:
                a1, a2 = leg[0], leg[1]
                a3 = leg[2] if len(leg) > 2 else None
                h0 = hips[side]
                kn = add(h0, a1, Ls["th"] * (leg[4] if len(leg) > 4 else 1))
                an = add(kn, a2, Ls["sh"] * (leg[3] if len(leg) > 3 else 1))
                self.pieces.append((layer, "line", (h0, kn, WID["th"][0] * sc, col, WID["th"][1] * sc)))
                self.pieces.append((layer, "line", (kn, an, WID["sh"][0] * sc, col, WID["sh"][1] * sc)))
                self.points += [kn, an]
                self.joints["kn" + side], self.joints["an" + side] = kn, an
                if a3 is not None:
                    toe = add(an, a3, Ls["foot"])
                    self.pieces.append((layer, "line", (an, toe, WID["foot"][0] * sc, col, WID["foot"][1] * sc)))
                    self.points.append(toe)
                    self.joints["toe" + side] = toe

    def shift(self, dx, dy):
        def mv(p):
            return (p[0] + dx, p[1] + dy)
        new = []
        for layer, kind, data in self.pieces:
            if kind == "line":
                data = (mv(data[0]), mv(data[1])) + tuple(data[2:])
            elif kind == "circle":
                c, r, col = data
                data = (mv(c), r, col)
            elif kind == "poly":
                pts, col = data
                data = ([mv(p) for p in pts], col)
            new.append((layer, kind, data))
        self.pieces = new
        self.points = [mv(p) for p in self.points]
        self.joints = {k: mv(v) for k, v in self.joints.items()}
        self.head = mv(self.head)

    def bounds(self):
        xs = [p[0] for p in self.points]
        ys = [p[1] for p in self.points]
        return min(xs), min(ys), max(xs), max(ys)

    def lowest(self):
        # the lowest edge of any piece (lines have thickness)
        y = -1e9
        for layer, kind, data in self.pieces:
            if kind == "line":
                a, b, w = data[0], data[1], data[2]
                w2 = data[4] if len(data) > 4 else w
                y = max(y, a[1] + w / 2, b[1] + w2 / 2)
            elif kind == "circle":
                c, r, col = data
                y = max(y, c[1] + r)
            elif kind == "poly":
                y = max(y, max(p[1] for p in data[0]))
        return y


class Canvas:
    def __init__(self):
        self.im = Image.new("RGB", (W * S, H * S), BG)
        self.d = ImageDraw.Draw(self.im)

    def _p(self, p):
        return (p[0] * S, p[1] * S)

    def line(self, a, b, w, col, w2=None):
        """A rounded segment that can taper from width w to w2."""
        w2 = w if w2 is None else w2
        a, b = self._p(a), self._p(b)
        r1, r2 = w * S / 2, w2 * S / 2
        dx, dy = b[0] - a[0], b[1] - a[1]
        n = math.hypot(dx, dy) or 1
        px, py = -dy / n, dx / n
        self.d.polygon([(a[0] + px * r1, a[1] + py * r1), (b[0] + px * r2, b[1] + py * r2),
                        (b[0] - px * r2, b[1] - py * r2), (a[0] - px * r1, a[1] - py * r1)], fill=col)
        for p, r in ((a, r1), (b, r2)):
            self.d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=col)

    def circle(self, c, r, col, outline=None, width=0):
        c = self._p(c)
        r = r * S
        self.d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=col, outline=outline, width=int(width * S))

    def rect(self, x0, y0, x1, y1, col, edge=None, radius=4):
        x0, x1 = min(x0, x1), max(x0, x1)
        y0, y1 = min(y0, y1), max(y0, y1)
        self.d.rounded_rectangle([x0 * S, y0 * S, x1 * S, y1 * S], radius=radius * S, fill=col,
                                 outline=edge, width=int(1.5 * S) if edge else 0)

    def poly(self, pts, col):
        self.d.polygon([self._p(p) for p in pts], fill=col)

    def arrow(self, a, b, col=ACCENT, w=2.5):
        self.line(a, b, w, col)
        ang = math.atan2(b[1] - a[1], b[0] - a[0])
        for da in (2.6, -2.6):
            p = (b[0] + 9 * math.cos(ang + da), b[1] + 9 * math.sin(ang + da))
            self.line(b, p, w, col)

    def figure(self, fig):
        for layer, kind, data in sorted(fig.pieces, key=lambda x: x[0]):
            if kind == "line":
                self.line(*data)
            elif kind == "circle":
                self.circle(*data)
            elif kind == "poly":
                self.poly(*data)

    def save(self, path):
        self.im.resize((W, H), Image.LANCZOS).save(path, quality=90)
