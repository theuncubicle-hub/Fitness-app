# Source for Balance/Resources/flexibility.json: stretches, warm-up moves and yoga poses.
#
# kind     – dynamic (warm-up, moving), static (cool-down hold), yoga (pose), breath
# image    – bundled exercise-library id with demo photos, or None
# symbol   – SF Symbol shown when there's no photo
# focus    – body areas: hips, hamstrings, quads, calves, lowerBack, upperBack, chest, shoulders, neck, fullBody, relax
# seconds  – default hold/duration; sides=True means do each side
# avoid    – limitations that make it a poor pick: knees, wrists, lowerBack, shoulders, neck, floor, balance, pregnancy

M = []


def move(id, name, kind, focus, seconds, steps, image=None, symbol="figure.flexibility", sides=False, level=1,
         avoid=(), easier="", breath="", sanskrit=""):
    M.append(dict(id=id, name=name, kind=kind, focus=list(focus), seconds=seconds, steps=steps, image=image,
                  symbol=symbol, sides=sides, level=level, avoid=list(avoid), easier=easier, breath=breath,
                  sanskrit=sanskrit))


# ---- Dynamic warm-up moves ----
move("march", "Marching in place", "dynamic", ["fullBody"], 60,
     ["March in place, lifting your knees to a comfortable height.", "Swing your arms naturally.", "Gradually pick up the pace."],
     symbol="figure.walk", breath="Breathe steadily.")
move("arm-circles", "Arm circles", "dynamic", ["shoulders"], 30,
     ["Hold your arms out to the sides.", "Make small circles, slowly getting bigger.", "Switch direction halfway."],
     image="arm-circles")
move("shoulder-circles", "Shoulder rolls", "dynamic", ["shoulders", "neck"], 30,
     ["Roll your shoulders up, back and down in slow circles.", "Switch direction halfway."], image="shoulder-circles")
move("standing-hip-circles", "Hip circles", "dynamic", ["hips", "lowerBack"], 30,
     ["Hands on hips, feet shoulder-width.", "Draw big slow circles with your hips.", "Switch direction halfway."],
     image="standing-hip-circles")
move("bodyweight-squat-warmup", "Warm-up squats", "dynamic", ["hips", "quads"], 40,
     ["Do slow, easy squats to a comfortable depth.", "Use a chair or counter for balance if needed."],
     image="bodyweight-squat", avoid=["knees"])
move("worlds-greatest-stretch", "World's greatest stretch", "dynamic", ["hips", "hamstrings", "upperBack"], 40,
     ["Step into a long lunge.", "Place the same-side hand inside your front foot.", "Rotate and reach your other arm to the sky.", "Step back and switch sides."],
     image="worlds-greatest-stretch", sides=True, level=2, avoid=["knees", "floor"])
move("cat-stretch-warmup", "Cat–cow", "dynamic", ["lowerBack", "upperBack"], 40,
     ["On hands and knees.", "Round your back up as you breathe out.", "Let your belly drop and look forward as you breathe in."],
     image="cat-stretch", avoid=["wrists", "floor"], breath="Move with your breath.")
move("leg-swings", "Leg swings", "dynamic", ["hips", "hamstrings"], 30,
     ["Hold a wall or counter.", "Swing one leg forward and back in a comfortable range.", "Switch legs."],
     image="front-leg-raises", sides=True, avoid=["balance"])
move("ankle-circles", "Ankle circles", "dynamic", ["calves"], 30,
     ["Lift one foot slightly and draw circles with your toes.", "Switch direction, then switch feet."],
     image="ankle-circles", sides=True)
move("band-pull-apart-warmup", "Band pull-aparts", "dynamic", ["shoulders", "upperBack"], 30,
     ["Hold a light band at shoulder height.", "Pull it apart by squeezing your shoulder blades.", "Return slowly."],
     image="band-pull-apart")
move("torso-twists", "Standing twists", "dynamic", ["lowerBack", "upperBack"], 30,
     ["Feet hip-width, arms relaxed.", "Gently rotate side to side, letting your arms swing."], symbol="figure.cooldown")
move("dynamic-chest-stretch", "Dynamic chest opener", "dynamic", ["chest", "shoulders"], 30,
     ["Swing your arms open wide, then cross them in front of you.", "Keep it easy and rhythmic."],
     image="dynamic-chest-stretch")

# ---- Static stretches (cool-down) ----
move("hamstring-stretch", "Hamstring stretch", "static", ["hamstrings"], 30,
     ["Put one heel on a low step or bench, leg straight.", "Hinge forward from your hips with a flat back until you feel a stretch."],
     image="hamstring-stretch", sides=True)
move("quad-stretch", "Standing quad stretch", "static", ["quads"], 30,
     ["Hold a wall for balance.", "Pull one heel toward your glutes.", "Keep your knees together."],
     image="quad-stretch", sides=True, avoid=["knees", "balance"], easier="Loop a towel around your foot.")
move("standing-hip-flexors", "Standing hip flexor stretch", "static", ["hips", "quads"], 30,
     ["Take a long step back.", "Tuck your hips under and gently press them forward.", "Feel the stretch at the front of the back hip."],
     image="standing-hip-flexors", sides=True)
move("calf-stretch-hands-against-wall", "Calf stretch", "static", ["calves"], 30,
     ["Hands on a wall, one foot back.", "Keep the back heel down and lean in."], image="calf-stretch-hands-against-wall", sides=True)
move("chest-and-front-of-shoulder-stretch", "Doorway chest stretch", "static", ["chest", "shoulders"], 30,
     ["Place your forearm on a doorframe.", "Gently turn your body away until you feel the stretch."],
     image="chest-and-front-of-shoulder-stretch", sides=True, avoid=["shoulders"])
move("overhead-triceps", "Triceps stretch", "static", ["shoulders"], 30,
     ["Reach one arm overhead and bend the elbow.", "Gently press the elbow with your other hand."],
     image="overhead-triceps", sides=True, avoid=["shoulders"])
move("upper-back-stretch", "Upper back stretch", "static", ["upperBack", "shoulders"], 30,
     ["Clasp your hands in front of you.", "Round your upper back and push your hands away."], image="upper-back-stretch")
move("seated-glute", "Seated glute stretch", "static", ["hips", "lowerBack"], 30,
     ["Sit on a chair and cross one ankle over the other knee.", "Lean forward with a flat back."], image="seated-glute", sides=True)
move("side-neck-stretch", "Neck stretch", "static", ["neck"], 20,
     ["Sit tall.", "Gently tip your ear toward your shoulder.", "Don't pull on your head."], image="side-neck-stretch", sides=True)
move("spinal-stretch", "Seated twist (chair)", "static", ["lowerBack", "upperBack"], 30,
     ["Sit tall in a chair.", "Gently rotate your upper body to one side.", "Return and switch."], image="spinal-stretch", sides=True)
move("overhead-lat", "Overhead side reach", "static", ["upperBack", "shoulders"], 30,
     ["Reach one arm overhead.", "Lean gently to the other side."], image="overhead-lat", sides=True)

# ---- Yoga poses ----
move("mountain", "Mountain pose", "yoga", ["fullBody", "relax"], 30,
     ["Stand with feet hip-width, weight even across both feet.", "Lengthen through the top of your head.", "Relax your shoulders and arms by your sides."],
     symbol="figure.stand", sanskrit="Tadasana", breath="Slow breaths through your nose.")
move("upward-salute", "Upward salute", "yoga", ["shoulders", "upperBack"], 20,
     ["From mountain pose, sweep your arms overhead.", "Reach up without arching your lower back."],
     image="upward-stretch", sanskrit="Urdhva Hastasana", avoid=["shoulders"], breath="Breathe in as your arms rise.")
move("standing-side-bend", "Standing side bend", "yoga", ["upperBack", "lowerBack"], 20,
     ["Reach one arm overhead.", "Lean gently to the opposite side.", "Keep both feet grounded."],
     image="standing-lateral-stretch", sides=True)
move("chair-pose", "Chair pose", "yoga", ["quads", "hips"], 20,
     ["Feet together or hip-width.", "Sit back as if into a chair.", "Reach your arms forward or up."],
     symbol="figure.strengthtraining.functional", sanskrit="Utkatasana", level=2, avoid=["knees"], easier="Hands on your thighs, shallower bend.")
move("warrior-two", "Warrior II", "yoga", ["hips", "quads"], 30,
     ["Step your feet wide apart.", "Turn your front foot out and bend that knee over your ankle.", "Reach your arms out to the sides and look over your front hand."],
     symbol="figure.yoga", sanskrit="Virabhadrasana II", sides=True, level=2, avoid=["knees"], easier="Bend your front knee less.")
move("tree", "Tree pose", "yoga", ["hips", "relax"], 30,
     ["Stand tall and shift weight to one foot.", "Place the other foot on your ankle or calf (never on the knee).", "Hands at your chest."],
     symbol="figure.mind.and.body", sanskrit="Vrksasana", sides=True, level=2, avoid=["balance"], easier="Keep your toes on the floor and touch a wall.")
move("low-lunge", "Low lunge", "yoga", ["hips", "quads"], 30,
     ["Step one foot forward and lower your back knee to a mat.", "Hands on your front thigh.", "Gently shift your hips forward."],
     image="kneeling-hip-flexor", sanskrit="Anjaneyasana", sides=True, avoid=["knees", "floor"], easier="Pad your back knee with a folded towel.")
move("half-split", "Half split", "yoga", ["hamstrings"], 30,
     ["From low lunge, shift your hips back over your back knee.", "Straighten your front leg and fold forward."],
     image="runners-stretch", sanskrit="Ardha Hanumanasana", sides=True, level=2, avoid=["knees", "floor"])
move("downward-dog", "Downward-facing dog", "yoga", ["hamstrings", "calves", "shoulders"], 30,
     ["Start on hands and knees.", "Tuck your toes and lift your hips up and back.", "Bend your knees as much as you need to keep your back long."],
     symbol="figure.yoga", sanskrit="Adho Mukha Svanasana", level=2, avoid=["wrists", "shoulders", "floor"], easier="Keep your knees bent, or do it with hands on a wall.")
move("cat-cow", "Cat–cow", "yoga", ["lowerBack", "upperBack"], 40,
     ["On hands and knees.", "Breathe in: let your belly drop and look forward.", "Breathe out: round your back up."],
     image="cat-stretch", sanskrit="Marjaryasana–Bitilasana", avoid=["wrists", "floor"], breath="One movement per breath.")
move("childs-pose", "Child's pose", "yoga", ["lowerBack", "hips", "relax"], 45,
     ["Kneel and sit back toward your heels.", "Walk your hands forward and rest your forehead down."],
     image="childs-pose", sanskrit="Balasana", avoid=["knees", "floor"], easier="Put a pillow between your heels and hips.")
move("cobra", "Cobra", "yoga", ["lowerBack", "chest"], 20,
     ["Lie face down, hands under your shoulders.", "Gently lift your chest using your back, not your arms.", "Keep your hips down."],
     symbol="figure.core.training", sanskrit="Bhujangasana", avoid=["lowerBack", "floor", "pregnancy"], easier="Stay low, on your forearms (sphinx).")
move("locust", "Locust", "yoga", ["lowerBack", "upperBack"], 20,
     ["Lie face down, arms by your sides.", "Lift your chest and legs a few inches.", "Keep your neck long."],
     image="superman", sanskrit="Salabhasana", level=2, avoid=["lowerBack", "floor", "pregnancy"])
move("bridge-pose", "Bridge", "yoga", ["hips", "lowerBack"], 30,
     ["Lie on your back, knees bent, feet flat.", "Press into your feet and lift your hips.", "Lower slowly."],
     image="pelvic-tilt-into-bridge", sanskrit="Setu Bandhasana", avoid=["floor", "neck"])
move("seated-forward-fold", "Seated head-to-knee", "yoga", ["hamstrings", "lowerBack"], 30,
     ["Sit with one leg straight, the other foot against your inner thigh.", "Fold forward from your hips over the straight leg."],
     image="seated-floor-hamstring-stretch", sanskrit="Janu Sirsasana", sides=True, avoid=["floor"], easier="Sit on a folded blanket and bend your knee.")
move("wide-leg-fold", "Wide-legged seated fold", "yoga", ["hamstrings", "hips"], 30,
     ["Sit with legs wide in a V.", "Walk your hands forward with a long back."], image="the-straddle", sanskrit="Upavistha Konasana", level=2, avoid=["floor"])
move("seated-twist", "Seated twist", "yoga", ["lowerBack", "upperBack"], 30,
     ["Sit tall with one leg crossed over the other.", "Hug the knee and gently twist toward it."], image="dancers-stretch",
     sanskrit="Ardha Matsyendrasana", sides=True, avoid=["floor", "pregnancy"])
move("supine-twist", "Reclined twist", "yoga", ["lowerBack", "relax"], 40,
     ["Lie on your back.", "Bring one knee across your body toward the floor.", "Open your arms and look the other way if comfortable."],
     image="lying-crossover", sides=True, avoid=["floor"])
move("figure-four", "Reclined figure four", "yoga", ["hips", "lowerBack"], 40,
     ["Lie on your back, knees bent.", "Cross one ankle over the other knee.", "Pull the bottom thigh toward you."],
     image="lying-glute", sides=True, avoid=["floor"])
move("knees-to-chest", "Knees to chest", "yoga", ["lowerBack", "relax"], 40,
     ["Lie on your back.", "Hug both knees in, holding under the knees.", "Rock gently side to side."],
     image="hug-knees-to-chest", sanskrit="Apanasana", avoid=["floor"])
move("legs-up-wall", "Legs up the wall", "yoga", ["relax", "hamstrings"], 90,
     ["Sit sideways next to a wall.", "Swing your legs up the wall as you lie back.", "Rest your arms by your sides."],
     symbol="figure.cooldown", sanskrit="Viparita Karani", avoid=["floor"])
move("corpse", "Resting pose", "yoga", ["relax"], 120,
     ["Lie on your back, legs relaxed, arms by your sides.", "Close your eyes and let your body feel heavy."],
     symbol="figure.mind.and.body", sanskrit="Savasana", avoid=["floor"], easier="Put a pillow under your knees.")
move("box-breathing", "Box breathing", "breath", ["relax"], 60,
     ["Breathe in for 4 counts.", "Hold for 4.", "Breathe out for 4.", "Hold for 4.", "Repeat."], symbol="wind")

# ---- Ready-made routines (ids in order) ----
ROUTINES = [
    dict(id="morning", name="Morning wake-up", minutes=10, style="yoga", detail="Gentle standing and floor flow to start the day.",
         moves=["mountain", "upward-salute", "standing-side-bend", "cat-cow", "low-lunge", "downward-dog", "childs-pose", "seated-twist", "box-breathing"]),
    dict(id="evening", name="Evening wind-down", minutes=12, style="yoga", detail="Slow floor poses to help you relax before bed.",
         moves=["childs-pose", "cat-cow", "figure-four", "supine-twist", "knees-to-chest", "legs-up-wall", "box-breathing", "corpse"]),
    dict(id="beginner-yoga", name="Beginner yoga", minutes=15, style="yoga", detail="The basic poses, with easier options for each.",
         moves=["mountain", "upward-salute", "chair-pose", "warrior-two", "tree", "cat-cow", "childs-pose", "cobra", "bridge-pose", "seated-forward-fold", "supine-twist", "corpse"]),
    dict(id="desk-reset", name="Desk-day reset", minutes=8, style="stretch", detail="Chair-friendly stretches for neck, back and hips.",
         moves=["shoulder-circles", "side-neck-stretch", "spinal-stretch", "seated-glute", "upper-back-stretch", "overhead-lat", "box-breathing"]),
    dict(id="hips-back", name="Hips and lower back", minutes=10, style="stretch", detail="Eases tight hips and a stiff lower back.",
         moves=["standing-hip-circles", "cat-cow", "low-lunge", "childs-pose", "figure-four", "supine-twist", "knees-to-chest"]),
    dict(id="recovery", name="Recovery day", minutes=20, style="yoga", detail="Light movement and long holds for rest days.",
         moves=["march", "cat-cow", "low-lunge", "half-split", "downward-dog", "childs-pose", "bridge-pose", "figure-four", "supine-twist", "legs-up-wall", "corpse"]),
]

if __name__ == "__main__":
    import json, sys
    ids = {m["id"] for m in M}
    for r in ROUTINES:
        missing = [x for x in r["moves"] if x not in ids]
        assert not missing, (r["id"], missing)
    json.dump({"moves": M, "routines": ROUTINES}, open(sys.argv[1], "w"), indent=0, ensure_ascii=False)
    print(len(M), "moves,", len(ROUTINES), "routines")
