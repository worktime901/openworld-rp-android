# OpenWorld RP — Godot 4.3 Android-игра

Настоящая 3D-игра на движке **Godot 4.3** (GL Compatibility): открытый город,
физика езды `VehicleBody3D`, пеший персонаж `CharacterBody3D`, такси-миссии,
топливо и АЗС, AI-трафик, HUD с миникартой и сенсорное управление.
Вся графика и текстуры генерируются процедурно в коде (`scripts/build_util.gd`) —
внешних ассетов не требуется.

## Что внутри

- **Город** 9×9 дорог: здания с процедурной текстурой фасадов (окна, часть светится),
  деревья, фонари, тротуары, разметка, АЗС «АЗС» с навесом и колонками.
- **Машины**: `VehicleBody3D` + 4 `VehicleWheel3D` (подвеска, руление передних колёс,
  торможение, ручник), фары (SpotLight), spinning/hub колеса с видимым вращением.
  5 машин: машина игрока, 3 припаркованные, 1 с AI-трафиком по маршруту.
- **Геймплей**: заказы такси (подъехать к пассажиру → отвезти в точку с маяком →
  получить оплату 300$ + 3$ за метр), бонусы-кубы +100$, топливо с расходом и
  заправкой на АЗС, сохранение денег/заказов в `user://save.cfg`.
- **Камера**: следящая третьим лицом с коллизией о здания, свайп/мышь — доворот.
- **HUD**: деньги, миссия, спидометр, полоса топлива, миникарта (дороги, здания,
  машины, пульсирующая цель), сенсорные кнопки ◀ ▶ ▲ ▼, «Бег», E, ⬆.

## Управление

| Действие | Клавиатура | Сенсор |
|---|---|---|
| Движение / руль | WASD / стрелки | ◀ ▶ ▲ ▼ |
| Сесть / выйти, подобрать пассажира | E | E |
| Прыжок (пешком) / ручник (в машине) | Space | ⬆ |
| Бег | Shift | «Бег» |
| Камера | Мышь с зажатой ЛКМ / свайп | свайп |

## Запуск в редакторе

Нужен Godot **4.3**. Открыть папку `GodotGame/` в редакторе (при первом импорте
Godot сам создаст `.godot/` и зарегистрирует класс `BuildUtil`) и нажать F5.
Headless-проверка: `godot --headless --path .` · дымовой тест езды:
`godot --headless --path . --script res://tests/smoke_test.gd` (exit 0 = PASS).

## Сборка APK

Локально и в CI (`.github/workflows/build-godot-apk.yml`):

1. Godot 4.3 + export templates 4.3.stable в `~/.local/share/godot/export_templates/4.3.stable/`.
2. Android SDK: `platform-tools`, `platforms;android-34`, `build-tools;34.0.0`; JDK 17.
3. В `~/.config/godot/editor_settings-4.3.tres` указать
   `export/android/android_sdk_path` и `export/android/java_sdk_path`.
4. В `export_presets.cfg` (пресет `Android`) прописать keystore (debug+release),
   либо передать через env `GODOT_ANDROID_KEYSTORE_RELEASE_*` (Godot ≥4.x читает через get_or_env).
5. `godot --headless --path . --export-release "Android" OpenWorldRP.apk`

Важные грабли Godot 4.3 (уже учтены в проекте/CI):
- нужен `rendering/textures/vram_compression/import_etc2_astc=true` в `project.godot`,
  иначе Android-экспорт падает с пустой ошибкой валидации;
- положительный `engine_force` у `VehicleWheel3D` ускоряет к **+Z** — в `car.gd` знак инвертирован.

Пакет: `com.worktime901.openworldrp`, minSdk 21, target 34, ABI arm64-v8a + armeabi-v7a,
подпись v1+v2+v3 (самоподписанный ключ для sideload-установки).

## Структура

- `scenes/main.tscn` — сцена: Main, Sun, Player, HUD
- `scripts/main.gd` — город, машины, миссии, топливо, камера, сейв
- `scripts/car.gd` — VehicleBody3D: физика, AI, колёса
- `scripts/player.gd` — CharacterBody3D: ходьба/спринт/прыжок, walk-cycle
- `scripts/build_util.gd` — процедурные текстуры/материалы/меши, экшены ввода
- `scripts/hud.gd`, `scripts/minimap.gd` — интерфейс и миникарта
- `tests/smoke_test.gd` — headless-тест: машина игрока и AI реально едут
