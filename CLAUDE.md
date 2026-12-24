# Project: Murim Path: The Meridian Breaker (วิถีแห่งมูริม: ปฐมบทผู้ทะลวงชีพจร)

## 1. Tech Stack & Engine Constraints
- **Engine:** Godot 4.x (GDScript, strict static typing enabled where practical)
- **Target Platform:** Web (HTML5 / WebGL)
- **Renderer:** Compatibility (OpenGL ES 3.0) — DO NOT use Forward+ shaders, compute shaders, or multi-threaded workers that require SharedArrayBuffer.
- **Visual Architecture:** 2.5D Hybrid Korean Murim Webtoon style. 3D flatland environments (MeshInstance3D) + 2D 8-directional character sprites (Sprite3D with Y-Billboard) + High-angle Isometric Orbit Camera.

## 2. Core Architectural Rules
- **Data-Driven Design (Strict):** NEVER hardcode class stats, skill damage multipliers, Qi costs, status chances, or item prices inside .gd scripts. Always load them via DataManager (Autoload) from `res://data/json/*.json`.
- **Decoupled Signal Architecture:** Use EventBus (Autoload) for cross-system communication (e.g., Combat logic <-> Combat HUD UI). UI scenes must never directly mutate unit stats.
- **2-Tier Persistence:**
  - Static DB: `res://data/json/` (classes.json, skills.json, statuses.json, items.json, quests.json, appearance.json, palettes.json, backgrounds.json, traits.json).
  - Dynamic Save DB: `user://save_slot_1.json` (maps to browser IndexedDB on Web export).

## 3. Directory Structure
```
res://
├── CLAUDE.md
├── assets/
│   ├── sprites/          # 8-way 2D sprite sheets (4-6 frames per action)
│   ├── models_3d/        # Low-poly flatland environment meshes
│   ├── textures/         # Hand-painted textures & UI icons
│   ├── fonts/            # NotoSansThai.ttf (OFL) — project default font, required for Thai on Web
│   └── audio/            # BGM & SFX
├── docs/
│   └── concept/          # Concept art, battle mock-up, Gemini prompts (.gdignore: Godot never imports it)
├── data/
│   └── json/             # classes, skills, statuses, items, quests, appearance, palettes, backgrounds, traits
├── scenes/
│   ├── battle/           # BattleScene.tscn, BattleGrid.gd
│   ├── camp/             # CampScene.tscn (one-screen overnight camp: job assignment, night watch, sleep)
│   ├── units/            # BaseUnit.tscn
│   ├── camera/           # OrbitCamera3D.tscn
│   ├── dev/              # Sprint2Sandbox.tscn (temporary main scene until BattleScene exists)
│   └── ui/               # CombatHUD.tscn, CampUI.tscn
└── scripts/
    ├── autoload/         # EventBus.gd, DataManager.gd, SaveManager.gd
    ├── combat/           # UnitStats.gd, TurnManager.gd, SkillExecutor.gd, StatusProcessor.gd
    ├── units/            # BaseUnit.gd, SpriteAtlas.gd (pure frame/direction maths)
    ├── camera/           # OrbitCamera3D.gd, SceneryFader.gd
    └── dev/              # sandbox scripts, not game code
```

## 4. Core Game Formulas (GDD Section 5)
- **Base Stats:** STR (Strength), AGI (Agility), CON (Constitution), INT (Inner Qi), SPI (Spirit).
- **Max HP:** `50 + (CON * 10) + (STR * 2)`
- **Max Qi:** `30 + (INT * 8) + (SPI * 2)` (Note: Class 0 Novice with blocked meridians overrides/caps Max Qi to 20-30 until Meridian Stage 1 breakthrough)
- **Initiative:** `AGI + floor(SPI / 2.0)`
- **Status Inflict Chance (%):** `clamp(base_chance + (attacker_stat - defender_resist_stat) * 2.0, 5.0, 95.0)`

## 5. Development Sprints
- **Sprint 1 (Current):** DataManager.gd, EventBus.gd, UnitStats.gd, and initial JSON schemas (classes.json, skills.json, statuses.json).
- **Sprint 2:** BattleGrid.gd (AStarGrid2D + MultiMeshInstance3D), OrbitCamera3D.gd (360° orbit + RayCast3D occlusion), BaseUnit.tscn (8-way angle calculation).
- **Sprint 3:** Alternating TurnManager.gd, Engagement (Opportunity Attack), Backstab flanking, Personal Qi deduction, Phase 1 Statuses.
- **Sprint 4:** CombatHUD.tscn (Bottom-left HP/Qi/Menus, Bottom-center Skill Bar 1-5/Q/R, Bottom-right Quick Items + End Turn).
- **Sprint 5:** CampScene.tscn (one-screen overnight camp: each member gets one job — Night Watch, Cooking, Maintenance, Treatment, Training, Rest; sleep recovery; night events resolved by watcher count), Closed-Door Seclusion for the 4-stage Meridian Breakthrough (only at inn / sect / master / player base, takes days, never in camp) & Day/Night cycle (is_night). Camp recovery values and night-event tables live in JSON, not in scripts.
- **Sprint 6:** 3-tier Copper/Silver/Gold economy, Information Guild, Chapter 1 Quests (1-4), and WebGL export verification.

## 6. Conventions
- All `.gd`, `.json` and `.md` files must be plain UTF-8 text — never Word/.docx.
- Verify Sprint 1 headless (exit code 0 = pass): `godot --headless --path . --script res://TestSprint1.gd`
- Verify SaveManager headless (exit code 0 = pass): `godot --headless --path . --script res://TestSaveManager.gd`
- Verify character data headless (exit code 0 = pass): `godot --headless --path . --script res://TestCharacterData.gd`
- Verify camera and BaseUnit headless (exit code 0 = pass): `godot --headless --path . --script res://TestSprint2.gd`
- After a fresh clone run `godot --headless --path . --import` once before the tests.
- Commit `.uid` and `.import` files.

## 7. Web Deployment
- Export preset "Web" (`export_presets.cfg`) → `build/web/index.html`. Thread Support stays OFF (no COOP/COEP headers needed on shared hosting).
- Copy `deploy/web/.htaccess` into `build/web/` before uploading (wasm MIME, gzip, `no-cache` so .wasm/.pck never mismatch after an update).
- Thai text needs the embedded font (`gui/theme/custom_font`) and `internationalization/locale/include_text_server_data=true` (Thai line breaking). Never remove either.
- Saves live in browser IndexedDB and can be wiped; keep autosaving through SaveManager and keep the Export/Import save buttons in the UI.

## 8. Character Art (hand-drawn, GDD "การออกแบบตัวละคร")
- Webtoon "smart" proportions (~6 heads on sprites), 2-tone cel shading, ~4px ink outline. Not chibi.
- Every frame is hand-drawn. Frame 288×288 px, unit ~207 px tall, pivot bottom-center. Draw S, SE, E, NE, N; mirror the other 3.
- Keep sprites sharp:
  - Camera zoom must never draw a unit larger than ~1.3× its native height (~270 screen px for a 207 px unit). Measure in real device pixels, so high-DPI phones count.
  - Sprite3D uses `texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS`, and sheets are imported with mipmaps on. Never nearest filtering. Pad atlas frames so neighbours don't bleed.
  - Artists keep masters at 576×576 px (2×, 8px outline); the export script downsizes to 288. Never upscale a sprite.
  - One sheet is 13×12 frames = 3744×3456 px (~17 MB VRAM with mipmaps). Never exceed 4096 px per side (mobile WebGL limit), and keep body sheets loaded per battle to about 6.
  - The ink outline is part of the drawing. Export scripts must not add another outline, glow or shadow around the silhouette (it fills the gaps between hair strands).
  - Dialogue and character-creator screens use separate portrait art, never an enlarged sprite.
- One body sheet = body + outfit + weapon for one class line/tier/body (31 frames × 5 directions = 155). Never split outfit or weapon into separate layers.
- The head is the only separate layer: it follows a per-frame neck offset (magenta `#FF00FF` marker pixel). BaseUnit = 2 Sprite3D layers (body, head).
- Equipment changes stats only, never the sprite. Weapon tier = shader glow at the weapon tip.
- Faction colors are baked per palette at export (VRAM-compressible). Only head sheets are recolored at runtime (skin/hair).
- Sheet ids, head parts, presets, palettes, frame counts: `appearance.json` / `palettes.json`. Never hardcode them.

## 9. Camera & BaseUnit
- 1 tile = 1 world unit = 144 px of sprite. The battle camera is orthographic, so every unit has the same screen scale and the 1.3× cap is exact.
- Drawn direction = unit facing relative to the camera yaw (S faces the viewer). Never store a screen direction on a unit; store its world `facing`.
- BaseUnit stretches its billboard by 1/cos(tilt) so art is not squashed when seen from above.
- Scenery that can hide units needs a collider on physics layer 2 ("occluder"), as a child of its MeshInstance3D. Fading goes through SceneryFader: `GeometryInstance3D.transparency` does nothing in the Compatibility renderer. Custom scenery shaders must expose `fade_alpha`.
- Each body sheet `<id>.png` ships with `<id>.json` = `{"neck": [[x, y], ...155]}` in frame pixels, taken from the magenta marker. Import sheets as VRAM Compressed with mipmaps.
- `placeholder.png` (body, head) is an AI test drawing used until real sheets exist; a real sheet at its `texture` path replaces it automatically. Do not ship it.
