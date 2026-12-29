# Сборка APK через GitHub Actions

## Почему нужен именно ваш ПК (self-hosted runner)

Собрать этот проект на **облачных** раннерах GitHub нельзя:

- на GitHub-hosted раннерах **нет Unreal Engine** — а без лицензионного движка Epic проект не скомпилировать;
- официальный контейнер Epic для CI собирает только Linux-цели; для Android нужна своя сборка движка с Android SDK/NDK, которая не помещается в облачный раннер — для Android сообщество прямо рекомендует self-hosted runner.

Поэтому конвейер `.github/workflows/build-android-apk.yml` запускается на **вашем Windows-ПК**, где уже стоят UE 5.4, Visual Studio и Android SDK: GitHub только отдаёт команды, а собирает ваша машина. Настройка — один раз, ~10 минут.

## Один раз на вашем ПК

### 1. Поставить инструменты (если ещё нет)

- Unreal Engine **5.4** (Epic Games Launcher)
- Visual Studio 2022, workload «Desktop development with C++»
- Android-окружение проще всего получить встроенным Turnkey: открыть проект в редакторе один раз →
  **Platforms → SDK Management → Android → Install SDK** (поставит Android Studio, SDK/NDK/JDK нужных версий и пропишет переменные окружения).

### 2. Создать карту и закоммитить её

В редакторе: **File → New Level → Empty Level** → поставить актор `ORPCityGenerator` → **Save As `Content/Maps/MainCity`**.
Затем из папки проекта:

```powershell
git add Content\Maps\MainCity.umap
git commit -m "Add MainCity level"
git push
```

Без этой карты воркфлоу остановится с понятной ошибкой — кукать нечего.

### 3. Зарегистрировать ПК как self-hosted runner

1. Откройте: репозиторий → **Settings → Actions → Runners → New self-hosted runner** → ОС **Windows**, архитектура **x64**. GitHub покажет команду с одноразовым токеном (страница видна только владельцу репозитория; токен нельзя никуда отправлять).
2. В PowerShell на вашем ПК:

```powershell
mkdir C:\actions-runner
cd C:\actions-runner
# Скачайте zip по ссылке со страницы настройки раннера (версия win-x64), затем:
Expand-Archive .\actions-runner-win-x64-*.zip -DestinationPath .
.\config.cmd --url https://github.com/worktime901/openworld-rp-android --token <ТОКЕН_СО_СТРАНИЦЫ>
```

3. Запустить как службу Windows (чтобы работал без открытого окна) — от администратора:

```powershell
.\svc.cmd install
.\svc.cmd start
```

Можно и без службы — просто держать открытым `.\run.cmd`. В обоих случаях раннер должен быть **online** (зелёная точка: Settings → Actions → Runners).

### 4. Указать путь к движку (если не стандартный)

Если UE стоит не в `C:\Program Files\Epic Games\UE_5.4`, задайте переменную окружения машины — в PowerShell от администратора:

```powershell
[Environment]::SetEnvironmentVariable('UE_ROOT', 'C:\Program Files\Epic Games\UE_5.4', 'Machine')
```

и перезапустите службу раннера (`.\svc.cmd stop` / `.\svc.cmd start`). Воркфлоу сам ищет UE по стандартным путям, переменная нужна только для нестандартных расположений.

## Запуск сборки

1. Вкладка **Actions** → воркфлоу **Build Android APK (UE5 self-hosted)** → **Run workflow**.
2. Конфигурация: `Shipping` для релиза (или `Development` для быстрой проверки), карта — `/Game/Maps/MainCity`.
3. Первая сборка — 30–120 минут (компиляция + кук всего контента). Дальше быстрее.
4. Готовый APK появится внизу страницы запуска в разделе **Artifacts** (`OpenWorldRP-Android-APK-Shipping`) — скачивается прямо с GitHub. В summary запуска также будут размер и SHA256 файла.

Установка на телефон: `adb install -r <файл>.apk` или просто скопировать APK и открыть его на телефоне (разрешив установку из неизвестных источников для этого файла).

## Частые проблемы

| Симптом | Причина и решение |
|---|---|
| Запуск висит в «queued» | Раннер offline: запустите службу (`.\svc.cmd start`) или `.\run.cmd` на ПК. |
| `UE_ROOT not found` | Движок не в стандартном месте — выполните шаг 4 и перезапустите раннер. |
| `MainCity.umap missing` | Карта не закоммичена — шаг 2. |
| Ошибки про Android SDK/NDK в RunUAT | Прогоните Turnkey-установку SDK (шаг 1) на этом же ПК именно для этой версии UE. |
| Ошибки компиляции C++ | Воркфлоу упадёт на шаге «Build editor module» с полным логом — пришлите этот лог, код поправлю под вашу версию редактора. |
