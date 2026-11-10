# Source for Balance/Resources/meals.json: simple meal ideas used for suggestions,
# meal plans and grocery lists. Nutrition is an estimate per serving.
#
# type    – breakfast, lunch, dinner, snack (a meal can have more than one)
# diet    – vegan ⊂ vegetarian; pescatarian meals contain fish; "omni" = contains meat
# contains – allergens: dairy, gluten, eggs, nuts, soy, fish, shellfish
# ing     – [name, amount, unit, aisle]  (aisle: produce, protein, dairy, pantry, frozen, bakery)

MEALS = []


def meal(id, name, types, diet, contains, kcal, p, c, f, fiber, minutes, ing, steps, budget=True):
    MEALS.append(dict(id=id, name=name, types=types, diet=diet, contains=contains, kcal=kcal, protein=p,
                      carbs=c, fat=f, fiber=fiber, minutes=minutes, budget=budget,
                      ing=[dict(n=i[0], q=i[1], u=i[2], a=i[3]) for i in ing], steps=steps))


# ---------- Breakfast ----------
meal("yogurt-bowl", "Greek yogurt berry bowl", ["breakfast", "snack"], "vegetarian", ["dairy", "nuts"], 330, 27, 34, 10, 6, 5,
     [["Nonfat plain Greek yogurt", 1, "cup", "dairy"], ["Mixed berries", 0.75, "cup", "produce"], ["Granola", 0.25, "cup", "pantry"], ["Almonds, sliced", 1, "tbsp", "pantry"]],
     ["Spoon yogurt into a bowl.", "Top with berries, granola and almonds."])
meal("veggie-egg-scramble", "Veggie egg scramble with toast", ["breakfast"], "vegetarian", ["eggs", "gluten"], 380, 24, 30, 17, 6, 12,
     [["Eggs", 3, "whole", "dairy"], ["Spinach", 1, "cup", "produce"], ["Bell pepper", 0.5, "whole", "produce"], ["Whole-wheat bread", 1, "slice", "bakery"]],
     ["Sauté chopped pepper and spinach in a nonstick pan.", "Add beaten eggs and stir until set.", "Serve with toast."])
meal("egg-white-wrap", "Egg white breakfast wrap", ["breakfast"], "vegetarian", ["eggs", "gluten", "dairy"], 320, 28, 30, 9, 4, 10,
     [["Liquid egg whites", 0.75, "cup", "dairy"], ["Whole-wheat tortilla", 1, "whole", "bakery"], ["Shredded cheese", 2, "tbsp", "dairy"], ["Salsa", 2, "tbsp", "pantry"], ["Spinach", 0.5, "cup", "produce"]],
     ["Cook egg whites with spinach.", "Fill the tortilla with eggs, cheese and salsa; roll up."])
meal("protein-oats", "Protein overnight oats", ["breakfast"], "vegetarian", ["dairy"], 410, 30, 52, 9, 8, 5,
     [["Rolled oats", 0.5, "cup", "pantry"], ["Protein powder", 1, "scoop", "pantry"], ["Milk or soy milk", 0.75, "cup", "dairy"], ["Chia seeds", 1, "tbsp", "pantry"], ["Banana", 0.5, "whole", "produce"]],
     ["Stir oats, protein powder, milk and chia in a jar.", "Refrigerate overnight; top with banana."])
meal("tofu-scramble", "Tofu scramble with potatoes", ["breakfast", "lunch"], "vegan", ["soy"], 390, 24, 36, 16, 7, 15,
     [["Firm tofu", 6, "oz", "protein"], ["Potato", 1, "small", "produce"], ["Spinach", 1, "cup", "produce"], ["Turmeric", 0.25, "tsp", "pantry"], ["Olive oil", 1, "tsp", "pantry"]],
     ["Microwave diced potato 3–4 minutes.", "Crumble tofu into an oiled pan with turmeric, potato and spinach.", "Cook until hot and lightly browned."])
meal("cottage-cheese-fruit", "Cottage cheese and fruit", ["breakfast", "snack"], "vegetarian", ["dairy"], 230, 25, 24, 3, 3, 3,
     [["Low-fat cottage cheese", 1, "cup", "dairy"], ["Pineapple or peaches", 0.5, "cup", "produce"]],
     ["Top cottage cheese with fruit."])
meal("pb-banana-toast", "Peanut butter banana toast", ["breakfast", "snack"], "vegan", ["gluten", "nuts"], 360, 13, 46, 15, 7, 5,
     [["Whole-wheat bread", 2, "slice", "bakery"], ["Peanut butter", 1.5, "tbsp", "pantry"], ["Banana", 1, "whole", "produce"]],
     ["Toast bread, spread peanut butter and top with sliced banana."])
meal("smoothie", "Berry protein smoothie", ["breakfast", "snack"], "vegetarian", ["dairy"], 300, 28, 38, 5, 6, 5,
     [["Frozen berries", 1, "cup", "frozen"], ["Protein powder", 1, "scoop", "pantry"], ["Milk or soy milk", 1, "cup", "dairy"], ["Spinach", 1, "cup", "produce"]],
     ["Blend everything until smooth."])

# ---------- Lunch ----------
meal("chicken-salad-bowl", "Grilled chicken salad bowl", ["lunch", "dinner"], "omni", [], 430, 40, 30, 16, 8, 15,
     [["Chicken breast", 5, "oz", "protein"], ["Mixed greens", 2, "cup", "produce"], ["Cherry tomatoes", 0.5, "cup", "produce"], ["Chickpeas", 0.33, "cup", "pantry"], ["Olive oil vinaigrette", 1.5, "tbsp", "pantry"]],
     ["Season and cook chicken in a pan, 5–6 minutes per side.", "Slice and serve over greens, tomatoes and chickpeas.", "Drizzle with dressing."])
meal("turkey-wrap", "Turkey and hummus wrap", ["lunch"], "omni", ["gluten"], 410, 32, 38, 13, 7, 5,
     [["Sliced turkey breast", 4, "oz", "protein"], ["Whole-wheat tortilla", 1, "whole", "bakery"], ["Hummus", 2, "tbsp", "pantry"], ["Lettuce and cucumber", 1, "cup", "produce"]],
     ["Spread hummus on the tortilla.", "Add turkey and veggies; roll up."])
meal("tuna-salad", "Tuna salad on greens", ["lunch"], "pescatarian", ["fish", "eggs"], 340, 34, 14, 16, 4, 8,
     [["Canned tuna in water", 1, "can", "protein"], ["Light mayo", 1, "tbsp", "pantry"], ["Celery", 1, "stalk", "produce"], ["Mixed greens", 2, "cup", "produce"], ["Whole-grain crackers", 6, "crackers", "pantry"]],
     ["Mix drained tuna with mayo and chopped celery.", "Serve on greens with crackers."])
meal("lentil-soup", "Lentil vegetable soup", ["lunch", "dinner"], "vegan", [], 360, 21, 56, 6, 16, 35,
     [["Dry lentils", 0.5, "cup", "pantry"], ["Carrot", 1, "whole", "produce"], ["Celery", 1, "stalk", "produce"], ["Canned diced tomatoes", 0.5, "can", "pantry"], ["Vegetable broth", 2, "cup", "pantry"]],
     ["Simmer everything 25–30 minutes until lentils are soft.", "Season with salt, pepper and cumin."])
meal("chicken-quinoa-bowl", "Chicken quinoa power bowl", ["lunch", "dinner"], "omni", [], 520, 42, 50, 16, 9, 20,
     [["Chicken breast", 5, "oz", "protein"], ["Quinoa (dry)", 0.33, "cup", "pantry"], ["Black beans", 0.33, "cup", "pantry"], ["Corn", 0.25, "cup", "frozen"], ["Salsa", 3, "tbsp", "pantry"], ["Avocado", 0.25, "whole", "produce"]],
     ["Cook quinoa.", "Cook and slice chicken.", "Layer quinoa, beans, corn, chicken, salsa and avocado."])
meal("chickpea-salad-sandwich", "Smashed chickpea sandwich", ["lunch"], "vegan", ["gluten"], 420, 17, 62, 12, 13, 8,
     [["Chickpeas", 0.75, "cup", "pantry"], ["Whole-wheat bread", 2, "slice", "bakery"], ["Dijon mustard", 1, "tsp", "pantry"], ["Celery", 1, "stalk", "produce"], ["Lettuce", 1, "leaf", "produce"]],
     ["Mash chickpeas with mustard and chopped celery.", "Pile onto bread with lettuce."])
meal("cottage-cheese-plate", "Cottage cheese snack plate", ["lunch", "snack"], "vegetarian", ["dairy", "gluten"], 380, 32, 36, 10, 5, 5,
     [["Low-fat cottage cheese", 1, "cup", "dairy"], ["Whole-grain crackers", 8, "crackers", "pantry"], ["Cucumber", 0.5, "whole", "produce"], ["Cherry tomatoes", 0.5, "cup", "produce"]],
     ["Arrange cottage cheese, crackers and veggies on a plate."])
meal("edamame-rice-bowl", "Teriyaki edamame rice bowl", ["lunch", "dinner"], "vegan", ["soy", "gluten"], 470, 24, 66, 11, 10, 15,
     [["Shelled edamame", 1, "cup", "frozen"], ["Brown rice (cooked)", 0.75, "cup", "pantry"], ["Broccoli", 1, "cup", "frozen"], ["Teriyaki sauce", 1.5, "tbsp", "pantry"]],
     ["Heat edamame and broccoli.", "Serve over rice with teriyaki sauce."])

# ---------- Dinner ----------
meal("salmon-veg", "Baked salmon, potatoes and green beans", ["dinner"], "pescatarian", ["fish"], 540, 38, 38, 24, 7, 30,
     [["Salmon fillet", 5, "oz", "protein"], ["Baby potatoes", 6, "oz", "produce"], ["Green beans", 1.5, "cup", "produce"], ["Olive oil", 1, "tsp", "pantry"], ["Lemon", 0.5, "whole", "produce"]],
     ["Roast halved potatoes at 425°F for 15 minutes.", "Add salmon and green beans to the pan; roast 12 more minutes.", "Finish with lemon."], budget=False)
meal("turkey-chili", "Turkey and bean chili", ["dinner", "lunch"], "omni", [], 480, 40, 44, 14, 13, 30,
     [["Lean ground turkey", 5, "oz", "protein"], ["Kidney beans", 0.5, "cup", "pantry"], ["Canned diced tomatoes", 0.5, "can", "pantry"], ["Onion", 0.5, "whole", "produce"], ["Chili powder", 2, "tsp", "pantry"]],
     ["Brown turkey and onion.", "Add beans, tomatoes and spices; simmer 20 minutes."])
meal("chicken-stir-fry", "Chicken vegetable stir-fry with rice", ["dinner"], "omni", ["soy", "gluten"], 520, 40, 56, 13, 6, 20,
     [["Chicken breast", 5, "oz", "protein"], ["Stir-fry vegetables", 2, "cup", "frozen"], ["Brown rice (cooked)", 0.75, "cup", "pantry"], ["Low-sodium soy sauce", 1, "tbsp", "pantry"], ["Olive oil", 1, "tsp", "pantry"]],
     ["Stir-fry sliced chicken in oil until cooked.", "Add vegetables and soy sauce; cook 5 minutes.", "Serve over rice."])
meal("sheet-pan-chicken", "Sheet-pan chicken and veggies", ["dinner"], "omni", [], 460, 42, 32, 17, 7, 35,
     [["Chicken thighs, skinless", 6, "oz", "protein"], ["Sweet potato", 1, "small", "produce"], ["Broccoli", 1.5, "cup", "produce"], ["Olive oil", 2, "tsp", "pantry"]],
     ["Toss everything with oil and seasoning.", "Roast at 425°F for 25–30 minutes."])
meal("shrimp-tacos", "Shrimp tacos with slaw", ["dinner"], "pescatarian", ["shellfish"], 440, 32, 44, 14, 7, 15,
     [["Shrimp", 5, "oz", "protein"], ["Corn tortillas", 3, "whole", "bakery"], ["Cabbage slaw mix", 1, "cup", "produce"], ["Lime", 0.5, "whole", "produce"], ["Greek yogurt (for sauce)", 2, "tbsp", "dairy"]],
     ["Cook seasoned shrimp 2–3 minutes per side.", "Fill warm tortillas with shrimp and slaw; top with lime-yogurt sauce."], budget=False)
meal("lean-beef-bowl", "Lean beef burrito bowl", ["dinner", "lunch"], "omni", ["dairy"], 560, 40, 52, 20, 11, 20,
     [["93% lean ground beef", 5, "oz", "protein"], ["Brown rice (cooked)", 0.66, "cup", "pantry"], ["Black beans", 0.33, "cup", "pantry"], ["Salsa", 3, "tbsp", "pantry"], ["Shredded cheese", 2, "tbsp", "dairy"], ["Lettuce", 1, "cup", "produce"]],
     ["Brown beef with taco seasoning.", "Layer rice, beans, beef, lettuce, salsa and cheese."])
meal("tofu-curry", "Chickpea and tofu curry", ["dinner"], "vegan", ["soy"], 520, 26, 54, 22, 12, 25,
     [["Firm tofu", 5, "oz", "protein"], ["Chickpeas", 0.5, "cup", "pantry"], ["Light coconut milk", 0.5, "cup", "pantry"], ["Curry paste", 1, "tbsp", "pantry"], ["Spinach", 2, "cup", "produce"], ["Brown rice (cooked)", 0.5, "cup", "pantry"]],
     ["Simmer curry paste, coconut milk, tofu and chickpeas 10 minutes.", "Stir in spinach until wilted.", "Serve over rice."])
meal("turkey-pasta", "Turkey meat sauce pasta", ["dinner"], "omni", ["gluten"], 560, 38, 66, 14, 9, 25,
     [["Lean ground turkey", 4, "oz", "protein"], ["Whole-wheat pasta (dry)", 2.5, "oz", "pantry"], ["Marinara sauce", 0.66, "cup", "pantry"], ["Zucchini", 0.5, "whole", "produce"]],
     ["Cook pasta.", "Brown turkey with diced zucchini; add marinara and simmer.", "Toss with pasta."])
meal("white-fish-rice", "Lemon white fish with rice and broccoli", ["dinner"], "pescatarian", ["fish"], 450, 38, 50, 9, 6, 20,
     [["Cod or tilapia", 6, "oz", "protein"], ["Brown rice (cooked)", 0.75, "cup", "pantry"], ["Broccoli", 1.5, "cup", "frozen"], ["Lemon", 0.5, "whole", "produce"], ["Olive oil", 1, "tsp", "pantry"]],
     ["Bake seasoned fish at 400°F for 12–15 minutes.", "Steam broccoli; serve with rice and lemon."])
meal("black-bean-burger", "Black bean burger and side salad", ["dinner", "lunch"], "vegetarian", ["gluten", "eggs"], 470, 22, 60, 15, 14, 15,
     [["Black bean burger patty", 1, "patty", "frozen"], ["Whole-wheat bun", 1, "whole", "bakery"], ["Mixed greens", 2, "cup", "produce"], ["Olive oil vinaigrette", 1, "tbsp", "pantry"]],
     ["Cook the patty as directed.", "Serve on a bun with a side salad."])

# ---------- Snacks ----------
meal("apple-pb", "Apple with peanut butter", ["snack"], "vegan", ["nuts"], 200, 5, 26, 9, 5, 2,
     [["Apple", 1, "whole", "produce"], ["Peanut butter", 1, "tbsp", "pantry"]], ["Slice apple and dip in peanut butter."])
meal("string-cheese-fruit", "String cheese and grapes", ["snack"], "vegetarian", ["dairy"], 170, 8, 20, 6, 1, 1,
     [["String cheese", 1, "stick", "dairy"], ["Grapes", 1, "cup", "produce"]], ["Enjoy together."])
meal("hard-eggs", "Hard-boiled eggs and veggies", ["snack"], "vegetarian", ["eggs"], 180, 13, 8, 10, 2, 2,
     [["Hard-boiled eggs", 2, "whole", "dairy"], ["Baby carrots", 1, "cup", "produce"]], ["Peel eggs; serve with carrots."])
meal("protein-shake", "Protein shake", ["snack"], "vegetarian", ["dairy"], 160, 26, 8, 3, 1, 2,
     [["Protein powder", 1, "scoop", "pantry"], ["Milk or soy milk", 1, "cup", "dairy"]], ["Shake or blend with milk and ice."])
meal("roasted-chickpeas", "Roasted chickpeas", ["snack"], "vegan", [], 190, 8, 26, 6, 7, 25,
     [["Chickpeas", 0.5, "cup", "pantry"], ["Olive oil", 1, "tsp", "pantry"]], ["Toss with oil and spices; roast at 400°F for 20–25 minutes."])
meal("edamame-snack", "Steamed edamame", ["snack"], "vegan", ["soy"], 190, 17, 14, 8, 8, 5,
     [["Shelled edamame", 1, "cup", "frozen"]], ["Microwave or steam; sprinkle with salt."])
meal("jerky-nuts", "Turkey jerky and almonds", ["snack"], "omni", ["nuts"], 220, 18, 9, 13, 2, 1,
     [["Turkey jerky", 1, "oz", "protein"], ["Almonds", 0.25, "cup", "pantry"]], ["Grab and go."], budget=False)
meal("hummus-veggies", "Hummus and veggies", ["snack"], "vegan", [], 160, 6, 18, 8, 6, 3,
     [["Hummus", 0.25, "cup", "pantry"], ["Cucumber and bell pepper", 1.5, "cup", "produce"]], ["Slice veggies and dip."])

if __name__ == "__main__":
    import json, sys
    for m in MEALS:
        cal = 4 * m["protein"] + 4 * m["carbs"] + 9 * m["fat"]
        assert abs(cal - m["kcal"]) / m["kcal"] < 0.15, (m["id"], cal, m["kcal"])
    json.dump(MEALS, open(sys.argv[1], "w"), indent=0, ensure_ascii=False)
    print(len(MEALS), "meals")
