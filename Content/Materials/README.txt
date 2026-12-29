Materials created by Tools/CreatePrototypeContent.py (run it from
Tools -> Python -> Execute Script in the Unreal Editor) will appear here:

  M_Asphalt, M_Sidewalk, M_Ground, M_GlassBuilding

ORPCityGenerator loads /Game/Materials/M_<Name> automatically when present,
otherwise it falls back to colored engine basic shapes.

For a realistic look, replace these with PBR materials from Fab / Quixel
Megascans or your own Substance/texture pipeline (see Docs/ASSETS_RU.md).
Keep mobile texture sizes <= 1024 and reuse atlases where possible.
