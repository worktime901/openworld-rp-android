Create the main level here in the Unreal Editor and save it as MainCity.umap:

1. File -> New Level -> Empty Level
2. Place Actors: search "ORPCityGenerator" (C++ Classes -> OpenWorldRP) and drag it into the level.
3. (Optional) Place a few PlayerStart actors - the generator spawns fallbacks if there are none.
4. Save As: Content/Maps/MainCity

The project's DefaultGameMap already points to /Game/Maps/MainCity
(Config/DefaultEngine.ini), so Play will load this level.

Binary .umap/.uasset files are created by the editor on your machine and are
normally handled with Git LFS on a team project (see Docs/ASSETS_RU.md).
