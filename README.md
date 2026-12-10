# cooking-aid

Cooking: a kitchen timer for recipes laid out as a timeline (iPad and iPhone, SwiftUI).
Recipes come in as JSON made by the `kooktimer` skill in Claude: copy it there, tap Plak in the app.

- `Cooking/`, `Cooking.xcodeproj`: the app. Debug builds are `com.nvie.cooking.dev` ("Cooking Dev", or `[branch]` off `main`), Release is `com.nvie.cooking`.
- `packages/CookingCore`: the recipe format (parsing, validation) and the timer logic. `swift test` in its folder.
- `skill/kooktimer`: the skill. `SKILL.md` describes the format; `example.json` is a complete recipe (CookingCore's tests parse it). `scripts/build-skill` packs it into `build/kooktimer.skill` to upload in Claude.

## Recipe format versions

A recipe's `version` is its format (`Recipe.formatVersion`, `packages/CookingCore/Sources/CookingCore/Recipe.swift`). The app reads older versions by migrating them up while reading (`Migrations.swift`), and doesn't read newer ones: those show a question mark. Anything new in what's stored raises it, an optional key too.

`Recipe.lastTestFlightVersion` is the version the last TestFlight build reads. While `formatVersion` runs ahead of it, a dev build labels the library with both, and opening a recipe TestFlight still reads asks first: Open a Copy saves a copy in the new version (`[dev v2] <title>`), so the original keeps reading in TestFlight. `scripts/check-format-version` checks that it's never newer than `formatVersion`.

### Shipping a TestFlight build

1. Raise `Recipe.lastTestFlightVersion` to `Recipe.formatVersion` (and CookingCore's `RecipeTests`), and add the build to the table below.
2. If the format version changed since the last build, update every device together: the last build can't read the new recipes. Its changelog says so to testers.
3. Move the changelog's "Unreleased" under the build's heading ([`CHANGELOG.md`](CHANGELOG.md)).
4. Commit, archive and upload that commit (clean working tree), then tag it.

| Build | Date | Format version |
| ----- | ---- | -------------- |

No TestFlight build yet. Until there is one, `lastTestFlightVersion` is 1: what the dev builds on the devices read before 2026-12-10.

## Later

- Tactics (`~/Projects/tactics`) keeps its boards the same way: format versions with migrations on reading, a dev build's safe copies, a local store synced through CKSyncEngine. These could become one shared library for both apps.
