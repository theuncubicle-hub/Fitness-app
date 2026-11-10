# Source for Balance/Resources/coach_exercises.json (run ci/content/build_content.py).
# Each entry adds beginner coaching to an exercise in the bundled library.
#
# pattern  – movement slot the program engine fills
# equip    – any one of these equipment groups works (each group needs all its items)
# level    – lowest experience level it's suggested for (1 complete beginner … 4 advanced)
# load     – how weight is chosen: machine, dumbbell (per hand), single (one dumbbell/kettlebell),
#            barbell (total incl. 45 lb / 20 kg bar), cable, band, bodyweight, timed, cardio
# start    – starting load as a fraction of body weight for a novice [female, male]
# tags     – things that make it unsuitable for some people (see ProgramEngine)
# stab     – how much the equipment guides the movement (3 machine … 1 free barbell)
# role     – compound or accessory
# next     – harder exercise to move to once it gets easy (bodyweight moves)

E = []


def ex(id, pattern, equip, level, load, start=None, tags=(), stab=2, role="compound", next=None, **text):
    E.append(dict(id=id, pattern=pattern, equip=equip, level=level, load=load, start=start,
                  tags=list(tags), stab=stab, role=role, next=next, **text))


# ---------------- Squat pattern ----------------
ex("leg-press", "squat", [["legPress"]], 1, "machine", [0.5, 0.8], stab=3,
   why="Builds your thighs and glutes, the muscles that help you stand, climb stairs and carry things.",
   setup="Sit with your back and head flat against the pad. Pick a starting weight by moving the pin or adding plates.",
   adjust="Move the seat so your knees bend to about 90° when the platform is lowered. Too close and your hips lift off the pad.",
   position="Feet flat, hip-width apart, in the middle of the platform. Toes point slightly out. Hold the side handles.",
   breathing="Breathe in as the platform comes toward you. Breathe out as you press it away.",
   mistakes=["Lifting your hips or lower back off the seat", "Snapping your knees straight at the top", "Letting your knees cave in toward each other", "Lowering so far your lower back rounds"],
   safety="Always release the safety handles before you start and lock them again before you get out.",
   easier="Use a shorter range: lower only until your knees reach about 90°.",
   progress="When you can do every set at the top of your rep range, add 10 lb (5 kg) next time.")
ex("goblet-squat", "squat", [["dumbbells"], ["kettlebells"]], 1, "single", [0.12, 0.18], tags=["kneeStress"], stab=2,
   why="Trains your legs, hips and core together. Holding the weight in front makes it easier to keep good posture.",
   setup="Hold one dumbbell vertically by the top end, with both hands cupped under it, against your chest.",
   adjust="No setup needed. Use a mirror or film yourself from the side the first few times.",
   position="Feet a little wider than your hips, toes turned out slightly. Chest up, elbows pointing down.",
   breathing="Breathe in and brace your stomach before you lower. Breathe out as you stand up.",
   mistakes=["Heels lifting off the floor", "Knees caving inward", "Leaning far forward or dropping the chest", "Bouncing at the bottom"],
   safety="Only go as low as you can while your heels stay down and your back stays flat.",
   easier="Squat to a bench or chair behind you, tap it lightly, then stand.",
   progress="When every set hits the top of your rep range, use the next dumbbell up.")
ex("chair-squat", "squat", [[]], 1, "bodyweight", stab=3, next="bodyweight-squat",
   why="Teaches the squat safely: the chair tells you how low to go and catches you if you need it. It's the movement you use every time you sit and stand.",
   setup="Place a sturdy chair against a wall so it can't slide.",
   adjust="If it's hard to stand up, add a cushion to raise the seat.",
   position="Stand in front of the chair, feet hip-width apart, arms out in front for balance.",
   breathing="Breathe in as you sit back. Breathe out as you stand.",
   mistakes=["Dropping onto the chair instead of lowering slowly", "Using your hands to push up", "Knees caving inward"],
   safety="Keep the chair against a wall. Stand up slowly if you feel dizzy.",
   easier="Use your hands on your thighs for a little help.",
   progress="When you can do 15 smooth reps, switch to bodyweight squats without the chair.")
ex("bodyweight-squat", "squat", [[]], 1, "bodyweight", tags=["kneeStress"], stab=2, next="goblet-squat",
   why="Builds leg strength and mobility with no equipment.",
   setup="Clear a little space. Shoes with flat soles help.",
   adjust="Use a mirror or film yourself from the side.",
   position="Feet a little wider than hips, toes slightly out, arms in front of you.",
   breathing="Breathe in as you lower, breathe out as you stand.",
   mistakes=["Heels lifting", "Knees caving inward", "Rounding the lower back at the bottom"],
   safety="Go only as low as feels comfortable for your knees.",
   easier="Hold onto a counter or doorframe for balance.",
   progress="When 3 sets of 15 feel easy, hold a dumbbell and do goblet squats.")
ex("smith-machine-squat", "squat", [["smithMachine"]], 2, "barbell", [0.35, 0.55], tags=["kneeStress"], stab=3,
   why="Lets you squat heavier than a goblet squat while the machine keeps the bar on a fixed path.",
   setup="Set the bar at shoulder height and the safety stops just below your lowest squat depth.",
   adjust="Step your feet slightly in front of the bar so you sit back as you lower.",
   position="Bar across the back of your shoulders (not your neck), hands just wider than shoulders.",
   breathing="Big breath in and brace before each rep; breathe out near the top.",
   mistakes=["Feet directly under the bar so knees shoot forward", "Bar resting on your neck", "Forgetting to set the safety stops"],
   safety="Twist the bar to unhook and re-hook it. Always set the safety stops.",
   easier="Squat to a bench placed behind you.",
   progress="When every set hits the top of your rep range, add 10 lb (5 kg).")
ex("barbell-squat", "squat", [["barbell", "rack"]], 3, "barbell", [0.45, 0.65], tags=["kneeStress", "backStress", "heavySpinal"], stab=1,
   why="The classic strength builder for your whole lower body and core.",
   setup="Set the rack hooks at mid-chest and the safety arms just below your lowest depth.",
   adjust="Grip just outside your shoulders; squeeze your shoulder blades to make a shelf for the bar.",
   position="Bar on your upper back, feet shoulder-width, toes slightly out.",
   breathing="Breathe in and brace hard before each rep; breathe out after you pass the hardest part.",
   mistakes=["Knees caving in", "Hips rising faster than your chest", "Not using safety arms"],
   safety="Always squat inside a rack with safeties set. Never squat heavy without them.",
   easier="Use a goblet squat or box squat.",
   progress="Add 5–10 lb (2.5–5 kg) when every set hits the top of your rep range.")

# ---------------- Hinge pattern ----------------
ex("butt-lift-bridge", "hinge", [[]], 1, "bodyweight", tags=["floorWork"], stab=3, next="single-leg-glute-bridge",
   why="Strengthens your glutes and the back of your legs, which protects your lower back. Very low risk for beginners.",
   setup="Lie on your back on a mat.",
   adjust="Bring your heels close enough that your fingertips can touch them.",
   position="Knees bent, feet flat and hip-width apart, arms by your sides.",
   breathing="Breathe out as you lift your hips; breathe in as you lower.",
   mistakes=["Arching your lower back at the top", "Pushing through your toes instead of heels", "Rushing the lowering"],
   safety="Stop at a straight line from knees to shoulders. Don't push higher.",
   easier="Make the lift smaller.",
   progress="When 3 sets of 15 are easy, try single-leg bridges.")
ex("single-leg-glute-bridge", "hinge", [[]], 2, "bodyweight", tags=["floorWork"], stab=2,
   why="A harder bridge that works each side on its own and builds hip stability.",
   setup="Lie on your back on a mat.", adjust="Heels close to your hips.",
   position="One foot flat, the other leg lifted or bent toward your chest.",
   breathing="Breathe out as you lift.", mistakes=["Hips tilting to one side", "Arching your back"],
   safety="Keep the movement slow.", easier="Go back to two-leg bridges.",
   progress="Add a 2-second pause at the top.")
ex("stiff-legged-dumbbell-deadlift", "hinge", [["dumbbells"]], 1, "dumbbell", [0.1, 0.15], tags=["backStress"], stab=2,
   why="Teaches the hip hinge, the safest way to pick things up, and builds your hamstrings and glutes.",
   setup="Hold a dumbbell in each hand in front of your thighs.",
   adjust="Start light. This move is about feeling the stretch in the back of your legs.",
   position="Feet hip-width, knees softly bent, shoulders back.",
   breathing="Breathe in as you lower; breathe out as you stand.",
   mistakes=["Rounding your back", "Bending your knees into a squat", "Letting the dumbbells drift away from your legs"],
   safety="Lower only until you feel a stretch in your hamstrings, usually just past your knees.",
   easier="Practice with a broomstick along your back to keep it straight.",
   progress="Use the next dumbbell up once every set hits the top of your rep range.")
ex("romanian-deadlift", "hinge", [["barbell"]], 2, "barbell", [0.45, 0.65], tags=["backStress"], stab=1,
   why="Builds strong hamstrings and glutes, and trains you to lift with your hips, not your back.",
   setup="Start with the bar on a rack at mid-thigh or lift it from the floor with good form.",
   adjust="Grip just outside your thighs.", position="Feet hip-width, knees soft, bar against your thighs.",
   breathing="Brace before you lower; breathe out at the top.",
   mistakes=["Rounding your back", "Bar drifting away from your legs", "Squatting instead of hinging"],
   safety="Stop when you feel a strong hamstring stretch. Keep the bar touching your legs.",
   easier="Use dumbbells.", progress="Add 5–10 lb (2.5–5 kg) when every set hits the top of your rep range.")
ex("barbell-hip-thrust", "hinge", [["barbell", "bench"]], 2, "barbell", [0.5, 0.7], stab=2,
   why="One of the best exercises for strong glutes, with little stress on your back.",
   setup="Sit on the floor with your upper back against the side of a bench. Roll the bar over your hips. Use a pad.",
   adjust="Bench edge just below your shoulder blades.", position="Feet flat, shoulder-width, shins vertical at the top.",
   breathing="Breathe out as you drive your hips up.", mistakes=["Arching your back at the top", "Feet too far away"],
   safety="Use a bar pad; roll the bar off to the side if you can't finish a rep.",
   easier="Do bridges on the floor.", progress="Add 10 lb (5 kg) when every set hits the top of your rep range.")
ex("one-arm-kettlebell-swings", "hinge", [["kettlebells"]], 3, "single", [0.12, 0.18], tags=["backStress", "highImpact"], stab=1,
   why="A powerful hip exercise that also gets your heart rate up.",
   setup="Kettlebell on the floor a foot in front of you.", adjust="Feet a little wider than hips.",
   position="Hinge at the hips, grab the handle, hike it back between your legs.",
   breathing="Sharp breath out as your hips snap forward.", mistakes=["Squatting instead of hinging", "Lifting with your arms"],
   safety="Learn the hinge with a deadlift first. Keep your back flat.", easier="Do dumbbell deadlifts.",
   progress="Use a heavier bell when 15 crisp swings are easy.")
ex("pull-through", "hinge", [["cableMachine"]], 2, "cable", [0.15, 0.25], stab=3,
   why="Teaches the hip hinge with the cable guiding you. Good for glutes and hamstrings and easy on the back.",
   setup="Attach a rope to the lowest pulley.", adjust="Stand facing away, rope between your legs.",
   position="Feet wide, walk forward until the weight lifts.", breathing="Breathe out as you stand tall.",
   mistakes=["Pulling with your arms", "Rounding your back"], safety="Keep your arms relaxed and long.",
   easier="Use less weight and a smaller range.", progress="Add one plate when every set hits the top of your rep range.")
ex("band-good-morning", "hinge", [["bands"]], 1, "band", tags=["backStress"], stab=2,
   why="Trains the hip hinge at home with only a band.",
   setup="Stand on the band and loop it behind your neck/shoulders.", adjust="Choose a light band to start.",
   position="Feet hip-width, knees soft.", breathing="Breathe out as you stand.",
   mistakes=["Rounding your back", "Bending your knees too much"], safety="Use a smooth, controlled pace.",
   easier="Use a lighter band.", progress="Move to a heavier band when every set hits the top of your rep range.")

# ---------------- Single leg ----------------
ex("dumbbell-step-ups", "lunge", [["bench"]], 1, "dumbbell", [0.05, 0.08], tags=["kneeStress", "balance"], stab=2,
   why="Builds each leg on its own and improves balance. It's just like climbing stairs.",
   setup="Use a sturdy bench or step about knee height or lower. Start without dumbbells.",
   adjust="Lower the step if your knee goes above your hip.", position="Whole foot on the step.",
   breathing="Breathe out as you step up.", mistakes=["Pushing off the back foot", "Knee caving inward"],
   safety="Use a step that can't slide. Hold a wall for balance if needed.", easier="Use a lower step.",
   progress="Add dumbbells, then go heavier.")
ex("dumbbell-rear-lunge", "lunge", [["dumbbells"]], 2, "dumbbell", [0.06, 0.09], tags=["kneeStress", "balance"], stab=2,
   why="Works each leg, glutes and balance. Stepping back is easier on the knees than stepping forward.",
   setup="Hold a dumbbell in each hand at your sides.", adjust="Start without weights the first time.",
   position="Feet hip-width.", breathing="Breathe in as you step back; out as you return.",
   mistakes=["Front knee caving in", "Steps too short", "Leaning forward"], safety="Hold a wall if you wobble.",
   easier="Do split squats holding a support.", progress="Use heavier dumbbells.")
ex("split-squats", "lunge", [[]], 1, "bodyweight", tags=["kneeStress", "balance"], stab=2, next="dumbbell-rear-lunge",
   why="Builds single-leg strength with no equipment.", setup="Stand in a long stride.",
   adjust="Hold a chair or wall for balance.", position="Back heel up, torso tall.",
   breathing="Breathe in down, out up.", mistakes=["Front heel lifting", "Leaning forward"],
   safety="Only go as low as is comfortable for your knees.", easier="Make the movement smaller.",
   progress="Hold dumbbells.")
ex("bodyweight-walking-lunge", "lunge", [[]], 2, "bodyweight", tags=["kneeStress", "balance"], stab=1,
   why="Builds leg strength and coordination.", setup="Find room to walk 10 steps.", adjust="",
   position="Tall posture.", breathing="Steady breathing.", mistakes=["Knee caving", "Short steps"],
   safety="Use split squats if balance is hard.", easier="Do split squats.", progress="Hold dumbbells.")

# ---------------- Horizontal push ----------------
ex("leverage-chest-press", "hPush", [["chestPressMachine"]], 1, "machine", [0.25, 0.45], stab=3,
   why="Builds your chest, shoulders and the back of your arms. The machine guides the path so you can focus on form.",
   setup="Choose a light weight with the pin.",
   adjust="Set the seat so the handles line up with the middle of your chest.",
   position="Back flat on the pad, feet flat, hands on the handles.",
   breathing="Breathe out as you press; breathe in as you return.",
   mistakes=["Shoulders shrugging up toward your ears", "Locking your elbows hard", "Letting the weight stack slam"],
   safety="Use the foot lever (if there is one) to start and finish.", easier="Use a shorter range.",
   progress="Add one plate when every set hits the top of your rep range.")
ex("incline-push-up", "hPush", [[]], 1, "bodyweight", tags=["wristLoad"], stab=2, next="pushups",
   why="A push-up with your hands raised, so it's easier. Builds your chest, shoulders and arms.",
   setup="Hands on a counter, sturdy table or bench.", adjust="Higher surface = easier.",
   position="Hands just wider than shoulders, body in a straight line.",
   breathing="Breathe in as you lower; out as you push.", mistakes=["Hips sagging", "Elbows flared straight out"],
   safety="Make sure the surface can't move.", easier="Use a higher surface or a wall.",
   progress="When 3 sets of 15 are easy, use a lower surface, then the floor.")
ex("pushups", "hPush", [[]], 2, "bodyweight", tags=["wristLoad", "floorWork"], stab=1,
   why="The classic upper-body exercise; needs no equipment.", setup="Clear floor space.", adjust="",
   position="Hands under shoulders, body straight.", breathing="In down, out up.",
   mistakes=["Hips sagging", "Head dropping"], safety="Use knees or an incline if your form breaks.",
   easier="Incline push-ups.", progress="Slow the lowering to 3 seconds.")
ex("dumbbell-floor-press", "hPush", [["dumbbells"]], 1, "dumbbell", [0.08, 0.14], tags=["floorWork"], stab=2,
   why="A chest press you can do without a bench. The floor stops your elbows at a safe depth.",
   setup="Sit on the floor with the dumbbells on your thighs, then lie back.", adjust="",
   position="Knees bent, elbows at about 45° from your body.", breathing="Breathe out as you press.",
   mistakes=["Elbows flared straight out", "Bouncing elbows off the floor"], safety="Lower the dumbbells to the floor beside you when done.",
   easier="Use lighter dumbbells.", progress="Go up one dumbbell size.")
ex("dumbbell-bench-press", "hPush", [["dumbbells", "bench"]], 2, "dumbbell", [0.08, 0.14], stab=2,
   why="Builds chest, shoulders and triceps with a natural range of motion.",
   setup="Sit on the bench with the dumbbells on your thighs, then lie back as you bring them up.",
   adjust="Flat bench.", position="Feet flat, shoulder blades pulled back and down.",
   breathing="In as you lower, out as you press.", mistakes=["Elbows flared", "Arching your back off the bench"],
   safety="Lower to your thighs and sit up to finish; don't drop them out wide.", easier="Floor press.",
   progress="Go up one dumbbell size.")
ex("barbell-bench-press-medium-grip", "hPush", [["barbell", "bench", "rack"]], 3, "barbell", [0.3, 0.55], tags=["shoulderStress"], stab=1,
   why="The classic strength builder for your upper body.", setup="Set safety arms just above your chest height.",
   adjust="Eyes under the bar.", position="Grip slightly wider than shoulders, shoulder blades pinched.",
   breathing="Breathe in at the top, hold as you lower, breathe out as you press.",
   mistakes=["Bouncing off your chest", "Flaring elbows"], safety="Use safeties or a spotter.",
   easier="Dumbbell bench press.", progress="Add 5 lb (2.5 kg) when every set hits the top of your rep range.")

# ---------------- Horizontal pull ----------------
ex("seated-cable-rows", "hPull", [["cableMachine"]], 1, "cable", [0.3, 0.45], stab=3,
   why="Strengthens your upper back and arms, which helps posture and balances out pushing exercises.",
   setup="Attach the V-handle. Sit with your feet on the foot plates.",
   adjust="Slide back until your arms are straight with a slight lean forward.",
   position="Knees softly bent, chest up, back straight.", breathing="Breathe out as you pull.",
   mistakes=["Leaning far back to move the weight", "Shrugging your shoulders", "Rounding your back on the return"],
   safety="Keep the movement smooth; don't let the weight yank your arms forward.",
   easier="Use a lighter weight and pause at your stomach.", progress="Add one plate when every set hits the top of your rep range.")
ex("one-arm-dumbbell-row", "hPull", [["dumbbells", "bench"]], 1, "dumbbell", [0.1, 0.16], stab=3,
   why="Builds your upper back and arms with your body supported, so your lower back stays safe.",
   setup="Place one knee and the same-side hand on a bench.", adjust="",
   position="Back flat like a table, dumbbell hanging under your shoulder.",
   breathing="Breathe out as you pull.", mistakes=["Twisting your body", "Pulling with your arm instead of your back"],
   safety="Keep your back flat.", easier="Use a lighter dumbbell.", progress="Go up one dumbbell size.")
ex("bent-over-two-dumbbell-row", "hPull", [["dumbbells"]], 2, "dumbbell", [0.08, 0.13], tags=["backStress"], stab=2,
   why="Upper-back strength when you don't have a bench.", setup="Hold a dumbbell in each hand.", adjust="",
   position="Hinge forward to about 45°, back flat.", breathing="Out as you pull.",
   mistakes=["Rounding your back", "Standing up as you pull"], safety="Stop if your lower back tires.",
   easier="Support your head on a bench or wall.", progress="Go up one dumbbell size.")
ex("dumbbell-incline-row", "hPull", [["dumbbells", "bench"]], 1, "dumbbell", [0.08, 0.13], stab=3,
   why="A chest-supported row that's very easy on the lower back.", setup="Set an adjustable bench to a low incline.",
   adjust="", position="Lie chest-down on the bench, dumbbells hanging.", breathing="Out as you pull.",
   mistakes=["Lifting your chest off the pad"], safety="Very low risk.", easier="Lighter dumbbells.", progress="Heavier dumbbells.")
ex("inverted-row", "hPull", [["smithMachine"], ["barbell", "rack"]], 2, "bodyweight", stab=2,
   why="Builds upper-back strength using your body weight.", setup="Set a bar at waist height.",
   adjust="Higher bar = easier.", position="Hang under the bar, heels on the floor, body straight.",
   breathing="Out as you pull.", mistakes=["Hips sagging"], safety="Make sure the bar is locked.",
   easier="Raise the bar.", progress="Lower the bar.")
ex("bent-over-barbell-row", "hPull", [["barbell"]], 3, "barbell", [0.3, 0.45], tags=["backStress"], stab=1,
   why="Heavy upper-back strength.", setup="Bar on the floor or rack.", adjust="", position="Hinge to 45°, back flat.",
   breathing="Out as you pull.", mistakes=["Rounding your back", "Jerking the weight"], safety="Keep your back flat.",
   easier="Dumbbell rows.", progress="Add 5 lb (2.5 kg).")
ex("back-flyes-with-bands", "hPull", [["bands"]], 1, "band", stab=2,
   why="Strengthens your upper back and the backs of your shoulders using a band, for better posture.",
   setup="Loop a band around something sturdy at chest height, like a post or a door anchor.",
   adjust="Step back until the band has light tension with your arms straight out in front.",
   position="Feet hip-width, arms straight in front at chest height, slight bend in the elbows.",
   breathing="Breathe out as you open your arms; breathe in as you return.",
   mistakes=["Shrugging your shoulders", "Arching your lower back", "Letting the band snap back"],
   safety="Check the anchor is secure before each set.", easier="Step closer to the anchor or use a lighter band.",
   progress="Step further back or use a heavier band when every set hits the top of your rep range.")
ex("superman", "hPull", [[]], 1, "bodyweight", tags=["floorWork", "backStress"], stab=2,
   why="Strengthens the muscles along your back with no equipment, which helps posture.",
   setup="Lie face down on a mat.", adjust="",
   position="Arms stretched out in front, legs straight, forehead resting down.",
   breathing="Breathe out as you lift; breathe in as you lower.",
   mistakes=["Cranking your neck up to look forward", "Lifting too high", "Holding your breath"],
   safety="Lift only a few inches. Skip it if it pinches your lower back.", easier="Lift only your arms, or only your legs.",
   progress="Hold each lift for 2–3 seconds.")
ex("band-pull-apart", "rearDelt", [["bands"]], 1, "band", stab=2, role="accessory",
   why="Strengthens the small muscles at the back of your shoulders for better posture.",
   setup="Hold a light band in front of you at shoulder height.", adjust="Hands closer = harder.",
   position="Arms straight, shoulder-width.", breathing="Out as you pull apart.",
   mistakes=["Shrugging", "Bending your elbows a lot"], safety="Use a light band.", easier="Lighter band.", progress="Heavier band.")

# ---------------- Vertical push ----------------
ex("machine-shoulder-military-press", "vPush", [["shoulderPressMachine"]], 1, "machine", [0.15, 0.25], tags=["overhead", "shoulderStress"], stab=3,
   why="Builds strong shoulders and arms for lifting things overhead, with the machine guiding the path.",
   setup="Pick a light weight.", adjust="Seat height so the handles start at about shoulder level.",
   position="Back against the pad, feet flat.", breathing="Breathe out as you press.",
   mistakes=["Arching your back off the pad", "Locking elbows hard"], safety="Stop if you feel shoulder pinching.",
   easier="Shorter range.", progress="Add one plate when every set hits the top of your rep range.")
ex("dumbbell-shoulder-press", "vPush", [["dumbbells"]], 1, "dumbbell", [0.06, 0.1], tags=["overhead", "shoulderStress"], stab=2,
   why="Strengthens your shoulders and arms for everyday overhead reaching.",
   setup="Sit on a bench with back support, or stand.", adjust="",
   position="Dumbbells at shoulder height, palms forward or facing in.", breathing="Breathe out as you press.",
   mistakes=["Arching your back", "Pressing the weights forward instead of up"], safety="Sit with back support if your back tires.",
   easier="Lighter dumbbells, palms facing in.", progress="Go up one dumbbell size.")
ex("shoulder-press-with-bands", "vPush", [["bands"]], 1, "band", tags=["overhead", "shoulderStress"], stab=2,
   why="Shoulder strength at home with just a band.", setup="Stand on the band.", adjust="",
   position="Handles at shoulder height.", breathing="Out as you press.", mistakes=["Arching your back"],
   safety="Make sure the band is secure under your feet.", easier="Lighter band.", progress="Heavier band.")
ex("barbell-shoulder-press", "vPush", [["barbell", "rack"]], 3, "barbell", [0.2, 0.35], tags=["overhead", "shoulderStress", "backStress"], stab=1,
   why="Heavy overhead strength.", setup="Bar in the rack at upper-chest height.", adjust="",
   position="Grip just outside shoulders.", breathing="Brace, press, breathe out.", mistakes=["Leaning back"],
   safety="Squeeze your glutes to protect your back.", easier="Dumbbell press.", progress="Add 5 lb (2.5 kg).")
ex("side-lateral-raise", "lateralDelt", [["dumbbells"]], 1, "dumbbell", [0.03, 0.05], tags=["shoulderStress"], stab=2, role="accessory",
   why="Shapes and strengthens the sides of your shoulders.", setup="Light dumbbells at your sides.", adjust="",
   position="Slight bend in your elbows.", breathing="Out as you lift.", mistakes=["Swinging", "Lifting above shoulder height"],
   safety="Very light weights work best.", easier="Lighter weights.", progress="Add reps before weight.")
ex("lateral-raise-with-bands", "lateralDelt", [["bands"]], 1, "band", stab=2, role="accessory",
   why="Side-shoulder strength with a band.", setup="Stand on the band.", adjust="", position="Arms at sides.",
   breathing="Out as you lift.", mistakes=["Shrugging"], safety="", easier="Lighter band.", progress="Heavier band.")

# ---------------- Vertical pull ----------------
ex("wide-grip-lat-pulldown", "vPull", [["latPulldown"], ["cableMachine"]], 1, "cable", [0.35, 0.5], stab=3,
   why="Builds your back and arms. It's the machine version of a pull-up, so you can use less than your body weight.",
   setup="Pick a light weight.", adjust="Set the thigh pad so your legs are snug underneath it.",
   position="Grip the bar just outside your shoulders, lean back slightly, chest up.",
   breathing="Breathe out as you pull the bar to your upper chest.",
   mistakes=["Pulling the bar behind your neck", "Leaning way back and swinging", "Letting the bar yank your arms up"],
   safety="Stand up with the bar under control before letting go.", easier="Use a lighter weight and a slower pace.",
   progress="Add one plate when every set hits the top of your rep range.")
ex("band-assisted-pull-up", "vPull", [["pullUpBar", "bands"]], 2, "bodyweight", stab=2, next="chin-up",
   why="Builds toward a real pull-up; the band takes some of your weight.", setup="Loop a band over the bar.",
   adjust="Thicker band = more help.", position="Knee or foot in the band, hands shoulder-width.",
   breathing="Out as you pull.", mistakes=["Kicking", "Half reps"], safety="Step into the band carefully.",
   easier="Thicker band.", progress="Thinner band, then no band.")
ex("chin-up", "vPull", [["pullUpBar"]], 3, "bodyweight", stab=1, why="Full body-weight pull for back and biceps.",
   setup="Grip the bar palms facing you.", adjust="", position="Hang with arms straight.", breathing="Out as you pull.",
   mistakes=["Kipping", "Half reps"], safety="Lower under control.", easier="Band-assisted.", progress="Add weight.")
ex("straight-arm-pulldown", "vPull", [["cableMachine"]], 2, "cable", [0.1, 0.15], stab=3, role="accessory",
   why="Works your lats (the large back muscles) without much arm work.", setup="Straight bar on the high pulley.",
   adjust="", position="Arms straight, slight lean forward.", breathing="Out as you pull down.",
   mistakes=["Bending your elbows"], safety="", easier="Lighter weight.", progress="Add one plate.")

# ---------------- Legs: isolation ----------------
ex("seated-leg-curl", "kneeCurl", [["legCurl"]], 1, "machine", [0.15, 0.22], stab=3, role="accessory",
   why="Strengthens your hamstrings, which helps protect your knees.",
   setup="Pick a light weight.", adjust="Line up your knees with the machine's pivot point; the pad sits just above your heels.",
   position="Back against the pad, thigh pad snug.", breathing="Out as you curl.",
   mistakes=["Lifting your hips", "Letting the weight snap back"], safety="Control the return.",
   easier="Lighter weight.", progress="Add one plate when every set hits the top of your rep range.")
ex("lying-leg-curls", "kneeCurl", [["legCurl"]], 1, "machine", [0.15, 0.22], stab=3, role="accessory",
   why="Strengthens your hamstrings.", setup="Lie face down.", adjust="Knees just off the pad edge; ankle pad above your heels.",
   position="Hold the handles.", breathing="Out as you curl.", mistakes=["Hips lifting"], safety="", easier="Lighter.", progress="Add a plate.")
ex("ball-leg-curl", "kneeCurl", [["stabilityBall"]], 2, "bodyweight", tags=["floorWork"], stab=1, role="accessory",
   why="Hamstring curls at home using an exercise ball.", setup="Lie on your back, heels on the ball.", adjust="",
   position="Hips lifted.", breathing="Out as you curl.", mistakes=["Hips dropping"], safety="", easier="Smaller range.", progress="One leg.")
ex("leg-extensions", "kneeExt", [["legExtension"]], 1, "machine", [0.15, 0.25], stab=3, role="accessory",
   why="Strengthens the front of your thighs, which supports your knees.",
   setup="Pick a light weight.", adjust="Line up your knee with the machine's pivot; the pad sits on your lower shins.",
   position="Back against the pad, hold the handles.", breathing="Out as you straighten your legs.",
   mistakes=["Swinging the weight", "Slamming down"], safety="Use a smooth pace; skip it if it bothers your knees.",
   easier="Lighter weight, shorter range.", progress="Add one plate.")
ex("standing-dumbbell-calf-raise", "calves", [[]], 1, "bodyweight", stab=2, role="accessory",
   why="Strengthens your calves and ankles for walking, balance and stairs.",
   setup="Stand near a wall or counter.", adjust="Stand on a step edge for more range.",
   position="Feet hip-width.", breathing="Out as you rise.", mistakes=["Bouncing", "Rolling to the outside of your feet"],
   safety="Hold on for balance.", easier="Both feet, flat floor.", progress="Hold dumbbells or go one leg at a time.")

# ---------------- Glute accessory ----------------
ex("glute-kickback", "glute", [[]], 1, "bodyweight", tags=["floorWork"], stab=2, role="accessory",
   why="Targets your glutes.", setup="On hands and knees on a mat.", adjust="", position="Back flat.",
   breathing="Out as you lift.", mistakes=["Arching your back"], safety="", easier="Smaller range.", progress="Ankle weight or band.")

# ---------------- Core ----------------
ex("dead-bug", "core", [[]], 1, "bodyweight", tags=["floorWork"], stab=3, role="accessory",
   why="Trains your deep core muscles to protect your lower back. Very beginner-friendly.",
   setup="Lie on your back on a mat.", adjust="",
   position="Arms straight up, knees bent at 90° above your hips. Press your lower back into the floor.",
   breathing="Breathe out as you extend the opposite arm and leg.",
   mistakes=["Lower back arching off the floor", "Moving too fast", "Holding your breath"],
   safety="Make the movement smaller if your back lifts.", easier="Move only your legs.",
   progress="Straighten your legs further and slow down.")
ex("plank", "core", [[]], 1, "timed", tags=["floorWork", "wristLoad"], stab=2, role="accessory",
   why="Builds core strength that supports your back during every other exercise.",
   setup="On a mat.", adjust="", position="Forearms under shoulders, body in a straight line.",
   breathing="Keep breathing steadily. Don't hold your breath.", mistakes=["Hips sagging", "Hips too high"],
   safety="Stop when your form breaks, even if time isn't up.", easier="Knees down, or hands on a bench.",
   progress="Add 5–10 seconds.")
ex("side-bridge", "core", [[]], 2, "timed", tags=["floorWork"], stab=2, role="accessory",
   why="Strengthens the sides of your core for balance and back health.", setup="On a mat, on your side.", adjust="",
   position="Elbow under shoulder, body straight.", breathing="Steady breathing.", mistakes=["Hips dropping"],
   safety="", easier="Bottom knee down.", progress="Add time.")
ex("pallof-press", "core", [["cableMachine"], ["bands"]], 1, "cable", [0.06, 0.1], stab=3, role="accessory",
   why="Teaches your core to resist twisting, which protects your back. Done standing, no floor needed.",
   setup="Set a cable or band at chest height and stand side-on to it.", adjust="Step further away to make it harder.",
   position="Hold the handle at your chest, feet shoulder-width.", breathing="Breathe out as you press your arms out.",
   mistakes=["Letting your body twist toward the cable", "Shrugging"], safety="",
   easier="Stand closer.", progress="Add weight or step further away.")
ex("reverse-crunch", "core", [[]], 2, "bodyweight", tags=["floorWork"], stab=2, role="accessory",
   why="Works your lower abs.", setup="On your back.", adjust="", position="Knees bent over hips.",
   breathing="Out as you curl.", mistakes=["Swinging"], safety="", easier="Smaller range.", progress="Slower.")

# ---------------- Arms ----------------
ex("dumbbell-bicep-curl", "biceps", [["dumbbells"]], 1, "dumbbell", [0.05, 0.08], stab=2, role="accessory",
   why="Builds the front of your arms for carrying and lifting.", setup="A dumbbell in each hand.", adjust="",
   position="Elbows by your sides, palms forward.", breathing="Out as you curl.", mistakes=["Swinging", "Elbows drifting forward"],
   safety="", easier="Lighter.", progress="Next dumbbell up.")
ex("hammer-curls", "biceps", [["dumbbells"]], 1, "dumbbell", [0.05, 0.08], stab=2, role="accessory",
   why="Arm and grip strength.", setup="Dumbbells at your sides, palms facing in.", adjust="", position="Elbows by sides.",
   breathing="Out as you curl.", mistakes=["Swinging"], safety="", easier="Lighter.", progress="Heavier.")
ex("triceps-pushdown-rope-attachment", "triceps", [["cableMachine"]], 1, "cable", [0.1, 0.16], stab=3, role="accessory",
   why="Strengthens the back of your arms, which helps every pushing move.", setup="Rope on the high pulley.", adjust="",
   position="Elbows tucked by your sides.", breathing="Out as you push down.", mistakes=["Elbows flaring", "Leaning over the weight"],
   safety="", easier="Lighter.", progress="Add one plate.")
ex("dumbbell-one-arm-triceps-extension", "triceps", [["dumbbells"]], 1, "dumbbell", [0.04, 0.07], tags=["overhead"], stab=2, role="accessory",
   why="Strengthens the back of your arms.", setup="Sit with back support.", adjust="", position="Dumbbell overhead.",
   breathing="Out as you straighten.", mistakes=["Elbow flaring wide"], safety="", easier="Lighter.", progress="Heavier.")
ex("face-pull", "rearDelt", [["cableMachine"]], 1, "cable", [0.1, 0.15], stab=3, role="accessory",
   why="Strengthens the back of your shoulders and upper back for healthier shoulders and posture.",
   setup="Rope on the pulley at face height.", adjust="", position="Step back so the weight lifts.",
   breathing="Out as you pull toward your face.", mistakes=["Leaning back", "Using too much weight"], safety="Light weight works best.",
   easier="Lighter.", progress="Add reps, then weight.")

# ---------------- Conditioning ----------------
for cid, eq, name, lvl, tg in [
    ("walking-treadmill", [["cardio"]], "Treadmill walk", 1, []),
    ("recumbent-bike", [["cardio"]], "Recumbent bike", 1, []),
    ("elliptical-trainer", [["cardio"]], "Elliptical", 1, []),
    ("bicycling-stationary", [["cardio"]], "Bike", 1, []),
    ("rowing-stationary", [["cardio"]], "Rower", 2, ["backStress"]),
]:
    ex(cid, "conditioning", eq, lvl, "cardio", tags=tg, stab=3, role="accessory",
       why="Steady cardio burns extra calories and strengthens your heart without beating up your joints.",
       setup="Start at an easy pace for 2–3 minutes.", adjust="Set the seat or handles so you're upright and comfortable.",
       position="Relaxed shoulders, steady rhythm.", breathing="You should be able to talk in short sentences.",
       mistakes=["Going too hard too soon", "Holding the handrails tightly (treadmill)"],
       safety="Slow down if you feel dizzy or can't talk.", easier="Lower the speed or resistance.",
       progress="Add 2–5 minutes, then a little more resistance.")

if __name__ == "__main__":
    import json, sys
    json.dump(E, open(sys.argv[1], "w"), indent=0, ensure_ascii=False)
    print(len(E), "coach exercises")
