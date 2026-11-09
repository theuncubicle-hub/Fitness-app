# Balance

Food and workout tracking in one iPhone app, with an Apple Watch companion.
"Balance" is a placeholder name.

## What's in it

- **Today**: calorie budget ring, protein/carbs/fat, meals, steps and active calories, weight.
- **Food logging**: search ~8,000 foods offline (USDA), scan barcodes (Open Food Facts), create your own foods, quick add, copy yesterday's meal.
- **Train**: routines, empty workouts, set logging with "previous" values, warm-up/drop/failure sets, rest timer, exercise library with ~850 demos.
- **Progress**: weight trend vs goal, weekly calories, workouts per week, per-exercise strength charts.
- **Apple Health**: saves food, weight and workouts; reads steps, active calories and scale weigh-ins.
- **Apple Watch**: start/end workouts, live heart rate and calories, mirrored to the phone.

## Privacy

All data is stored on the iPhone only (SwiftData, no cloud sync, no accounts).
The only network request is a barcode number sent to Open Food Facts when scanning.

## How builds work (no Mac needed)

| Workflow | When it runs | What it does |
| --- | --- | --- |
| **Build check** | Every change | Compiles the app on a cloud Mac. No Apple account needed. |
| **Send to TestFlight** | When you press the button | Builds and uploads the app to TestFlight. |

The food database is built in the cloud from USDA FoodData Central (`ci/build_foods.py`).
The exercise library comes from the public-domain [free-exercise-db](https://github.com/yuhonas/free-exercise-db) (`ci/build_exercises.py`).

## Project layout

- `project.yml` – project recipe (the cloud turns it into an Xcode project)
- `Balance/` – iPhone app
- `BalanceWatch/` – Apple Watch app
- `Shared/` – code used by both
- `.github/workflows/` – cloud build instructions
