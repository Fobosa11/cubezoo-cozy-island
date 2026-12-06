# CubeZoo: Cozy Island

Уютная merge-3 игра про кубических зверьков на процедурно раскрашенной воксельной
диораме острова. Godot 4.3+ / GDScript 2.0, портрет 9:16, вся игровая логика
отделена от 3D-сцены и проверяется headless-тестами.

[![Скачать Android APK](https://img.shields.io/badge/Android-APK%20v5.0-3d8c74?style=for-the-badge&logo=android)](https://github.com/Fobosa11/cubezoo-cozy-island/releases/latest/download/CubeZoo-CozyIsland-v5-debug.apk)
[![GitHub](https://img.shields.io/badge/GitHub-Fobosa11%2Fcubezoo--cozy--island-29443c?style=for-the-badge&logo=github)](https://github.com/Fobosa11/cubezoo-cozy-island)

| Игровой режим | Осмотр острова |
|---|---|
| ![Игровой режим](screenshot.png) | ![Осмотр острова](screenshot_island.png) |

## Запуск

1. Открыть папку проекта в Godot 4.3+ (проверено на 4.7.2).
2. Запустить `F6`/`F5` — стартовая сцена `res://scenes/main.tscn`.

CLI:

```powershell
godot --path . --editor --quit      # импорт ассетов
godot --path .                      # запуск игры
```

Базовое разрешение — `720x1280`, stretch `canvas_items`, aspect `expand`.
Для десктопа окно по умолчанию масштабируется до `540x960` (тот же 9:16).

## Скачать APK

Готовый Android-билд: **[CubeZoo-CozyIsland-v5-debug.apk](https://github.com/Fobosa11/cubezoo-cozy-island/releases/latest/download/CubeZoo-CozyIsland-v5-debug.apk)**
(`com.fobosa11.cubezoo`, versionCode 5, arm64-v8a, подписан debug-ключом).

Установка: разрешить установку из неизвестных источников и открыть APK.
Для сборки из исходников нужны Android SDK 34, JDK 17 и export templates 4.7.2:

```powershell
$env:TEMP = "$PWD\build\tmp"   # apksigner создаёт временные файлы здесь
$env:TMP  = $env:TEMP
godot --headless --path . --export-debug "Android" "build/CubeZoo-CozyIsland-v5-debug.apk"
```

## Управление

- **Клик / тап** по пустой клетке — поставить текущего зверька.
- **Удержание / наведение** показывает полупрозрачного призрака и тёплую
  подсветку будущей группы слияния.
- **ОТМЕНИТЬ ХОД** — откатить последний ход. Один раз на ход.
- **ЗАПАС** — отложить текущего зверька (пустой слот) или поменять его с
  лежащим в запасе. Один раз за ход, до следующей постановки.
- **ОСТРОВ** — плавно отъехать на `size = 16`, осмотреть диораму свайпом и
  зумом; повторное нажатие возвращает игровой ракурс.
- Мягкий перезапуск происходит автоматически, Game Over нет.

## Правила

- Поле 5×5, индексы `(0,0)…(4,4)`.
- После размещения запускается BFS по 4 ортогональным соседям того же уровня.
- Группа из 3+ зверьков исчезает.
- Очки: `base_score * group_size * combo_multiplier`.
  Первый каскад — `×1.0`, каждый следующий — `+0.5` (`×1.5`, `×2.0`, …).
- На месте слияния появляется зверь уровня `T+1`. Старшие уровни спавнятся
  только слиянием.
- Слияние Льва (Tier 10) очищает клетку и даёт бонус **+50 000**.
- Если после всех каскадов свободных клеток нет:
  1. ввод блокируется (`RESETTING`);
  2. все зверьки улетают вверх;
  3. начисляется бонус за каждого — его `base_score`;
  4. поле очищается, выдаётся новая стартовая пара.
- Стартовый пул: Пчела 60 %, Цыплёнок 30 %, Кролик 10 %.

### Прогрессия

| Tier | Зверёк | Очки | Spawn |
|---:|---|---:|---:|
| 1 | Bee / Пчела | 10 | 60 % |
| 2 | Chick / Цыплёнок | 30 | 30 % |
| 3 | Rabbit / Кролик | 90 | 10 % |
| 4 | Clownfish / Рыбка | 250 | — |
| 5 | Penguin / Пингвин | 700 | — |
| 6 | Fox / Лиса | 2 000 | — |
| 7 | Pig / Свинка | 5 000 | — |
| 8 | Panda / Панда | 12 000 | — |
| 9 | Tiger / Тигр | 30 000 | — |
| 10 | Lion / Лев | 100 000 | — |

Таблица хранится в `res://data/animal_tiers.tres` (типизированные
`AnimalTier`-ресурсы). Пересобрать:

```powershell
godot --headless --path . --script res://tools/build_tiers.gd
```

## Тесты

```powershell
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/integration_test.gd
godot --path . --script res://tests/click_test.gd    # окно, synthetic raycast
```

Текущий результат:

```text
Logic:       80 checks, 0 failures
Integration: 52 checks, 0 failures
Click raycast: PASS
Parse/import:  0 errors
```

Покрыто: одиночные/L-слияния, каскады 2 и 3 шагов, Tier 10, snapshot/restore,
`preview_merge` без мутации, `swap_hold`, hold/undo в сцене, ghost/highlight,
камера «Остров», заполнение поля и мягкий перезапуск.

## Что добавлено на этапе 5

- **Диорама:** `island_diorama.glb` из предоставленного Meshy USDZ. Конвертер
  `tools/convert_island_usdz.py` извлекает меш, нормализует размер и запекает
  пастельные vertex colors (трава, вода, дерево, крыши). При нехватке модели
  `DioramaController` строит процедурный холм с мельницей и деревьями.
- **Атмосфера:** океан, кольцо пены, мягкая тень под островом, 4 воксельных
  облака на орбите с медленным дрейфом и покачиванием.
- **Освещение:** SSAO (`radius 0.8`, `intensity 1.5`), солнечный свет `0.85`,
  травяные тайлы `#86D68E`, мягкие тени.
- **Камера:** игровой ракурс `size 11.6`, режим осмотра `size 16`, tween `0.5 c`,
  горизонтальная орбита, зум колесом/пинчем.
- **Ghost preview:** при наведении/удержании появляется полупрозрачный зверёк;
  `GridLogic.preview_merge()` (BFS без изменения сетки) подсвечивает всю группу
  тёплым кольцом/glow, а зверьки пульсируют.
- **Корзинка:** пустой слот забирает текущего и тянет следующего из очереди;
  заполненный — меняет зверьков. Блокируется до следующей постановки.
- **Живость:** каждые 2.5–4.0 с случайный зверёк прыгает или поворачивает голову
  на ±15°; squash & stretch и fly-away сохранены.

## Архитектура

```text
res://
├── assets/
│   ├── models/
│   │   ├── animal-*.glb          # Kenney Cube Pets
│   │   ├── island_diorama.glb    # конвертированный остров
│   │   └── Textures/colormap.png
│   └── audio/                    # pop.wav, merge.wav, whoosh.wav
├── data/animal_tiers.tres
├── scenes/
│   ├── main.tscn
│   ├── tile.tscn                 # трава, glow/ring, Area3D
│   └── animal.tscn
├── scripts/
│   ├── grid_logic.gd             # BFS, preview_merge, swap_hold, snapshot
│   ├── grid_view.gd              # тайлы, ghost, merge highlight, idle
│   ├── animal_unit.gd            # drop/squash/merge/fly/idle/ghost
│   ├── game_manager.gd           # ход, очередь, hold, undo, soft reset
│   ├── diorama_controller.gd     # модель, материалы, океан, облака, свет
│   ├── camera_controller.gd      # игровой/обзорный ракурс, орбита, зум
│   ├── ui_controller.gd          # HUD, превью, hold, остров, комбо
│   └── ...
├── tests/
│   ├── run_tests.gd
│   ├── test_merge.gd
│   ├── integration_test.gd
│   └── click_test.gd
├── tools/
│   ├── build_tiers.gd
│   ├── capture.gd
│   └── convert_island_usdz.py
└── export_presets.cfg
```

`GridLogic` — `RefCounted` без Node/UI/рендера. `GridView` только отображает
состояние, `GameManager` управляет ходом, `UIController` — пассивный наблюдатель
сигналов.

### Технические детали

- **Fallback животного:** нет `.glb` → цветной `BoxMesh 0.7³` по Tier.
- **Нормализация Kenney:** общий AABB, масштаб под тайл, центрирование по X/Z и
  посадка низом на поверхность травы.
- **Падение:** `y=3.0 → 0.5` за `0.15 с` (`TRANS_QUAD/EASE_IN`), squash
  `(1.3, 0.6, 1.3)` `0.08 с`, возврат `ELASTIC` `0.2 с`.
- **Combo SFX:** `pitch_scale = 1.0 + 0.08 * cascade_index`.
- **Undo snapshot:** `previous_grid_state`, `previous_score`,
  `previous_current_tier`, `previous_next_tier`, а также состояние запаса.
- **Android:** preset `Android`, arm64-v8a, immersive mode, package
  `com.fobosa11.cubezoo`, версия 5.0. Шаблон non-gradle.

## Ассеты и лицензии

- Животные: [Kenney Cube Pets 1.0](https://kenney.nl/assets/cube-pets), CC0.
  Лицензия: `assets/models/KENNEY_LICENSE.txt`.
- Остров: конвертация пользовательского
  `Meshy_AI_Whimsical_Island_Haven_20261206_generate.usdz`; исходная USDZ-сцена
  содержит один неокрашенный меш, поэтому цвета запечены конвертером.
- `pop.wav`, `merge.wav`, `whoosh.wav` синтезированы локально.

## Скриншоты

```powershell
godot --path . --script res://tools/capture.gd
godot --path . --script res://tools/capture.gd -- explore
```
