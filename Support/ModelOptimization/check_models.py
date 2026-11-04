"""Validate candidate USDZ structure before installing into app resources.

Run with Blender's bundled Python (pxr + numpy): check_models.py OUTPUT_DIRECTORY.
"""
import json
import sys
from pathlib import Path

import numpy as np
from pxr import Sdf, Usd, UsdGeom


def check(original, candidate):
    if original.stem == "GardenGround":
        assert original.read_bytes() == candidate.read_bytes(), "Ground must retain the exact original package"
    before = Usd.Stage.Open(str(original))
    after = Usd.Stage.Open(str(candidate))
    assert before and after
    assert UsdGeom.GetStageUpAxis(before) == UsdGeom.GetStageUpAxis(after)
    assert UsdGeom.GetStageMetersPerUnit(before) == UsdGeom.GetStageMetersPerUnit(after)
    simplified = original.stem not in ("Yangpaka", "GardenGround")
    removed_shaders = ("tex_normal", "tex_metallic", "tex_roughness")
    assert [str(p.GetPath()) for p in before.Traverse() if not (simplified and p.GetName() in removed_shaders)] == [str(p.GetPath()) for p in after.Traverse()]
    bounds_error = 0
    for p in before.Traverse():
        if simplified and p.GetName() in removed_shaders:
            continue
        q = after.GetPrimAtPath(p.GetPath())
        # Skeleton, blend shapes, shaders and transformation hierarchy are untouched.
        if not p.IsA(UsdGeom.Mesh) and not p.IsA(UsdGeom.Subset):
            assert p.GetTypeName() == q.GetTypeName()
            for attr in p.GetAttributes():
                if simplified and p.GetName() == "PbrPreview" and attr.GetName() in ("inputs:normal", "inputs:metallic", "inputs:roughness"):
                    continue
                left, right = attr.Get(), q.GetAttribute(attr.GetName()).Get()
                assert attr.GetConnections() == q.GetAttribute(attr.GetName()).GetConnections()
                if isinstance(left, Sdf.AssetPath):
                    assert Path(left.path) == Path(right.path), (p.GetPath(), attr.GetName())
                else:
                    assert left == right, (p.GetPath(), attr.GetName())
        for rel in p.GetRelationships():
            assert rel.GetTargets() == q.GetRelationship(rel.GetName()).GetTargets()
        if not p.IsA(UsdGeom.Mesh):
            continue
        m, n = UsdGeom.Mesh(p), UsdGeom.Mesh(q)
        old_points, points = np.array(m.GetPointsAttr().Get()), np.array(n.GetPointsAttr().Get())
        counts = np.array(n.GetFaceVertexCountsAttr().Get())
        indices = np.array(n.GetFaceVertexIndicesAttr().Get())
        assert len(points) > 0 and np.isfinite(points).all()
        assert indices.min() >= 0 and indices.max() < len(points) and counts.sum() == len(indices)
        extent = max(np.ptp(old_points, axis=0).max(), 1e-6)
        error = max(abs(points.min(axis=0) - old_points.min(axis=0)).max(),
                    abs(points.max(axis=0) - old_points.max(axis=0)).max()) / extent
        bounds_error = max(bounds_error, float(error))
        assert error < .01, (p.GetPath(), "bounds changed by more than 1%", error)
        normals = np.array(n.GetNormalsAttr().Get())
        assert np.isfinite(normals).all()
        assert len(normals) == (len(indices) if n.GetNormalsInterpolation() == "faceVarying" else len(points))
        api = UsdGeom.PrimvarsAPI(q)
        for pv in api.GetPrimvars():
            interpolation = pv.GetInterpolation()
            if interpolation not in ("vertex", "faceVarying"):
                continue
            expected = len(points) if interpolation == "vertex" else len(indices)
            values = pv.ComputeFlattened()
            assert len(values) == expected * pv.GetElementSize(), (q.GetPath(), pv.GetPrimvarName())
        weights = api.GetPrimvar("skel:jointWeights")
        if weights:
            values = np.array(weights.Get()).reshape(len(points), -1)
            assert np.allclose(values.sum(axis=1), 1, atol=1e-4), "Unnormalized skin weights"
        subsets = [UsdGeom.Subset(c) for c in q.GetChildren() if c.IsA(UsdGeom.Subset)]
        if subsets:
            membership = [i for subset in subsets for i in subset.GetIndicesAttr().Get()]
            assert sorted(membership) == list(range(len(counts))), "Material subsets must cover each face once"
        if p.GetName() != "model_part1" and original.stem == "Yangpaka":
            for attr in p.GetAttributes():
                assert attr.Get() == q.GetAttribute(attr.GetName()).Get(), "Eyes must remain unchanged"
    print(json.dumps(dict(asset=original.stem, max_bounds_change_percent=round(bounds_error * 100, 4), result="PASS")))


if __name__ == "__main__":
    directory = Path(sys.argv[1])
    for candidate in sorted(directory.glob("*.usdz")):
        check(Path(__file__).parent / "Originals" / candidate.name, candidate)
