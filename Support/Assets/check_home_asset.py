"""Blender --background --python check_home_asset.py -- path/to/home.usdz"""
import math, sys
from collections import Counter
from pxr import Usd, UsdGeom
from mathutils import Vector
from mathutils.bvhtree import BVHTree
stage = Usd.Stage.Open(sys.argv[sys.argv.index('--')+1])

def geometry(path):
    mesh = UsdGeom.Mesh(stage.GetPrimAtPath(path))
    points = [tuple(p) for p in mesh.GetPointsAttr().Get()]
    indices = mesh.GetFaceVertexIndicesAttr().Get(); counts = mesh.GetFaceVertexCountsAttr().Get()
    faces, offset = [], 0
    for count in counts:
        faces.append(tuple(indices[offset:offset+count])); offset += count
    return points, faces

# A solid leaf must have no torn/open boundary edges after triangulation.
points, faces = geometry('/Home/DoorHinge/Door')
edges = Counter(tuple(sorted((a,b))) for face in faces for a,b in zip(face,face[1:]+face[:1]))
assert all(count == 2 for count in edges.values()), 'non-manifold door leaf'
# There must be actual empty space behind the opening, not a cream boolean end cap.
points, faces = geometry('/Home/Walls')
tree = BVHTree.FromPolygons(points, faces)
for x in [-.24, 0, .24]:
    for y in [-.75, -.45, -.15]:
        hit, _, _, _ = tree.ray_cast(Vector((x,y,1.2)), Vector((0,0,-1)))
        assert hit is None or hit.z < -.69, ('doorway obstructed', x, y, hit)
# Roof/wall triangle corners must stay on their side of the paint boundary.
for name in ['Walls', 'Roof']:
    points, faces = geometry('/Home/'+name)
    for point in points:
        profile = point[1] + .82 * abs(point[0])
        assert (profile <= .4601 if name == 'Walls' else profile >= .4599), ('roof paint crosses a face', name, point)
print('PASS: manifold door, unobstructed doorway, continuous roof paint boundary')
