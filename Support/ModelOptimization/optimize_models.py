"""Run with Blender --background --python this_file -- --output /tmp/oso-optimized.

Rewrite only mesh data inside the original USD hierarchy. Retain transforms,
materials, skeleton paths, bind transforms and untouched eye/blend-shape meshes.
Inputs are immutable, ignored backups beside this script; outputs need review.
"""
import argparse
import json
import shutil
import sys
import tempfile
import zipfile
from pathlib import Path

import bpy
import numpy as np
from pxr import Gf, Sdf, Usd, UsdGeom, UsdUtils, Vt

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
RATIOS = {
    "Yangpaka": .18,
    "GardenHouse": .08, "GardenSnackStore": .08, "GardenBoard": .1,
    "GardenRoundTree": .04, "GardenPearTree": .04, "GardenBush": .05,
    "GardenGround": 1.0, "GardenEmptyBed": .08, "GardenSprout": .08,
    "GardenCarrot": .08, "GardenOnion": .08,
    "GardenStone1": .1, "GardenStone2": .1, "GardenWateringCan": .12,
}
GARDEN_TEXTURE_LIMIT = 1024
FULL_QUALITY_ASSETS = {"GardenGround"}


def triangles(stage):
    return sum(sum(n - 2 for n in UsdGeom.Mesh(p).GetFaceVertexCountsAttr().Get())
               for p in stage.Traverse() if p.IsA(UsdGeom.Mesh))


def optimize_mesh(prim, ratio):
    mesh = UsdGeom.Mesh(prim)
    points = mesh.GetPointsAttr().Get()
    counts = np.array(mesh.GetFaceVertexCountsAttr().Get())
    indices = np.array(mesh.GetFaceVertexIndicesAttr().Get())
    offsets = np.r_[0, np.cumsum(counts)]
    data = bpy.data.meshes.new("candidate")
    data.from_pydata(np.asarray(points).tolist(), [], [indices[a:b].tolist() for a, b in zip(offsets[:-1], offsets[1:])])
    obj = bpy.data.objects.new("candidate", data)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    # Preserve material membership across edge collapses, including white wool.
    subsets = [UsdGeom.Subset(p) for p in prim.GetChildren() if p.IsA(UsdGeom.Subset)]
    for i in range(max(1, len(subsets))):
        data.materials.append(bpy.data.materials.new("slot" + str(i)))
    for i, subset in enumerate(subsets):
        for face in subset.GetIndicesAttr().Get():
            data.polygons[face].material_index = i
    for poly in data.polygons:
        poly.use_smooth = True
    normals = mesh.GetNormalsAttr().Get()
    if normals and mesh.GetNormalsInterpolation() == "faceVarying":
        data.normals_split_custom_set(np.asarray(normals).tolist())
    uvs, colors = [], []
    api = UsdGeom.PrimvarsAPI(prim)
    for pv in api.GetPrimvars():
        name = pv.GetPrimvarName()
        if pv.GetInterpolation() not in ("vertex", "faceVarying") or name.startswith("skel:") or name == "tangents":
            continue
        values = np.asarray(pv.ComputeFlattened())
        if pv.GetInterpolation() == "vertex":
            values = values[indices]
        if values.ndim == 2 and values.shape[1] == 2:
            layer = data.uv_layers.new(name=name)
            layer.data.foreach_set("uv", values.ravel())
            uvs.append(name)
        elif values.ndim == 2 and values.shape[1] in (3, 4):
            layer = data.color_attributes.new(name=name, type="FLOAT_COLOR", domain="CORNER")
            if values.shape[1] == 3:
                values = np.c_[values, np.ones(len(values))]
            layer.data.foreach_set("color", values.ravel())
            colors.append((name, pv.GetTypeName()))
        else:
            raise RuntimeError("Unsupported varying primvar: " + name)
    joints = api.GetPrimvar("skel:jointIndices")
    weights = api.GetPrimvar("skel:jointWeights")
    if joints and weights:
        element_size = joints.GetElementSize()
        ji = np.asarray(joints.Get()).reshape(-1, element_size)
        jw = np.asarray(weights.Get()).reshape(-1, element_size)
        groups = [obj.vertex_groups.new(name=str(i)) for i in range(int(ji.max()) + 1)]
        for vertex, (bone_ids, bone_weights) in enumerate(zip(ji, jw)):
            for index, weight in zip(bone_ids, bone_weights):
                if weight > 0:
                    groups[int(index)].add([vertex], float(weight), "REPLACE")
    modifier = obj.modifiers.new("Mobile geometry", "DECIMATE")
    modifier.ratio = ratio
    modifier.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    data = obj.data
    # Aggressive collapses invalidate imported split normals. Rebuild smooth
    # normals on the simplified surface instead of retaining dark sliver artifacts.
    data.normals_split_custom_set([(0.0, 0.0, 0.0)] * len(data.loops))
    mesh.GetPointsAttr().Set(Vt.Vec3fArray([Gf.Vec3f(*v.co) for v in data.vertices]))
    mesh.GetFaceVertexCountsAttr().Set(Vt.IntArray([len(p.vertices) for p in data.polygons]))
    mesh.GetFaceVertexIndicesAttr().Set(Vt.IntArray([i for p in data.polygons for i in p.vertices]))
    mesh.GetNormalsAttr().Set(Vt.Vec3fArray([Gf.Vec3f(*n.vector) for n in data.corner_normals]))
    mesh.SetNormalsInterpolation("faceVarying")
    mesh.GetExtentAttr().Set(UsdGeom.PointBased.ComputeExtent(mesh.GetPointsAttr().Get()))
    for name in uvs:
        pv = api.GetPrimvar(name)
        unique, inverse = np.unique(np.array([v.uv[:] for v in data.uv_layers[name].data], dtype=np.float32), axis=0, return_inverse=True)
        pv.Set(Vt.Vec2fArray.FromNumpy(unique))
        pv.SetInterpolation("faceVarying")
        pv.SetIndices(Vt.IntArray.FromNumpy(inverse.astype(np.int32)))
    for name, value_type in colors:
        pv = api.GetPrimvar(name)
        values = np.array([v.color[:] for v in data.color_attributes[name].data], dtype=np.float32)
        if str(value_type) in ("color3f[]", "float3[]"):
            unique, inverse = np.unique(values[:, :3], axis=0, return_inverse=True)
            pv.Set(Vt.Vec3fArray.FromNumpy(unique))
        else:
            unique, inverse = np.unique(values, axis=0, return_inverse=True)
            pv.Set(Vt.Vec4fArray.FromNumpy(unique))
        pv.SetInterpolation("faceVarying")
        pv.SetIndices(Vt.IntArray.FromNumpy(inverse.astype(np.int32)))
    # Topology changed: let the renderer derive tangent frames from the valid UVs.
    prim.RemoveProperty("primvars:tangents")
    prim.RemoveProperty("primvars:tangents:indices")
    for i, subset in enumerate(subsets):
        subset.GetIndicesAttr().Set(Vt.IntArray([p.index for p in data.polygons if p.material_index == i]))
    if joints and weights:
        # Decimate interpolates deform groups. Keep up to four normalized influences.
        new_joints, new_weights = [], []
        for vertex in data.vertices:
            influences = sorted([(g.group, g.weight) for g in vertex.groups if g.weight > 1e-7], key=lambda g: -g[1])[:4]
            if not influences:
                raise RuntimeError("Lost skin binding")
            total = sum(w for _, w in influences)
            new_joints.extend([i for i, _ in influences] + [0] * (4 - len(influences)))
            new_weights.extend([w / total for _, w in influences] + [0] * (4 - len(influences)))
        joints.SetElementSize(4)
        weights.SetElementSize(4)
        joints.Set(Vt.IntArray(new_joints))
        weights.Set(Vt.FloatArray(new_weights))
        joints.BlockIndices()
        weights.BlockIndices()
    # Old subdivision crease indices refer to the old topology.
    for name in ("creaseIndices", "creaseLengths", "creaseSharpnesses", "cornerIndices", "cornerSharpnesses"):
        attr = prim.GetAttribute(name)
        if attr and attr.HasAuthoredValueOpinion():
            attr.Clear()
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(data)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--only", nargs="*")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    args.output.mkdir(parents=True, exist_ok=True)
    backups = HERE / "Originals"
    backups.mkdir(exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    report = []
    for name, ratio in RATIOS.items():
        if args.only and name not in args.only:
            continue
        relative = Path("Yangpaka.usdz") if name == "Yangpaka" else Path("Garden") / (name + ".usdz")
        source = ROOT / "OhmSweetOhm/Resources/Models" / relative
        backup = backups / (name + ".usdz")
        if not backup.exists():
            shutil.copy2(source, backup)
        before = triangles(Usd.Stage.Open(str(backup)))
        print("Optimizing " + name, flush=True)
        if name in FULL_QUALITY_ASSETS:
            # The island is a large, always-visible surface. Aggressive collapse
            # and atlas interpolation produced visible cracks across the ground.
            output = args.output / (name + ".usdz")
            shutil.copy2(backup, output)
            row = dict(asset=name, before_triangles=before, after_triangles=before,
                       before_bytes=backup.stat().st_size, after_bytes=output.stat().st_size,
                       garden_texture_limit=None, simple_matte_material=False,
                       full_quality=True)
            report.append(row)
            print(json.dumps(row), flush=True)
            continue
        with tempfile.TemporaryDirectory(prefix="oso-mesh-") as work:
            with zipfile.ZipFile(backup) as package:
                root_name = package.namelist()[0]
                package.extractall(work)
            if name != "Yangpaka":
                for texture in Path(work).rglob("*"):
                    if texture.suffix.lower() not in (".png", ".jpg", ".jpeg"):
                        continue
                    image = bpy.data.images.load(str(texture), check_existing=False)
                    width, height = image.size
                    if max(width, height) > GARDEN_TEXTURE_LIMIT:
                        factor = GARDEN_TEXTURE_LIMIT / max(width, height)
                        image.scale(max(1, round(width * factor)), max(1, round(height * factor)))
                        image.file_format = "PNG" if texture.suffix.lower() == ".png" else "JPEG"
                        image.filepath_raw = str(texture)
                        image.save()
                    bpy.data.images.remove(image)
            stage = Usd.Stage.Open(str(Path(work) / root_name))
            if name != "Yangpaka":
                for prim in list(stage.Traverse()):
                    if prim.GetAttribute("info:id").Get() == "UsdPreviewSurface":
                        for field, value in [("normal", Gf.Vec3f(0, 0, 1)), ("metallic", 0.0), ("roughness", 0.85)]:
                            attr = prim.GetAttribute("inputs:" + field)
                            attr.ClearConnections()
                            attr.Set(value)
                for prim in list(stage.Traverse()):
                    if prim.GetName() in ("tex_normal", "tex_metallic", "tex_roughness"):
                        stage.RemovePrim(prim.GetPath())
            for prim in list(stage.Traverse()):
                if not prim.IsA(UsdGeom.Mesh):
                    continue
                if name == "Yangpaka" and prim.GetName() != "model_part1":
                    continue  # Preserve eye geometry and all blend shapes exactly.
                optimize_mesh(prim, ratio)
            # Keep the crate binary representation; text USD would inflate files.
            binary_root = Path(work) / "Optimized.usdc"
            stage.GetRootLayer().Export(str(binary_root))
            output = args.output / (name + ".usdz")
            if output.exists():
                output.unlink()
            if not UsdUtils.CreateNewUsdzPackage(Sdf.AssetPath(str(binary_root)), str(output)):
                raise RuntimeError("USDZ packaging failed")
            after = triangles(Usd.Stage.Open(str(output)))
            row = dict(asset=name, before_triangles=before, after_triangles=after,
                       before_bytes=backup.stat().st_size, after_bytes=output.stat().st_size,
                       garden_texture_limit=GARDEN_TEXTURE_LIMIT if name != "Yangpaka" else None,
                       simple_matte_material=name != "Yangpaka")
            report.append(row)
            print(json.dumps(row), flush=True)
    (args.output / "report.json").write_text(json.dumps(report, indent=2) + "\n")


if __name__ == "__main__":
    main()
