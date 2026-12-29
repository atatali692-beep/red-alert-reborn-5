# Red Alert Reborn — Godot 4.8 Stable (Stage 9)

Modern HD 2D Isometric RTS inspired by classic real-time strategy gameplay, built with **original IP** (**Aegis Alliance** vs **Iron Pact**), **Godot Engine 4.8 Stable**, **GDScript**, and the **Compatibility Renderer (OpenGL ES 3.0)** targeting Android 9+ (API 28+, ARM64 `arm64-v8a`, landscape-locked).

## Run Locally (Godot 4.8 Stable)
1. Open Godot Engine **4.8 Stable**.
2. Import `RED_ALERT_REBORN/project.godot`.
3. Press **Run** (F5) to launch `res://scenes/main/main.tscn`.

## Validate Assets & Run Automated Headless Tests
```bash
python3 RED_ALERT_REBORN/tools/validate_assets.py
godot --headless --path RED_ALERT_REBORN -s res://tests/run_stage1_tests.gd
godot --headless --path RED_ALERT_REBORN -s res://tests/run_stage2_tests.gd
godot --headless --path RED_ALERT_REBORN -s res://tests/run_stage3_tests.gd
godot --headless --path RED_ALERT_REBORN -s res://tests/run_stage4_tests.gd
godot --headless --path RED_ALERT_REBORN -s res://tests/run_stage5_tests.gd
godot --headless --path RED_ALERT_REBORN -s res://tests/run_stage6_tests.gd
godot --headless --path RED_ALERT_REBORN -s res://tests/run_stage7_tests.gd
godot --headless --path RED_ALERT_REBORN -s res://tests/run_stage8_tests.gd
godot --headless --path RED_ALERT_REBORN -s res://tests/run_stage9_tests.gd
```

## Export Android Debug APK
Requires Godot 4.8 Stable export templates, JDK 17, and Android SDK (`platform-tools`, `platforms;android-36`, `build-tools;36.1.0`, `cmdline-tools;latest`). `export_presets.cfg` keeps `gradle_build/min_sdk=""` and `gradle_build/target_sdk=""` with `use_gradle_build=false` (Godot 4.8 template defaults: `minSdk 24` supporting Android 9+ / API 28+, `targetSdk 36`, `arm64-v8a` only):
```bash
mkdir -p build/android
godot --headless --verbose --path RED_ALERT_REBORN --export-debug "Android" "$PWD/build/android/red-alert-reborn-debug.apk"
```

Or trigger `.github/workflows/godot-android-ci.yml` on GitHub Actions. For signed release APK preparation, see `docs/RELEASE_SIGNING.md` and `.github/workflows/android-release-sign.yml`.
