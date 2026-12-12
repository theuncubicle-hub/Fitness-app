"""Poses for every move that has no demo photo. Each move: props, then a start and an end pose.
Side views face right. See figure.py for how angles work."""
from figure import FLOOR
from scene import weight, breath, arrow

PLATE_H = 16
STEP_H = 24

# Reusable body positions -------------------------------------------------
STAND = dict(torso=-90, head=-90, armN=(94, 90), armF=(86, 90), legN=(90, 90, 0), legF=(90, 90, 0))
ALL4 = dict(torso=0, head=8, armN=(90, 90), armF=(90, 90), legN=(90, 180, 180), legF=(90, 180, 180))
PRONE = dict(torso=0, head=4, armN=(185, 185), armF=(185, 185), legN=(180, 180, 180), legF=(180, 180, 180))
SUPINE = dict(torso=180, head=180, armN=(2, 2), armF=(2, 2), legN=(0, 0, -80), legF=(0, 0, -80))
HOOK = dict(SUPINE, legN=(-48, 52, 0), legF=(-48, 52, 0))
FRONT = dict(view="front", torso=-90, head=-90, armN=(97, 93), armF=(83, 87), legN=(93, 90, 160), legF=(87, 90, 20))
SEATED_X = dict(torso=-90, head=-90, armN=(70, 20), armF=(66, 18), legN=(8, 172, 180), legF=(14, 168, 180))


def P(base, **kw):
    d = dict(base)
    d.update(kw)
    return d


def march(knee_side, arm_amp=50):
    """Marching: one knee up, opposite arm forward."""
    up, down = (0, 90, 10), (92, 90, 0)
    fwd = (90 - arm_amp, 20 - arm_amp)
    back = (90 + arm_amp * 0.7, 100 + arm_amp * 0.3)
    if knee_side == "n":
        return P(STAND, legN=up, legF=down, armF=fwd, armN=back)
    return P(STAND, legF=up, legN=down, armN=fwd, armF=back)


def under(joint, dy=0):
    return lambda f: (f.joints[joint][0], f.joints[joint][1] + dy)


def mid_feet(f):
    a, b = f.joints["ann"], f.joints["anf"]
    return ((a[0] + b[0]) / 2, FLOOR - PLATE_H)


ON_PLATE = dict(floor=FLOOR - PLATE_H)


def plate_move(poses, **kw):
    m = dict(props=[("plate", mid_feet, 110)], poses=poses, **ON_PLATE)
    m.update(kw)
    return m


MOVES = {
    # --- Plan exercises -------------------------------------------------
    "standing-dumbbell-calf-raise": dict(floor=FLOOR - STEP_H, poses=[
        P(STAND, legN=(90, 90, -22), legF=(90, 90, -22), armN=(-8, -6)),
        P(STAND, legN=(90, 90, 62), legF=(90, 90, 62), armN=(-8, -6))],
        props=[("step", lambda f: (f.joints["toen"][0] - 10, FLOOR - STEP_H), 62), ("wall", "right", lambda f: f.joints["wrn"][0] + 4)]),
    "prone-y-t-w": dict(props=[("topmat",)], poses=[
        dict(view="front", torso=0, head=0, legN=(182, 180, 200), legF=(178, 180, 160), armN=(-38, -38), armF=(38, 38)),
        dict(view="front", torso=0, head=0, legN=(182, 180, 200), legF=(178, 180, 160), armN=(-140, -62), armF=(140, 62))]),
    "reverse-snow-angel": dict(props=[("topmat",)], poses=[
        dict(view="front", torso=0, head=0, legN=(182, 180, 200), legF=(178, 180, 160), armN=(-168, -172), armF=(168, 172)),
        dict(view="front", torso=0, head=0, legN=(182, 180, 200), legF=(178, 180, 160), armN=(-22, -18), armF=(22, 18))]),
    "prone-pull-down": dict(props=[("topmat",)], poses=[
        dict(view="front", torso=0, head=0, legN=(182, 180, 200), legF=(178, 180, 160), armN=(-16, -14), armF=(16, 14)),
        dict(view="front", torso=0, head=0, legN=(182, 180, 200), legF=(178, 180, 160), armN=(-150, -48), armF=(150, 48))]),
    "incline-pike-push-up": dict(props=[("step", under("wrn", 6), 64)], poses=[
        dict(torso=12, head=34, armN=(48, 48), armF=(50, 50), legN=(122, 122, 0), legF=(120, 120, 0)),
        dict(torso=30, head=62, armN=(118, 10), armF=(120, 12), legN=(118, 118, 0), legF=(116, 116, 0))]),
    "backpack-curl": dict(poses=[P(STAND, armN=(92, 88)), P(STAND, armN=(92, -50))], extras=[weight("backpack")]),
    "sliding-leg-curl": dict(props=[("mat",), ("towel", "ann")], poses=[
        dict(torso=162, head=180, armN=(10, 6), armF=(10, 6), legN=(-30, 72, 0), legF=(-28, 74, 0)),
        dict(torso=170, head=182, armN=(8, 4), armF=(8, 4), legN=(12, 18, -70), legF=(13, 19, -70))]),
    "wall-sit": dict(props=[("wall", "left")], poses=[
        P(STAND, armN=(95, 90), armF=(85, 90)),
        P(STAND, legN=(0, 90, 0), legF=(4, 92, 0), armN=(60, 10), armF=(64, 12))]),
    "march-in-place": dict(poses=[march("n"), march("f")]),
    "stair-climb": dict(props=[("stairs", lambda f: f.joints["ann"][0] - 22)], poses=[
        P(STAND, legF=(96, 90, 0), legN=(37, 90, 0), armN=(110, 80), armF=(60, 20)),
        P(STAND, legN=(90, 90, 0), legF=(118, 145, 150), armF=(110, 80), armN=(60, 20), lift=STEP_H, align="ann")]),
    "low-impact-jacks": dict(poses=[
        FRONT,
        P(FRONT, armN=(-125, -110), armF=(-55, -70), legN=(118, 112, 170))]),
    "kettlebell-curl": dict(poses=[P(STAND, armN=(92, 88)), P(STAND, armN=(92, -50))], extras=[weight("kettlebell")]),
    "kettlebell-overhead-triceps-extension": dict(poses=[
        P(STAND, armN=(-102, 150), armF=(-100, 148)),
        P(STAND, armN=(-92, -92), armF=(-90, -90))], extras=[weight("kettlebell")]),
    # --- Warm-up, cool-down and yoga --------------------------------------
    "march": dict(poses=[march("n"), march("f")]),
    "torso-twists": dict(poses=[
        P(FRONT, head=-96, armN=(150, 175), armF=(165, 190)),
        P(FRONT, head=-84, armN=(15, -10), armF=(30, 5))]),
    "seated-glute": dict(props=[("chair",)], poses=[
        dict(torso=-90, head=-90, armN=(70, 0), armF=(66, 4), legF=(0, 90, 0), legN=(-18, 172, 140, 0.85)),
        dict(torso=-48, head=-34, armN=(80, 30), armF=(78, 32), legF=(0, 90, 0), legN=(-18, 172, 140, 0.85))]),
    "mountain": dict(poses=[FRONT, P(FRONT, armN=(98, 94), armF=(82, 86), head=-91)]),
    "chair-pose": dict(poses=[
        P(STAND, armN=(92, 90), armF=(88, 90)),
        P(STAND, torso=-62, head=-58, legN=(30, 112, 0), legF=(32, 113, 0), armN=(-58, -56), armF=(-56, -54))]),
    "warrior-two": dict(poses=[
        P(FRONT, legN=(118, 118, 175), legF=(62, 62, 5)),
        P(FRONT, legN=(128, 128, 178), legF=(28, 92, 0), armN=(180, 180), armF=(0, 0), head=-80)]),
    "tree": dict(poses=[
        P(FRONT, armN=(118, -48), armF=(62, -132)),
        P(FRONT, armN=(118, -48), armF=(62, -132), legN=(140, 28, 0))]),
    "downward-dog": dict(props=[("mat",)], poses=[
        ALL4,
        dict(torso=40, head=58, armN=(58, 58), armF=(60, 60), legN=(118, 118, 0), legF=(116, 116, 0))]),
    "cobra": dict(props=[("mat",)], poses=[
        P(PRONE, armN=(200, 75), armF=(200, 75)),
        P(PRONE, torso=-28, head=-40, armN=(105, 85), armF=(105, 85))]),
    "supine-twist": dict(props=[("topmat",)], poses=[
        dict(view="front", torso=180, head=180, armN=(90, 90), armF=(-90, -90), legN=(2, 0, 20), legF=(-2, 0, -20)),
        dict(view="front", torso=180, head=172, armN=(90, 90), armF=(-90, -90), legN=(2, 0, 20), legF=(58, 150, 150))]),
    "figure-four": dict(props=[("mat",)], poses=[
        P(HOOK, legF=(-48, 52, 0), legN=(-86, -12, -30, 0.95)),
        P(HOOK, legF=(-100, -18, -30), legN=(-128, -40, -40, 0.95), armN=(-35, 20), armF=(-37, 18))]),
    "legs-up-wall": dict(props=[("wall", "right", lambda f: f.joints["hip"][0] + 88)], poses=[
        P(HOOK, legN=(-50, -5, -90), legF=(-52, -5, -90)),
        P(SUPINE, legN=(-90, -90, 0), legF=(-90, -90, 0), align=("hip", 72))]),
    "corpse": dict(props=[("mat",)], poses=[SUPINE, SUPINE], extras=[breath("belly", True)]),
    "box-breathing": dict(props=[("mat",)], poses=[SEATED_X, SEATED_X], extras=[breath("chest", True)]),

    # --- Home moves -------------------------------------------------------
    "fire-hydrant": dict(props=[("mat",)], poses=[
        ALL4,
        P(ALL4, legN=(-38, 100, 120, 0.85, 0.55))],
        extras=[arrow(lambda f: (f.joints["hip"][0] - 20, f.joints["hip"][1] + 44), lambda f: (f.joints["knn"][0] - 8, f.joints["knn"][1] + 12))]),
    "side-lying-clamshell": dict(props=[("mat",)], poses=[
        dict(torso=180, head=186, armF=(180, 180), armN=(12, 30, 0.9), legF=(26, 166, 180, 1, 0.85), legN=(20, 168, 180, 1, 0.85)),
        dict(torso=180, head=186, armF=(180, 180), armN=(12, 30, 0.9), legF=(26, 166, 180, 1, 0.85), legN=(-32, 128, 180, 1, 0.85))]),
    "heel-slide": dict(props=[("mat",)], poses=[HOOK, P(HOOK, legN=(0, 0, -80))]),
    "bird-dog": dict(props=[("mat",)], poses=[ALL4, P(ALL4, armN=(0, 0), legF=(180, 180, 180))]),
    "belly-breathing": dict(props=[("mat",)], poses=[
        P(HOOK, armN=(28, -38)), P(HOOK, armN=(28, -38))], extras=[breath("belly", True)]),

    # --- Vibration plate --------------------------------------------------
    "plate-march": plate_move([march("n"), march("f")]),
    "plate-squat": plate_move([P(STAND, armN=(-4, -4), armF=(0, 0)),
                               P(STAND, torso=-62, head=-56, legN=(18, 112, 0), legF=(20, 113, 0), armN=(-6, -6), armF=(-2, -2))]),
    "plate-lunge": dict(props=[("plate", lambda f: (f.joints["ann"][0], FLOOR - PLATE_H), 90)], poses=[
        P(STAND, legN=(70, 100, 0), legF=(112, 92, 0), armN=(96, 90), armF=(84, 90)),
        P(STAND, legN=(8, 92, 0), legF=(118, 172, 160), armN=(96, 90), armF=(84, 90))]),
    "plate-pushup": dict(props=[("plate", lambda f: (f.joints["wrn"][0], f.joints["wrn"][1] + 6), 84)], poses=[
        dict(torso=-24.6, head=-22, armN=(90, 90), armF=(92, 92), legN=(155.4, 155.4, 90), legF=(155.4, 155.4, 90)),
        dict(torso=-16.6, head=-6, armN=(140, 42), armF=(142, 44), legN=(163.4, 163.4, 90), legF=(163.4, 163.4, 90), align="wrn")]),
    "plate-side-lunge": dict(props=[("plate", lambda f: (f.joints["anf"][0], FLOOR - PLATE_H), 74)], poses=[
        P(FRONT, legN=(116, 116, 175), legF=(64, 64, 5)),
        P(FRONT, legN=(150, 92, 180), legF=(52, 52, 5), armN=(70, 20), armF=(110, 160))]),
    "plate-high-knees": plate_move([march("n", 70), march("f", 70)]),
    "plate-plank": dict(props=[("plate", lambda f: (f.joints["eln"][0] + 12, f.joints["eln"][1] + 6), 84)], poses=[
        dict(torso=-14.2, head=-12, armN=(90, 0), armF=(92, 0), legN=(165.8, 165.8, 90), legF=(165.8, 165.8, 90)),
        dict(torso=-14.2, head=-12, armN=(90, 0), armF=(92, 0), legN=(165.8, 165.8, 90), legF=(165.8, 165.8, 90))],
        extras=[breath("chest", True)]),
    "plate-cooldown": dict(poses=[
        P(STAND, armF=(-6, 0)),
        P(STAND, armF=(-6, 0), armN=(118, 20), legN=(95, -105, -30))]),
    "plate-bridge-hold": dict(props=[("plate", lambda f: (f.joints["ann"][0] + 4, FLOOR - PLATE_H), 74)], poses=[
        P(HOOK, legN=(-40, 60, 0), legF=(-40, 60, 0)),
        dict(torso=158, head=180, armN=(10, 6), armF=(10, 6), legN=(-28, 75, 0), legF=(-26, 76, 0))]),
    "plate-stand": plate_move([STAND, P(STAND, legN=(80, 100, 0), legF=(82, 100, 0))]),
    "plate-calf": plate_move([STAND, P(STAND, legN=(90, 90, 62), legF=(90, 90, 62))]),
    "plate-bridge": dict(props=[("plate", lambda f: (f.joints["ann"][0] + 4, FLOOR - PLATE_H), 74)], poses=[
        P(HOOK, legN=(-40, 60, 0), legF=(-40, 60, 0)),
        dict(torso=158, head=180, armN=(10, 6), armF=(10, 6), legN=(-28, 75, 0), legF=(-26, 76, 0))]),
    "plate-hamstring": dict(props=[("plate", lambda f: (f.joints["toen"][0] - 6, FLOOR - PLATE_H), 70)], poses=[
        P(STAND, legN=(62, 62, -40), legF=(94, 90, 0), armN=(70, 70), armF=(72, 72)),
        P(STAND, torso=-48, head=-38, legN=(62, 62, -40), legF=(94, 90, 0), armN=(70, 50), armF=(72, 52))]),
    "plate-balance": plate_move([P(FRONT, armN=(180, 180), armF=(0, 0)),
                                 P(FRONT, armN=(180, 180), armF=(0, 0), legN=(122, 92, 170))]),
    "plate-hip-flexor": dict(props=[("plate", lambda f: (f.joints["ann"][0], FLOOR - PLATE_H), 80)], poses=[
        P(STAND, legN=(30, 92, 0), legF=(120, 178, 180), armN=(70, 20), armF=(70, 20)),
        P(STAND, torso=-86, legN=(22, 98, 0), legF=(128, 178, 180), armN=(70, 20), armF=(70, 20))]),
    "plate-squat-hold": plate_move([P(STAND, torso=-62, head=-56, legN=(18, 112, 0), legF=(20, 113, 0), armN=(-6, -6), armF=(-2, -2)),
                                    P(STAND, torso=-62, head=-56, legN=(18, 112, 0), legF=(20, 113, 0), armN=(-6, -6), armF=(-2, -2))],
                                   extras=[breath("chest", True)]),
    "plate-breathing": plate_move([SEATED_X, SEATED_X], extras=[breath("chest", True)]),
}
