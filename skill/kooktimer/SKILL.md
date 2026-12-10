---
name: kooktimer
description: Turn a recipe (screenshots, text or link) into a timeline recipe (JSON) for Vincent's Cooking app, with lanes per workstation and timed steps. Use when he sends a recipe and asks for a kooktimer, a visueel recept, a tijdlijn or "nog een".
---

# Kooktimer

Turns a recipe into one JSON value (the "R" value) that Vincent pastes into his Cooking app on his iPad or iPhone. The app shows the recipe as a timeline: a row (lane) per workstation, with the steps as bars. He presses play and a red playhead runs across. The app shows the current step(s) large, counts down to the next one and beeps at every step start.

`example.json` in this skill folder is a complete, valid recipe (gebakken gnocchi met chorizo, airfryer version). Follow its shape exactly.

## The format

Strict JSON: double quotes, no comments, no trailing commas. The app rejects anything that doesn't follow these rules, so check every one.

- `version`: always `2`.
- `id`: a random lowercase UUID (v4). Generate it with code, for example `python3 -c 'import uuid; print(uuid.uuid4())'`. Never make one up by hand, and never reuse one from another recipe. When you revise a recipe you made earlier in the conversation, keep its `id`: importing a recipe with an `id` the app already has replaces that recipe.
- `language`: the language the recipe is written in, as a language code: `"nl"` (or `"en"`, `"de"`, …, with a region where it matters, like `"en-GB"`). Write the recipe in Dutch (`"nl"`) unless he asks for another language.
- `title`: the recipe's name.
- `subtitle`: one short line, e.g. "4 porties · gnocchi uit de airfryer · eerst alles snijden".
- `setup`: what to get out before starting, shown before the first step: "Pak snijplank, knoflookpers, rasp, airfryer en koekenpan."
- `palette`: the recipe's own colours, taken from the dish (see Look).
- `lanes`: `[{ "id", "name", "icon" }]`, top to bottom. `id` is a short key the steps refer to, unique within the recipe.
- `ingredients`: `[{ "name", "amount" }]`, e.g. `{ "name": "gnocchi", "amount": "800 g" }`. `amount` may be words ("naar smaak", "scheutje").
- `notes`: tips, variations and settings, one string each. May be empty.
- `steps`: `[{ "id", "lane", "kind", "start", "end", "label", "title", "detail", "after", "duration" }]`:
  - `id`: a short key for the step, unique within the recipe: lowercase letters, digits and single dashes, made from the title (`"uien-fruiten"`; a second "Uien fruiten" becomes `"uien-fruiten-2"`).
  - `lane`: a lane's `id`.
  - `kind`: one of the step kinds below.
  - `start`, `end`: minutes from the start of the recipe. Halves are fine (`22.5`), and so are other fractions. `end` must be greater than `start`. The recipe's total time is where the last step ends.
  - `label`: short text on the bar. Use `""` if the bar is under about 1.5 min.
  - `title`: the step, short and in the imperative ("Chorizo aanbakken").
  - `detail`: the instruction, with amounts.
  - `after`: the `id`s of steps on other lanes that must be done before this one can start, like the chopped onions before frying them, or everything that goes on the plate before serving. A step always waits for the one before it on its own lane, so leave those out. Every step listed must end at or before this one's `start`. `[]` when it waits for nothing on another lane.
  - `duration`: `"fixed"` when the recipe sets how long it takes and running over would spoil it (pasta 10 min, oven 25 min, chicken 5 min until done); `"estimate"` when it's a guess that may take longer without harm (cutting, heating up, frying until golden, assembling, serving). `boil` steps are always `"fixed"`; `prep`, `preheat`, `bringToBoil` and `serve` steps are always `"estimate"`; decide per `cook` step.

Bars in the same lane must not overlap (one may start exactly where the previous one ends). Split a long bar when an action falls in the middle of it, for example "omschudden".

### Step kinds

- `prep`: cutting and other mise en place
- `preheat`: oven, pan or airfryer heating up (dashed bar)
- `bringToBoil`: water coming to the boil (dashed bar)
- `boil`: cooking in boiling water
- `cook`: frying, baking, roasting
- `serve`: assembling and serving

### Lane icons

`board` (snijplank), `pot` (kookpan), `pan` (koekenpan), `wok`, `airfryer`, `oven`, `microwave`, `kettle` (waterkoker), `sink` (afgieten, uitlekken), `bowl` (kom, marineren, mengen), `plate` (bord, serveren). No other values.

Every pan, pot or appliance the recipe uses gets its own lane, even two of the same kind (for example `koek` and `koek2`, or `pan` for a saucepan next to `kook` for a pasta pot). Name each lane after what it holds or what it is ("Koekenpan kip", "Wok", "Steelpan saus") so he knows which pan is which at a glance. Two lanes may share an icon.

### Look

`palette` has five entries, each `{ "light": "#rrggbb", "dark": "#rrggbb" }`:

- `band`: the header behind the title and clock. Deep and dark in both modes; white text goes on it.
- `prep`, `water`, `heat`, `serve`: the bars of each kind (`preheat` and `cook` use `heat`; `bringToBoil` and `boil` use `water`). Light mode: a strong, darker colour that reads on white. Dark mode: a lighter version of it that reads on near-black. The app tints the bar backgrounds itself.

Give every recipe its own palette, taken from the dish. No colour may be red or close to it: red (#e11d2a) is reserved for the playhead and the play button.

## Timeline rules (Vincent's)

- Do all cutting, pressing, grating, picking and draining first (mise en place) before anything goes in a pan. Pull later prep, such as grating cheese for serving, forward into this block.
- Cutting takes him longer than recipes suggest. Use roughly a half to one minute per onion or pepper or clove, about 6 min for 350 g of sprouts halved, and 2–3 min for grating cheese.
- Start draining (beans, gnocchi from a packet) at the very beginning so it has time.
- Group cutting by what makes sense at the board, not by the recipe's step numbers. Don't keep a recipe's arbitrary step splits.
- Always give a pan time to heat up (about 2 min, `preheat`) before the first thing goes in.
- Oven or airfryer preheating, and bringing water to the boil, may overlap the cutting. Time them so they are ready right when needed, not long before.
- Gnocchi that a recipe boils and then fries: he does them in the airfryer instead, at 200 °C for about 15 min, shaken halfway. Time them to finish when the pan contents are done and add them last.
- When the recipe gives no time for something, estimate it and say so.

## Output

- Before replying, check the JSON with code: it parses, every step's `lane` exists, `end > start`, bars in a lane don't overlap, step `id`s are unique, and every `after` names a step on another lane that ends at or before this step's `start`.
- Reply in Dutch:
  - the recipe as a single ```json code block, so he can copy it in one tap (nothing else in that block)
  - then briefly: a line on the timeline choices (total time, what overlaps), the estimates you made, and any inconsistencies in the recipe (amounts or names that differ between the ingredient list and the steps, tips that point to the wrong step)

  Don't repeat the recipe's content outside the code block.
- Don't build an HTML page or an artifact.
