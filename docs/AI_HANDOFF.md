# RED ALERT REBORN — AI Studio Resume & Handoff Guide

**Last Updated:** `2026-12-29`  
**Current Version:** `0.18.0-stage18`  
**GitHub Repository:** `https://github.com/atatali692-beep/red-alert-reborn-4`  
**Current Gate:** **Stage 18 IMPLEMENTED (27/27 OGG) / STATIC-VERIFIED** (`13/13` SFX OGGs + `3/3` music stems unchanged + `11/11` EVA voice OGGs added & verified; Godot 4.8 runtime/CI check pending). **DO NOT start Stage 19** until Project Owner directs.  
**Primary User Language:** Respond to the Project Owner in clear, concise, friendly **Arabic** (keep GDScript, JSON keys, and code identifiers in **English**).

> **Note:** An older read-only snapshot from Stage 6 remains archived at `docs/AI_STUDIO_HANDOFF_READ_ONLY.md` for historical reference. Use **this file (`docs/AI_HANDOFF.md`)**, `docs/MASTER_DEVELOPMENT_ROADMAP.md`, `docs/PROJECT_STATUS.md`, and `docs/AUDIO_REPORT_STAGE18.md` as the current source of truth.

---

## 1. Quick Orientation

- **Game:** **RED ALERT REBORN** — Android-first, offline single-player, 2D isometric/dimetric RTS inspired by *Command & Conquer: Red Alert 2 / Yuri's Revenge* with **100% clean-room original IP**: **Aegis Alliance** vs **Iron Pact** (plus Arab-inspired fictional subfactions and 8 team colors).
- **Engine & Renderer:** **Godot Engine 4.8 Stable** (`gl_compatibility` / OpenGL ES 3.0), typed **GDScript**, landscape `1280×720` (`canvas_items`, `expand`).
- **Target Platform:** Android 9+ (API 28+), `arm64-v8a`, 3 GB RAM min / 4 GB preferred, `permissions/internet=false`.
- **Workspace Layout:**
  - `RED_ALERT_REBORN/` — Godot 4.8 game project (`project.godot`, `export_presets.cfg`, `default_bus_layout.tres`, `scenes/`, `scripts/`, `shaders/`, `data/`, `assets/`, `tests/`, `tools/`).
  - `docs/` — Roadmap, status, reports (incl. `AUDIO_REPORT_STAGE18.md`), previews, and handoff docs.
  - `.github/workflows/` — `godot-android-ci.yml` and `android-release-sign.yml` (`0.18.0-stage18`).

---

## 2. Current Status (`0.18.0-stage18`)

### Implemented in Code & Static-Verified (Through Stage 17 + Stage 18 Audio Partial)
- **Stages 1–7:** Core RTS vertical slice (**verified in real GitHub Actions CI Run `52561785709`, `e7dcb48a34`, `28.94 MB` ARM64 APK**).
- **Stages 8–9:** Strategic AI (`ai_manager.gd`), release signing workflow prep, `R8` fog shader (`fog_of_war.gdshader`), radar minimap (`minimap_view.gd`).
- **Stages 10–12 (`0.10.0–0.12.0`):** Arab-inspired subfactions + 8 team colors, `128×128` & `192×192` maps, cameo icon atlas, 2-col sidebar, lobby overlay, `CommandBus`, `StatsTracker`, `SaveManager`, symmetric roster (`13` units / `17` buildings / `8` warheads / `12` weapons), `WorldMap v2` (`zlib` `RARMAPV2`), Gem fields (`2×`), water depth, destructible/repairable bridges.
- **Stage 13 (`0.13.0-stage13`):** Chunked terrain cache (`terrain_chunk_cache.gd`), water shader, strategic zoom/LOD.
- **Stages 14–15 (`0.15.0-stage15`):** Dirty-rect `R8` fog + cliff LOS + 10 Hz minimap ping shapes; HPA* land/naval abstract chunk graph + cached BFS flow-field (`tests/run_stage15_tests.gd`).
- **Stage 16 (`0.16.0-stage16`):** `sprite_atlas_manager.gd`, `tools/pack_atlas_pages.py` (`2 × 2048×2048` pages, `50.8%` fill, `2.03 MB` ETC2 vs `24.0 MB`), split hull/turret orientation, damage states (`50%/25%`), construction unfold, radar/refinery anims (`tests/run_stage16_tests.gd`).
- **Stage 17 (`0.17.0-stage17`):** `data/biomes/biomes.json` (5 biomes), `biome_manager.gd` (auto-tile masks, capped crushable props), `weather_overlay.gd` (toggleable pooled `96`-particle rain/snow/sandstorm), `tests/run_stage17_tests.gd`.
- **Stage 18 (`0.18.0-stage18` — ASSETS COMPLETE / STATIC-VERIFIED):**
  - `default_bus_layout.tres` (`Master`, `Music`, `SFX` w/ `AudioEffectLimiter`, `Voice`) wired in `project.godot`.
  - `data/audio/audio_catalog.json` (`13` SFX + `3` music stems + `11` EVA cues, **`27/27` present**, `0` missing, **`0.673 MB` / `12.0 MB` budget**).
  - `tools/generate_audio_assets.py` (unchanged) → **16 original Ogg Vorbis files** (`13` SFX in `assets/audio/sfx/` + `3` loopable music stems in `assets/audio/music/`).
  - `tools/generate_eva_voices.py` → **11 real English female military-announcer EVA voice OGGs** in `assets/audio/eva/` synthesized via free open-source **Piper TTS** (`en_GB-cori-high`, Public Domain LibriVox recordings by Cori Samuel), normalized (`-16.2` to `-17.5 dB` mean, `-2.7` to `-6.7 dB` max), durations `0.72s–1.90s` (`< 2.60s` cooldown), `122.8 KB` total.
  - `scripts/core/audio_manager.gd` auto-loads all 27 `res://` OGGs, accurately reports any failed loads in `_missing_eva_keys`, enforces `MAX_SIMULTANEOUS_VOICES = 12`, rate-limits duplicate SFX, prioritizes EVA alerts, and guards against `_voice_player.playing` overlap.
  - `scripts/core/main.gd` triggers `crush_inf` and `build_deploy` spatial SFX (plus existing explosion/EVA hooks).
  - `tests/run_stage18_tests.gd` (updated for `missing_eva_count == 0`, 11 EVA files on disk, cooldown non-overlap) & `docs/AUDIO_REPORT_STAGE18.md`.

### Verification Boundaries (Critical — Never Overclaim)
1. **Verified in Real Godot 4.8 / Android CI:** **Stages 1–7 only** (`Run 52561785709`, `e7dcb48a34`).
2. **Locally Static-Verified Only (Python / `ffmpeg` inside container):**
   - `python3 RED_ALERT_REBORN/tools/validate_assets.py` → `[PASS]` (`39` registered assets, `5.25 MB` disk, `17.25 MB` raw RGBA VRAM, `~2.16 MB` est. ETC2/ASTC).
   - `python3 RED_ALERT_REBORN/tools/pack_atlas_pages.py` → `[PASS]` (`2 × 2048×2048` pages, `50.8%` fill, `2.03 MB` ETC2 vs `24.0 MB`).
   - All **27/27 `.ogg` files** verified via `OggS` magic, `ffprobe`, `ffmpeg -af volumedetect` & `silencedetect`, and SHA-256 (`0` silence, `0` clipping, `0` broken `res://` refs, all 16 existing SFX/music SHA-256 unchanged).
   - Python `AudioManager` priority queue, cooldown (`2.60s`), and `_voice_player.playing` overlap-guard simulation.
3. **Unverified (Requires Local Godot 4.8 / CI + Android Device):**
   - Godot 4.8 headless import & `gdlint` for `0.8.0` → `0.18.0-stage18`.
   - Runtime execution of `run_stage8..9_tests.gd` and `run_stage11..18_tests.gd` (plus wiring new suites into `.github/workflows/godot-android-ci.yml`).
   - Live speaker/Android audio playback & latency check, screenshots, and device profiling.

---

## 3. Architecture Highlights (`RED_ALERT_REBORN/`)

- **Autoloads (`project.godot`):** `DataRegistry`, `GameManager` — always access via `Services.data_registry(self)` / `Services.game_manager(self)`.
- **Key Additions Through Stage 18:**
  - `default_bus_layout.tres`, `data/audio/audio_catalog.json`, `assets/audio/sfx/*.ogg` (13), `assets/audio/music/*.ogg` (3), `assets/audio/eva/*.ogg` (11), `tools/generate_audio_assets.py`, `tools/generate_eva_voices.py`.
  - `scripts/world/`: `world_manager.gd`, `world_map_v2.gd`, `pathfinding_manager.gd`, `terrain_chunk_cache.gd`, `sprite_atlas_manager.gd`, `biome_manager.gd`, `weather_overlay.gd`, `isometric_renderer.gd`.
  - `data/biomes/biomes.json`, `tools/pack_atlas_pages.py`.
  - `scripts/core/audio_manager.gd` (`load_catalog`, `play_sfx_at`, `play_ui_sfx`, `set_music_state`, `get_missing_eva_keys`, `get_audio_stats`, non-overlap guard in `step()`).
- **Remaining Roadmap:** Run Godot 4.8 CI verification for **Stage 18**, then **Stages 19–35** (full rosters, MCV/garrison, naval, air, economy boosters, superweapons, layered AI, UI/save/triggers, dual campaigns, RMG, balance, profiling, replay, release).

---

## 4. Immediate Next Tasks for Resuming AI Account

1. **Run Real Godot 4.8 CI Verification for Stage 18:** Wire `run_stage11..18_tests.gd` into `.github/workflows/godot-android-ci.yml` and run `gdlint` + headless tests (incl. `run_stage18_tests.gd` after `.import`) + real speaker listening check + ARM64 APK export on `0.18.0-stage18`.
2. **Start Stage 19 Only After Owner Approval:** Do **not** begin Stage 19 (full Aegis & Iron Pact ground rosters + ballistic weapons) until Stage 18 CI sign-off is approved by the Project Owner.
3. **Asset Safety:** Never add PNGs/OGGs without registering SHA-256 metadata in `RED_ALERT_REBORN/assets/assets_manifest.json`.
