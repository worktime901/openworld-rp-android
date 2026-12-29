# OpenWorld RP Light v0.2 — native Android edition (GitHub Actions build)

> ⚠️ This is **NOT** the Unreal Engine 5 build. The main game is the UE5 project in the repository root.
> UE5 Android cannot be compiled on GitHub-hosted runners (no Unreal Engine there, and Epic's official
> containers target Linux only). This lightweight native edition (plain Java + OpenGL ES 2.0, zero
> Gradle dependencies) is a complete little open-world game in its own right and is built into a
> signed, installable release APK by GitHub Actions.

## What's in the game (v0.2.0-full)

- Big procedural 3D city (64 blocks, roads with markings, buildings, trees, gas station)
- On-foot character: walk, sprint toggle, jump — plus 5 drivable cars (yours + parked ones)
- AI traffic car driving its own loop around the city
- Taxi orders: pick up a passenger at the gold marker, deliver to the gold column, earn money
- Fuel system: driving consumes fuel, refuel at the gas station (blue canopy at 108,-108)
- Money pickups (+$100), HUD (money / speed / fuel / orders), live minimap with mission target
- Progress saving (money and completed orders persist between launches)
- Touch controls: ▲▼ gas/brake, ◀▶ steer, E enter/exit & pick up passenger,
  ⬆ jump on foot / handbrake in car, Бег sprint toggle, drag to orbit the camera

## Install compatibility

- Android 5.0+ (`minSdk 21`), release APK signed with **v1 + v2** schemes and zipaligned
- No permissions, no network, no Google services — fully offline

## Build via GitHub Actions

Workflow: `.github/workflows/build-light-apk.yml` (manual run or push touching this folder).
It builds `:app:assembleRelease`, verifies the `META-INF/*.SF` signature is present, and uploads
`app-release.apk` as the `OpenWorldRP-Light-APK` artifact of the run. Published APK files are
also attached to GitHub Releases of the repository.

## Build locally (optional)

Requires JDK 17 + Android SDK 34:

```bash
gradle :app:assembleRelease
# APK: app/build/outputs/apk/release/app-release.apk
```
