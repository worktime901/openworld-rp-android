# OpenWorld RP — Android (Unreal Engine 5)

> **Оригинальный** многопользовательский open-world RP-проект для Android, вдохновлённый классическими RP-играми в открытом мире (в духе GTA: San Andreas / SA-MP).
>
> Это **не** GTA, не мод к GTA и не содержит ассетов Rockstar Games. Движок — Unreal Engine 5, модели города, машин и персонажа — процедурные/заменяемые, код — собственный.
> Для реалистичной графики в редактор позже подключаются легальные ассеты (Fab / Quixel Megascans / собственные модели) — см. [Docs/ASSETS_RU.md](Docs/ASSETS_RU.md).

[![Engine](https://img.shields.io/badge/Unreal%20Engine-5.4-blue)](https://www.unrealengine.com/)
[![Platform](https://img.shields.io/badge/platform-Android-green)](#сборка-android-apk)

## Что уже есть в репозитории

| Подсистема | Что реализовано |
|---|---|
| **Проект UE5** | `.uproject`, C++ модуль, конфиги Windows/Android/Linux, правила сборки |
| **Персонаж** | Третье лицо, ходьба/бег/прыжок, камера, тач-управление для телефона |
| **Машины** | Аркадная ездящая машина на чистом C++: газ/тормоз/задний ход/ручник, посадка/высадка (клавиша **E** или кнопка на телефоне) |
| **Мультиплеер** | Серверно-авторитарная модель: клиент шлёт ввод, сервер считает физику, деньги, чат и посадку в авто. Репликация через UE NetDriver |
| **RP-чат и команды** | Локальный чат по расстоянию, `/me`, `/pay`, `/job`, `/nick`, `/help` — валидация на сервере |
| **Профиль игрока** | `Money`, `Level`, `Job` в PlayerState с репликацией; выдача стартовых денег при входе |
| **3D-город** | `ORPCityGenerator`: детерминированная (одинаковая у всех) процедурная генерация кварталов — дороги, тротуары, здания разной высоты, деревья, фонари, разметка, припаркованные авто и точки спавна |
| **HUD для телефона** | Имя/деньги/работа, журнал чата, скорость авто, сенсорные кнопки действий |
| **Android** | Vulkan, ландшафтная ориентация, пакет `com.worktime901.openworldrp`, настройки масштабируемости под мобильные GPU |

## Чего пока нет (и это нормально для первого коммита)

Это **кодовая основа и играбельный прототип**, а не готовая игра из магазина:

- уровня `MainCity.umap` физически в репозитории нет — бинарные `.uasset/.umap` создаются редактором UE5 на вашей машине (см. шаг 3 ниже), в git они не хранятся как текст;
- реалистичных мешей зданий/машин/персонажа из Fab в репозитории нет — генератор использует базовые меши движка с процедурными материалами, а скрипт `Tools/CreatePrototypeContent.py` создаёт в редакторе материалы асфальта/стекла/бетона и т.д.;
- аккаунтов/БД нет — задел описан в [Docs/SERVER_RU.md](Docs/SERVER_RU.md) (PostgreSQL + Redis + REST), игровой сервер UE пока работает как listen/dedicated без внешней базы;
- миссий, полиции, магазина машин, кастомизации — roadmap в [Docs/ROADMAP_RU.md](Docs/ROADMAP_RU.md).

## Требования на вашей машине

1. **Windows 10/11 (64-bit)** — собирать Android-проект удобнее всего из Windows. Сервер можно собирать под Linux.
2. **Unreal Engine 5.4** (подойдёт и 5.3–5.6 — редактор предложит обновить проект). Скачивается в Epic Games Launcher.
3. **Visual Studio 2022** с комплектом «Разработка игр на C++» (Desktop development with C++) и Windows SDK.
4. **Android Studio** (или отдельные Android SDK/NDK): для UE5.4 нужны Android SDK Platform 31+, Build-Tools и **NDK r25b (25.1.8937393)**. Пути указываются в настройках Android в движке.
5. ~20–40 ГБ свободного места под кэш UE (DerivedDataCache) и сборку.

Телефон для теста: Android 8+ (API 26+), 642-разрядный, желательно 3+ ГБ RAM и GPU с Vulkan. Для реалистичной графики — заметно мощнее.

## Быстрый старт

### 1. Клонировать
```bash
git clone https://github.com/worktime901/openworld-rp-android.git
```

### 2. Сгенерировать файлы проекта и собрать модуль
- ПКМ по `OpenWorldRP.uproject` → **Generate Visual Studio project files** (или открыть в редакторе — он сам предложит пересобрать модуль).
- Открыть `.sln`, собрать конфигурацию **Development Editor | Win64**.

### 3. Создать карту города (один раз)
Когда редактор откроет проект:
1. **File → New Level → Empty Level**. Поместите в мир актор `ORPCityGenerator` (из панели Place Actors / Content Browser → C++ Classes → OpenWorldRP).
2. Сохраните как **`Content/Maps/MainCity.umap`**.
3. В **World Settings** игровой режим уже подхватится из конфига (`ORPGameMode`), точку спавна генератор создаст сам, если PlayerStart в уровне нет.
4. (Опционально) Выполните скрипт `Tools/CreatePrototypeContent.py` из **Tools → Python → Execute Script** — он создаст материалы в `/Game/Materials/` (асфальт, бетон, стекло, металл и пр.), генератор будет использовать их автоматически, если найдёт.

> Без карты проект честно скажет, что DefaultMap отсутствует. `DefaultEngine.ini` уже ссылается на `/Game/Maps/MainCity` — создайте её по шагам выше, и игра запустится.

### 4. Запуск проверки
- **Play (PIE)** в редакторе — одиночная проверка, или
- **Multiplayer**: Play → Settings → Net Mode: **Play As Client / Listen Server** с 2+ окнами — проверяйте чат, посадку в авто и движение от лица второго «игрока».

### 5. Подключение с телефона к своему серверу
На дедике/хосте запустите сервер (см. Docs/SERVER_RU.md), затем на телефоне в консоли (кнопка тильды/USB-отладка через `adb shell`) или через будущий экран подключения выполните:
```
open <IP_СЕРВЕРА>:7777
```
Порт по умолчанию — 7777 (как принято у RP-серверов); при необходимости меняется в конфиге NetDriver.

## Сборка Android APK

Подробно: [Docs/BUILD_ANDROID_RU.md](Docs/BUILD_ANDROID_RU.md). Кратко:

1. Edit → Project Settings → Android: указать SDK/NDK, Package Name уже задан (`com.worktime901.openworldrp`), ориентация — Landscape.
2. Platforms → Android → Build APK (`.apk` для теста) или AAB для Google Play.
3. Для релиза нужен свой keystore (файл `.jks` **никогда не коммитить** — он в `.gitignore`).

## Управление

**ПК:** WASD — движение, мышь — камера, Shift — бег, Space — прыжок, E — сесть/выйти из машины, Enter — чат (открывает поле ввода в будущих версиях; сейчас сообщения `/команды` работают через чат-лог и консоль чата — см. код контроллера).
**Телефон:** левый «стик» — касания левой половины экрана, свайп правой половины — камера, кнопки справа внизу — прыжок/действие/бег.

## Структура репозитория

```
OpenWorldRP.uproject
Config/                 Engine/Game/Input/Android настройки
Source/
  OpenWorldRP.Target.cs, OpenWorldRPEditor.Target.cs
  OpenWorldRP/
    OpenWorldRP.Build.cs
    Public/ Private/   C++ код игры (персонаж, авто, контроллер, город, HUD)
Content/
  Maps/ Materials/     создаются редактором (в git — только README-заглушки)
Tools/                  Python-скрипты редактора и генераторы ассетов
Docs/                   Сборка Android, сервер, ассеты, архитектура, roadmap
ArtSource/              Исходники моделей (.obj), импорт в редактор вручную
```

## Документация

- [Архитектура](Docs/ARCHITECTURE_RU.md) — как устроены сервер, репликация и защита от читов
- [Сборка под Android](Docs/BUILD_ANDROID_RU.md)
- [Сервер и бэкенд](Docs/SERVER_RU.md)
- [Графика и 3D-модели](Docs/ASSETS_RU.md) — как получить реалистичные меши легально и не убить FPS на телефоне
- [Roadmap](Docs/ROADMAP_RU.md)

## Сервер и скачивание

- **Бэкенд-сервер игры** (аккаунты, токены, экономика, журнал транзакций) — отдельный репозиторий:
  **https://github.com/worktime901/openworld-rp-server** (Docker, тесты, деплой-скрипты, интеграция с UE-сервером).
- **Скачать пакет игры (исходники):** со страницы релиза на GitHub —
  https://github.com/worktime901/openworld-rp-android/releases (zip-архив исходного кода).
- **Собрать APK:** на Windows с UE 5.4 + Android SDK/NDK просто запустите **`BuildAndroid.bat`** в корне проекта —
- **APK через GitHub Actions:** воркфлоу `.github/workflows/build-android-apk.yml` собирает APK на вашем Windows-ПК с UE 5.4 (self-hosted runner) и публикует его как artifact запуска. Подробно: [Docs/GITHUB_ACTIONS_RU.md](Docs/GITHUB_ACTIONS_RU.md).
  он сгенерирует проект, соберёт модуль и отпакует Shipping APK в `Build\AndroidAPK\`.
  Готовый `.apk` нельзя положить в релиз из облака: сборка UE требует лицензионного движка и Android SDK на вашей машине.

## Лицензия

Код проекта — MIT (см. LICENSE). Unreal Engine и сторонние ассеты подчиняются своим лицензиям. Проект не аффилирован с Rockstar Games или Take-Two Interactive.
