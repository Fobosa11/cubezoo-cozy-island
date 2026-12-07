# CubeZoo: Cozy Island — Stage 7

Уютная merge-3 игра в 2.5D: восемь изометрических локаций, объёмные кубы поля,
зверьки Kenney, динамическая сетка 5×5…8×8 и полное автосохранение. На седьмом этапе добавлены бустер **«Ветер»**, бонусные клетки,
иней, сезонная погода, ACES-освещение, адаптивный звук и вибрация.

[![Скачать Android APK](https://img.shields.io/badge/Android-APK%20v7.1-3d8c74?style=for-the-badge&logo=android)](https://github.com/Fobosa11/cubezoo-cozy-island/releases/latest/download/CubeZoo-CozyIsland-v7.1-debug.apk)
[![GitHub](https://img.shields.io/badge/GitHub-Fobosa11%2Fcubezoo--cozy--island-29443c?style=for-the-badge&logo=github)](https://github.com/Fobosa11/cubezoo-cozy-island)

| Уровень 1 · Япония | Все восемь локаций |
|---|---|
| ![Игровой экран](screenshot.png) | ![Восемь уровней](screenshot_levels.png) |

## Запуск

1. Открыть проект в Godot 4.3+ (проверено на 4.7.2).
2. `F5` — `res://scenes/main.tscn`.
3. При наличии `user://savegame.json` прогресс восстанавливается автоматически.

```powershell
godot --path . --editor --quit
godot --path .
```

Базовое разрешение — `720x1280`, stretch `canvas_items`, aspect `expand`;
на десктопе окно открывается как `540x960` (9:16). 3D-сетка рендерится в
прозрачный `SubViewport` между фоновым артом (`CanvasLayer -10`) и HUD
(`CanvasLayer 10`).

## Скачать APK

**[CubeZoo-CozyIsland-v7.1-debug.apk](https://github.com/Fobosa11/cubezoo-cozy-island/releases/latest/download/CubeZoo-CozyIsland-v7.1-debug.apk)**

`com.fobosa11.cubezoo`, versionCode 8, arm64-v8a, Android 7+, debug-подпись.
Установка: разрешить неизвестные источники и открыть APK.

Сборка из исходников (Android SDK 34 + JDK 17 + export templates 4.7.2):

```powershell
$env:TEMP = "$PWD\build\tmp"
$env:TMP  = $env:TEMP
godot --headless --path . --export-debug "Android" "build/CubeZoo-CozyIsland-v7.1-debug.apk"
```

## Управление

- **Клик / тап** по пустой клетке — поставить текущего зверька.
- **Тап по занятой клетке** — выбрать этого зверька для «Ветра»; повторный тап
  снимает выбор. Стрелки ветра активны только при выбранном зверьке.
- **Наведение / удержание** — призрак и тёплая подсветка группы слияния.
  На мобильном призрак виден при касании, постановка — при отпускании.
- **ОТМЕНИТЬ ХОД** — откат последнего действия, включая `hold`, заряд и
  модификаторы; сохраняется после перезапуска.
- **ЗАПАС** — отложить/обменять текущего зверька. Один раз за ход.
- **ВЕТЕР** — при 100% заряда и выбранном зверьке одна из четырёх стрелок
  сдвигает только его на 1 клетку и запускает BFS-слияния.
- **ЗАРЯД 500** — мгновенно заполнить шкалу за 500 очков «Уюта».
- **СЛЕДУЮЩИЙ УРОВЕНЬ** — появляется при заполненной шкале, переход вручную.
- **СБРОС** — с подтверждением, начинает с уровня 1.
- **♪ / ×** — звук вкл/выкл.
- **F2** — отладочная калибровка: `←/→/↑/↓` offset, `Q/E` масштаб,
  `PgUp/PgDn` zoom, `F4` печать в консоль.

## Уровни

| # | Локация | Фон | Сетка | Порог | Веса T1..T6 |
|---:|---|---|---:|---:|---|
| 1 | Япония · Лето | `jp_01_summer.png` | 5×5 | 2 500 | 70 / 25 / 5 / 0 / 0 / 0 |
| 2 | Япония · Сакура | `jp_02_sakura.png` | 5×5 | 7 500 | 45 / 40 / 15 / 0 / 0 / 0 |
| 3 | Япония · Осень | `jp_03_autumn.png` | 6×6 | 20 000 | 25 / 45 / 25 / 5 / 0 / 0 |
| 4 | Япония · Зима | `jp_04_winter.png` | 6×6 | 50 000 | 15 / 35 / 35 / 15 / 0 / 0 |
| 5 | Средневековье · Лето | `md_01_summer.png` | 7×7 | 120 000 | 0 / 40 / 40 / 15 / 5 / 0 |
| 6 | Средневековье · Сакура | `md_02_sakura.png` | 7×7 | 300 000 | 0 / 25 / 45 / 20 / 10 / 0 |
| 7 | Средневековье · Осень | `md_03_autumn.png` | 8×8 | 750 000 | 0 / 15 / 40 / 30 / 15 / 0 |
| 8 | Средневековье · Зима | `md_04_winter.png` | 8×8 | ∞ | 0 / 0 / 35 / 40 / 20 / 5 |

Счёт уровня сбрасывается при переходе, общий «УЮТ» остаётся. При смене уровня
оставшиеся зверьки улетают с бонусом, фон плавно меняется, сетка перестраивается.

## Ветер и клетки

- **Сдвиг:** `GridLogic.shift_animal(cell, direction)` двигает **только
  выбранного** зверька, если целевая клетка свободна. `ICE`-зверька сдуть
  нельзя. Стоимость — 100% заряда; при заблокированном сдвиге заряд не
  списывается.
- **Заряд:** обычное слияние +15%, каждый каскадный шаг +35%, бонусная клетка
  +50%. Потолок 100%. Мгновенная зарядка — 500 очков «Уюта».
- **BONUS (сакура/золото):** появляется с шансом 20% после каждого 5-го хода
  (максимум 2 на поле). Слияние с такой клеткой даёт **×2 очков** и +50% заряда.
  Визуал: розовая крышка куба и мягкий контур.
- **ICE (иней):** 2–3 клетки на старте зимних уровней 4 и 8 и после Soft Reset.
  На такую клетку можно ставить зверька, но «Ветер» её не двигает. Иней тает
  при любом ортогонально соседнем слиянии (или слиянии на самой клетке).
- **Анимация:** сдвиг всех зверьков за `0.18с` (`TRANS_CUBIC`, `EASE_OUT`).

## Погода и звук

- `WeatherEffects` — `CanvasLayer` 5, `CPUParticles2D`:
  - Лето 1/5 — светлячки;
  - Сакура 2/6 — лепестки (из предоставленного листа сакуры);
  - Осень 3/7 — листья;
  - Зима 4/8 — снежинки (30 частиц).
- `AudioManager` (autoload) проверяет наличие:
  - `bgm_japan.ogg`, `bgm_medieval.ogg`, `ambient_nature.ogg`;
  - `sfx_wind.wav`, `sfx_ice_break.wav`, `sfx_bonus.wav`.
  Если файлы есть — плавный BGM-кроссфейд `1.0с`; если нет — безопасные
  фолбэки `whoosh.wav` / `pop.wav` / `merge.wav` без ошибок.
- Haptics: посадка 18 мс, ветер 25 мс, слияние 35 мс, каскад/Tier 6+ —
  двойной паттерн 45/60 мс.

## Сохранение

`SaveManager` пишет JSON после хода, `Undo`, `Hold`, сдвига, смены уровня,
Soft Reset и сброса. Схема:

```json
{
  "version": 1,
  "current_level": 1,
  "level_score": 0,
  "total_score": 0,
  "grid_size": 5,
  "grid_cells": [[0,0,0,0,0],[0,0,0,0,0],[0,0,0,0,0],[0,0,0,0,0],[0,0,0,0,0]],
  "cell_modifiers": [[0,0,0,0,0],[0,0,0,0,0],[0,0,0,0,0],[0,0,0,0,0],[0,0,0,0,0]],
  "boost_charge": 0,
  "turn_count": 0,
  "current_tier": 1,
  "next_tier": 2,
  "hold_tier": 0,
  "can_hold": true,
  "undo_snapshot": {}
}
```

`undo_snapshot` хранит сетку, `cell_modifiers`, оба счёта, заряд, `turn_count`,
очередь и `hold`, поэтому Undo и «Ветер» работают после перезапуска.

## Тесты

```powershell
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/integration_test.gd
godot --path . --script res://tests/click_test.gd
```

Текущий результат:

```text
Logic + Save: 221 checks, 0 failures  (80 merge + 78 stage 6 + 63 stage 7)
Integration:   95 checks, 0 failures
Click raycast: PASS
Parse/import:  0 errors
```

Покрыто: сетки 5/6/8×8, веса спавна, JSON-roundtrip, save/load в новой сцене,
Undo после перезапуска, сброс, переход 6×6, autosave, ghost/merge preview,
hold, Tier 10, soft reset, каскады, все четыре сдвига, ICE-блокировка,
merge после ветра, бонус ×2, заряд, таяние инея, модификаторы в сейве.

## Архитектура

```text
res://
├── assets/
│   ├── backgrounds/             # 8 PNG-локаций
│   ├── effects/                 # 11 sprite-strips + weather/ (petals, leaves, snow)
│   ├── models/                  # Kenney Cube Pets (GLB)
│   └── audio/                   # WAV SFX + optional OGG BGM/ambient
├── data/
│   ├── animal_tiers.tres
│   └── levels_config.gd         # 8 уровней, веса, калибровка
├── scenes/
│   ├── main.tscn                # BackgroundLayer + SubViewport + WeatherLayer + UI
│   ├── tile.tscn                # куб, unshaded cap, glow/ring, ICE/BONUS
│   └── animal.tscn
├── scripts/
│   ├── grid_logic.gd            # NxN, BFS, shift_grid, BONUS/ICE, boost
│   ├── grid_view.gd             # кубы, cap, тени, ghost, selection, сдвиг, idle
│   ├── game_manager.gd          # уровни, ходы, ветер, undo, autosave
│   ├── level_config.gd
│   ├── save_manager.gd          # autoload
│   ├── background_layer.gd
│   ├── camera_controller.gd     # фиксированная изометрия + F2
│   ├── weather_effects.gd       # сезонные частицы
│   ├── audio_manager.gd         # autoload, BGM/SFX/haptics
│   ├── ui_controller.gd         # HUD, ветер, звук, reset
│   └── animal_unit.gd / tile.gd / animal_tier*.gd / main.gd
├── tests/
│   ├── run_tests.gd
│   ├── test_merge.gd
│   ├── test_stage6.gd
│   ├── test_stage7.gd
│   ├── integration_test.gd
│   └── click_test.gd
├── tools/
│   ├── build_tiers.gd
│   ├── capture.gd
│   └── capture_levels.gd
└── export_presets.cfg
```

`GridLogic` — чистый `RefCounted`. `BackgroundLayer` — 2D-арт; 3D-зверьки и
кубы сетки живут в прозрачном `SubViewport`, поэтому оказываются между
артом и HUD. Ввод по тайлам идёт через `Area3D` (`physics_object_picking`).

### Особенности

- **Сетка:** объёмные кубы с сезонной крышкой; unshaded cap не пересвечивается
  на пустых клетках, мягкие blob-тени зверьков лежат поверх крышки.
- **Свет:** ACES tone mapping, `tonemap_white = 1.2`, ambient `#FFF8EE 0.45`,
  sun `0.65`, `glow_enabled = false`; материалы Kenney `roughness 0.75`,
  `metallic_specular 0.2`.
- **Калибровка:** `grid_offset`, `grid_scale = 5/N`, `camera_size = 11.6`;
  поле целиком помещается в экран на всех N (5…8).
- **Fallback фона:** сезонный `GradientTexture2D`.
- **Мобильный UI:** увеличенные шрифты, кнопки и touch-зоны; стрелки ветра
  включаются только после выбора зверька.
- **Android:** non-gradle APK, arm64-v8a, immersive mode; для `apksigner`
  нужен writable `TEMP/TMP`.

## Ассеты

- Животные: [Kenney Cube Pets 1.0](https://kenney.nl/assets/cube-pets), CC0.
  Лицензия: `assets/models/KENNEY_LICENSE.txt`.
- 8 фонов, 11 эффектов и листы сакуры/листьев/снежинок предоставлены
  пользователем для этапов 6–7.
- `pop.wav`, `merge.wav`, `whoosh.wav` синтезированы локально.
- BGM/ambient/SFX можно добавить в `assets/audio/`: имена файлов указаны выше.
