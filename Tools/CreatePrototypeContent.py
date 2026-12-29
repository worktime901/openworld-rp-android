"""
CreatePrototypeContent.py - run inside the Unreal Editor:
    Tools -> Python -> Execute Script... -> select this file

Creates simple color materials in /Game/Materials that ORPCityGenerator
detects automatically:
    M_Asphalt, M_Sidewalk, M_Ground, M_GlassBuilding

Safe to re-run: existing assets are reused, not duplicated.
This intentionally uses only stable Editor Python APIs (MaterialEditingLibrary).
"""

import unreal


MATERIALS = [
    # name, (R, G, B, A) linear-ish color values 0..1
    ("M_Asphalt", (0.012, 0.012, 0.014, 1.0)),
    ("M_Sidewalk", (0.30, 0.30, 0.29, 1.0)),
    ("M_Ground", (0.02, 0.06, 0.02, 1.0)),
    ("M_GlassBuilding", (0.05, 0.12, 0.20, 1.0)),
]


def make_color_material(name, rgba):
    package_path = "/Game/Materials"
    full_path = package_path + "/" + name

    existing = unreal.EditorAssetLibrary.load_asset(full_path)
    if existing:
        unreal.log("[ORP] material exists, reusing: " + full_path)
        return existing

    asset_tools = unreal.AssetToolsHelpers.get_asset_tools()
    factory = unreal.MaterialFactoryNew()
    material = asset_tools.create_asset(name, package_path, unreal.Material, factory)
    if not material:
        unreal.log_warning("[ORP] failed to create material: " + name)
        return None

    expr = unreal.MaterialEditingLibrary.create_material_expression(
        material, unreal.MaterialExpressionConstant3Vector, -400, 0
    )
    expr.set_editor_property("constant", unreal.LinearColor(rgba[0], rgba[1], rgba[2], rgba[3]))

    unreal.MaterialEditingLibrary.connect_material_property(
        expr, "", unreal.MaterialProperty.MP_BASE_COLOR
    )

    # Glass building: smoother/rougher-balanced finish for reflections.
    if name == "M_GlassBuilding":
        rough = unreal.MaterialEditingLibrary.create_material_expression(
            material, unreal.MaterialExpressionConstant, -400, 200
        )
        rough.set_editor_property("r", 0.18)
        unreal.MaterialEditingLibrary.connect_material_property(
            rough, "", unreal.MaterialProperty.MP_ROUGHNESS
        )
        metal = unreal.MaterialEditingLibrary.create_material_expression(
            material, unreal.MaterialExpressionConstant, -400, 320
        )
        metal.set_editor_property("r", 0.35)
        unreal.MaterialEditingLibrary.connect_material_property(
            metal, "", unreal.MaterialProperty.MP_METALLIC
        )

    unreal.MaterialEditingLibrary.recompile_material(material)
    unreal.EditorAssetLibrary.save_asset(full_path)
    unreal.log("[ORP] created material: " + full_path)
    return material


def main():
    for name, rgba in MATERIALS:
        make_color_material(name, rgba)
    unreal.log("[ORP] CreatePrototypeContent finished. Now press Play - the city generator will use these materials.")


if __name__ == "__main__":
    main()
