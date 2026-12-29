# OpenWorld RP Light — native Android prototype (GitHub Actions build)

> ⚠️ This is **NOT** the Unreal Engine 5 build. The main game is the UE5 project in the repository root.
> UE5 Android cannot be compiled on GitHub-hosted runners (no Unreal Engine there, and Epic's official
> containers target Linux only). This lightweight native prototype (plain Java + OpenGL ES 2.0, zero
> Gradle dependencies) exists so the game can be built into a real installable `.apk` by GitHub Actions
> today: 3D city, on-foot mode, driving, pickups/money, touch controls.

## Build via GitHub Actions

Workflow: `.github/workflows/build-light-apk.yml` (manual run or push touching this folder).
The resulting `app-debug.apk` is uploaded as the `OpenWorldRP-Light-APK` artifact of the run,
and published as a release asset (see the repository Releases page).

## Build locally (optional)

Requires JDK 17 + Android SDK 34:

```bash
gradle :app:assembleDebug
# APK: app/build/outputs/apk/debug/app-debug.apk
```

## Controls

- **▲** forward / gas · **▼** brake & reverse
- **◀ ▶** steer (car) / turn (on foot)
- **E button** — enter/exit the car (when close to it on foot)
- Drag on the game view — orbit camera
- Gold boxes are money pickups (+$100)
