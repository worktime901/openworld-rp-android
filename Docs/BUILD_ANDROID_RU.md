# Сборка под Android (Unreal Engine 5.4)

## Что нужно на ПК

| Компонент | Версия для UE 5.4 |
|---|---|
| Windows | 10/11 64-bit |
| Unreal Engine | 5.4.x (Launcher) |
| Visual Studio 2022 | workload «Desktop development with C++» + Windows SDK 10 |
| Java | JDK 17 (UE5.4 требует именно JDK 17, не 21) |
| Android Studio | для установки SDK/NDK; сам NDK брать отдельно |

## Настройка SDK/NDK

1. В Android Studio: SDK Manager → установить **Android SDK Platform 34**, **Build-Tools 34.0.0**, **Platform-Tools**.
2. Установить **NDK (Side by side) 25.1.8937393** — именно эту ветку ожидает UE 5.4.
3. В Unreal Editor: **Edit → Project Settings → Platforms → Android** — убедиться, что поля
   Android SDK Path / NDK Path / Java Path заполнились автоматически (UE обычно находит их сам после установки Android Studio).
4. JDK17: при необходимости указать путь вручную в том же окне.

## Настройки проекта (уже заданы в конфигах)

- Package Name: `com.worktime901.openworldrp` (`Config/DefaultEngine.ini`)
- Orientation: Landscape, MinSDK 26 (Android 8), TargetSDK 34
- Vulkan включён, OpenGL ES — запасной путь (UE переключает сам при несовместимости)
- Shipping-сборка: `BuildConfiguration=PPBC_Distribution`, ASTC-текстуры — для мобильных GPU это правильный формат текстур

Перед релизом проверьте в Project Settings → Android: App Display Name, версию (1.0), иконку и splash.

## Сборка APK для теста

1. Закройте редактор или оставьте открытым — сборка доступна через меню:
   **Platforms → Android → Build APK**. Если пункта нет: убедитесь, что модуль собран (см. README, шаг 2).
2. Результат появится в `Binaries/Android/` (имя вида `OpenWorldRP-arm64.apk`).
3. Установка на телефон: `adb install -r OpenWorldRP-arm64.apk`
   (на телефоне разрешите отладку по USB в настройках разработчика).

Для Google Play собирайте **AAB**: Platforms → Android → Build AAB / через Packaging Settings (Build target: Android, формат — AAB).

## Подпись релиза (keystore)

Google Play требует подпись вашим ключом:

1. `keytool` (идёт с JDK) → создать `openworldrp-release.jks`. **Этот файл и пароли нельзя коммитить** — он уже в `.gitignore`.
2. Project Settings → Android → **Publish**: указать Key Store, Alias, пароли.
3. Хранить keystore + пароли в менеджере паролей и в резервной копии вне репозитория. Потеря ключа = нельзя обновлять приложение под тем же Package Name.

## Подключение телефона к серверу

- Сервер слушает порт 7777 (настраивается в NetDriver). На телефоне откройте консоль UE (`~` на внешнем USB-клавиатуре недоступна — используйте экран подключения из серверной документации либо `adb shell` с запуском активити… на практике до экрана входа подключение делают через `open <IP>:7777` из консоли редактора/USB-клавиатуры; экран входа — ближайший пункт roadmap).
- Телефон и ПК должны быть в одной сети (домашний Wi-Fi) **или** сервер должен быть доступен из интернета (порт проброшен/VPS — см. SERVER_RU.md).

## Типичные ошибки

- «NDK not found / wrong version» → переставьте NDK именно 25.1.8937393.
- «SDK location not found» → укажите пути в Project Settings → Android вручную.
- Чёрный экран при старте → нет карты `MainCity.umap` (создать по README) или GPU не поддерживает Vulkan: временно отключите Vulkan в настройках для проверки.
- Очень большой APK → Shipping-конфигурация, ASTC, уберите неиспользуемые карты; большие ассеты — в Chunk-инсталяторе (позже).
