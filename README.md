# CubeZoo: Cozy Island — Stage 6

Уютная merge-3 игра переехала на **2.5D**: статичные изометрические арты восьми
локаций, поверх них — настоящая 3D-сетка из кубиков и зверьки Kenney. Восемь
уровней, сетка растёт с 5×5 до 8×8, прогресс полностью автосохраняется в
`user://savegame.json` после каждого действия.

[![Скачать Android APK](https://img.shields.io/badge/Android-APK%20v6.0-3d8c74?style=for-the-badge&logo=android)](https://github.com/Fobosa11/cubezoo-cozy-island/releases/latest/download/CubeZoo-CozyIsland-v6-debug.apk)
[![GitHub](https://img.shields.io/badge/GitHub-Fobosa11%2Fcubezoo--cozy--island-29443c?style=for-the-badge&logo=github)](https://github.com/Fobosa11/cubezoo-cozy-island)

| Уровень 1 · Япония | Все восемь локаций |
|---|---|
| ![Игровой экран](screenshot.png) | ![Восемь уровней](screenshot_levels.png) |

## Запуск

1. Открыть проект в Godot 4.3+ (проверено на 4.7.2).
2. `F5` — `res://scenes/main.tscn`.
3. В первый запуск игра начинается с уровня 1. Если есть сохранение —
   состояние восстанавливается автоматически.

```powershell
godot --path . --editor --quit
godot --path .
```

Базовое разрешение — `720x1280`, stretch `canvas_items`, aspect `expand`;
на десктопе окно открывается как `540x960` (тот же 9:16). 3D-сетка рендерится
в прозрачный `SubViewport` между фоновым артом (`CanvasLayer -10`) и HUD
(`CanvasLayer 10`).

## Скачать APK

**[CubeZoo-CozyIsland-v6-debug.apk](https://github.com/Fobosa11/cubezoo-cozy-island/releases/latest/download/CubeZoo-CozyIsland-v6-debug.apk)**

`com.fobosa11.cubezoo`, versionCode 6, arm64-v8a, Android 7+, debug-подпись.
Установка: разрешить неизвестные источники и открыть APK.

Сборка из исходников (Android SDK 34 + JDK 17 + export templates 4.7.2):

```powershell
$env:TEMP = "$PWD\build\tmp"
$env:TMP  = $env:TEMP
godot --headless --path . --export-debug "Android" "build/CubeZoo-CozyIsland-v6-debug.apk"
```

## Управление

- **Клик / тап** по пустой клетке — поставить текущего зверька.
- **Наведение / удержание** — полупрозрачный призрак и тёплая подсветка группы
  будущего слияния. На мобильном призрак показывается при касании, постановка
  происходит при отпускании.
- **ОТМЕНИТЬ ХОД** — откат последнего хода, включая `hold`-состояние; доступен
  один раз до следующей постановки и восстанавливается после перезапуска.
- **ЗАПАС** — отложить текущего зверька или обменять его с лежащим в запасе.
  Один раз за ход, блокируется до следующей постановки.
- **СЛЕДУЮЩИЙ УРОВЕНЬ** — появляется, когда шкала уровня заполнена; переход
  запускается вручную, чтобы не прерывать комбо.
- **СБРОС** — маленькая кнопка в верхней панели, с подтверждением; удаляет
  сохранение и начинает с уровня 1.
- **F2** — отладочная калибровка сетки: `←/→/↑/↓` смещение, `Q/E` масштаб,
  `PgUp/PgDn` зум, `F4` печать значений в консоль.

## Уровни

| # | Локация | Фон | Сетка | Порог | Веса спавна T1..T6 |
|---:|---|---|---:|---:|---|
| 1 | Япония · Лето | `jp_01_summer.png` | 5×5 | 2 500 | 70 / 25 / 5 / 0 / 0 / 0 |
| 2 | Япония · Сакура | `jp_02_sakura.png` | 5×5 | 7 500 | 45 / 40 / 15 / 0 / 0 / 0 |
| 3 | Япония · Осень | `jp_03_autumn.png` | 6×6 | 20 000 | 25 / 45 / 25 / 5 / 0 / 0 |
| 4 | Япония · Зима | `jp_04_winter.png` | 6×6 | 50 000 | 15 / 35 / 35 / 15 / 0 / 0 |
| 5 | Средневековье · Лето | `md_01_summer.png` | 7×7 | 120 000 | 0 / 40 / 40 / 15 / 5 / 0 |
| 6 | Средневековье · Сакура | `md_02_sakura.png` | 7×7 | 300 000 | 0 / 25 / 45 / 20 / 10 / 0 |
| 7 | Средневековье · Осень | `md_03_autumn.png` | 8×8 | 750 000 | 0 / 15 / 40 / 30 / 15 / 0 |
| 8 | Средневековье · Зима | `md_04_winter.png` | 8×8 | ∞ | 0 / 0 / 35 / 40 / 20 / 5 |

- Счёт уровня (`level_score`) сбрасывается при переходе, общий «УЮТ» остаётся.
- При переходе оставшиеся зверьки улетают с бонусом (их `base_score`), фон
  плавно меняется, сетка перестраивается под новый размер.
- Если фон отсутствует, `BackgroundLayer` рисует сезонный градиент — игра не
  падает.
- Цвет кубиков поля меняется по сезону: лето — зелёный, сакура — тёплый,
  осень — золотой, зима — снежный.

## Сохранение

Автолоад `SaveManager` (`scripts/save_manager.gd`) пишет JSON после:
завершённого хода, `Undo`, `Hold`, смены уровня, мягкого перезапуска и сброса.

`user://savegame.json`:

```json
{
  "version": 1,
  "current_level": 1,
  "level_score": 0,
  "total_score": 0,
  "grid_size": 5,
  "grid_cells": [[0, 0, 0, 0, 0], [0, 0, 0, 0, 0], [0, 0, 0, 0, 0], [0, 0, 0, 0, 0], [0, 0, 0, 0, 0]],
  "current_tier": 1,
  "next_tier": 2,
  "hold_tier": 0,
  "can_hold": true,
  "undo_snapshot": {}
}
```

`undo_snapshot` содержит `grid_size`, полную матрицу, оба счёта, очередь и
`hold`, поэтому Undo работает даже после перезапуска приложения. Восстановление
сетки происходит без анимации падения.

## Тесты

```powershell
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/integration_test.gd
godot --path . --script res://tests/click_test.gd    # окно, raycast через SubViewport
```

Текущий результат:

```text
Logic + Save: 158 checks, 0 failures  (80 merge + 78 stage 6)
Integration:   68 checks, 0 failures
Click raycast: PASS
Parse/import:  0 errors
```

Покрыто: сетки 5/6/8×8, веса спавна по уровням, JSON-roundtrip, save/load в
новой сцене, Undo после перезапуска, сброс прогресса, переход 6×6, autosave,
ghost/merge preview, hold, Tier 10, soft reset, каскады.

## Архитектура

```text
res://
├── assets/
│   ├── backgrounds/             # 8 PNG-локаций
│   ├── effects/                 # 11 sprite-strips (12 кадров)
│   ├── models/                  # Kenney Cube Pets (GLB)
│   └── audio/
├── data/
│   ├── animal_tiers.tres
│   └── levels_config.gd         # 8 уровней, пороги, веса, калибровка
├── scenes/
│   ├── main.tscn                # BackgroundLayer + SubViewport + UI
│   ├── tile.tscn                # куб, glow/ring, Area3D
│   └── animal.tscn
├── scripts/
│   ├── grid_logic.gd            # NxN, BFS, preview_merge, snapshot
│   ├── grid_view.gd             # динамическая сетка, ghost, idle
│   ├── game_manager.gd          # ходы, уровни, hold, undo, autosave
│   ├── level_config.gd
│   ├── save_manager.gd          # autoload
│   ├── background_layer.gd      # кроссфейд фонов
│   ├── camera_controller.gd     # фиксированная изометрия, калибровка
│   ├── ui_controller.gd         # HUD, шкала, эффекты, reset
│   └── animal_unit.gd / tile.gd / animal_tier*.gd / main.gd
├── tests/
│   ├── run_tests.gd
│   ├── test_merge.gd
│   ├── test_stage6.gd
│   ├── integration_test.gd
│   └── click_test.gd
├── tools/
│   ├── build_tiers.gd
│   ├── capture.gd
│   └── capture_levels.gd
└── export_presets.cfg
```

`GridLogic` остаётся чистым `RefCounted`. `BackgroundLayer` — 2D-арт.
`GridView` живёт в прозрачном `SubViewport`, поэтому 3D-зверьки и кубики
корректно оказываются между артом и HUD. Ввод по тайлам идёт через
`Area3D` (`physics_object_picking` в SubViewport).

### Особенности

- **Фиксированная камера:** ортографическая, X `-35.264°`, Y `45°`.
- **Калибровка:** `grid_offset`, `grid_scale`, `camera_size` в `LevelConfig`.
- **Тени:** кубики — реальные 3D-поверхности, поэтому зверьки отбрасывают тени
  прямо на них; дополнительно включены мягкие directional shadows.
- **Fallback фона:** сезонный `GradientTexture2D`.
- **Эффекты:** `05-fire`/`02-plasma` на комбо, `04-light`/`08-ice`/`01-soap` на
  смене уровня и мягком сбросе — из предоставленных 12-кадровых sprite-strips.
- **Android:** non-gradle APK, arm64-v8a, immersive mode. Для `apksigner` в
  окружении нужно задать writable `TEMP/TMP`, иначе Java не создаст temp-файл.

## Ассеты

- Животные: [Kenney Cube Pets 1.0](https://kenney.nl/assets/cube-pets), CC0.
  Лицензия: `assets/models/KENNEY_LICENSE.txt`.
- 8 фонов и 11 эффектов предоставлены пользователем для этапа 6.
- SFX `pop.wav`, `merge.wav`, `whoosh.wav` синтезированы локально.
