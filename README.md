# cooking-aid

Cooking: a kitchen timer for recipes laid out as a timeline (iPad and iPhone, SwiftUI).
Recipes come in as JSON made by the `kooktimer` skill in Claude: copy it there, tap Plak in the app.

- `Cooking/`, `Cooking.xcodeproj`: the app. Debug builds are `com.nvie.cooking.dev` ("Cooking Dev", or `[branch]` off `main`), Release is `com.nvie.cooking`.
- `packages/CookingCore`: the recipe format (parsing, validation) and the timer logic. `swift test` in its folder.
- `skill/kooktimer`: the skill. `SKILL.md` describes the format; `example.json` is a complete recipe (CookingCore's tests parse it). `scripts/build-skill` packs it into `build/kooktimer.skill` to upload in Claude.
