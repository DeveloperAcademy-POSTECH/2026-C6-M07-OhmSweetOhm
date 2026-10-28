"""Blender --background --python prepare_home_asset.py -- SOURCE OUTPUT.
Retains the supplied house, cuts a clean doorway, and builds a solid hinged door.
Roof boundaries are split geometrically before painting, avoiding unpainted triangles.
"""
import bpy, bmesh, json, math, sys, hashlib
from pathlib import Path
from mathutils import Vector
from pxr import Usd, UsdGeom, UsdShade, UsdUtils, Sdf, Gf
source, output = map(Path, sys.argv[sys.argv.index('--') + 1:])
source_stage = Usd.Stage.Open(str(source))
original = next(UsdGeom.Mesh(p) for p in source_stage.Traverse() if p.IsA(UsdGeom.Mesh))
points = original.GetPointsAttr().Get()
counts = original.GetFaceVertexCountsAttr().Get()
indices = original.GetFaceVertexIndicesAttr().Get()
faces, cursor = [], 0
for count in counts:
    faces.append(list(indices[cursor:cursor + count])); cursor += count


def object_mesh(name, vertices, faces):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces); data.update()
    obj = bpy.data.objects.new(name, data); bpy.context.collection.objects.link(obj)
    return obj


def arch_outline(width, bottom, spring, segments=64):
    return [(-width, bottom), (width, bottom)] + [
        (width * math.cos(i * math.pi / segments), spring + width * math.sin(i * math.pi / segments))
        for i in range(segments + 1)]


def arch_prism(name, width, bottom, spring, back, front):
    outline = arch_outline(width, bottom, spring)
    n = len(outline)
    verts = [(x, y, z) for z in [back, front] for x, y in outline]
    faces = [list(reversed(range(n))), list(range(n, 2*n))]
    faces += [[i, (i+1) % n, (i+1) % n+n, i+n] for i in range(n)]
    return object_mesh(name, verts, faces)

house = object_mesh('House', [tuple(p) for p in points], faces)
# Remove the old door and its splintered boundary in one solid cut, including its knob.
cutter = arch_prism('DoorwayCut', .36, -1.05, -.31, -.72, 1.20)
modifier = house.modifiers.new('CleanDoorway', 'BOOLEAN')
modifier.operation = 'DIFFERENCE'; modifier.solver = 'EXACT'; modifier.object = cutter
bpy.context.view_layer.objects.active = house
bpy.ops.object.modifier_apply(modifier=modifier.name)
bpy.data.objects.remove(cutter, do_unlink=True)

modifier = house.modifiers.new('MobileReduction', 'DECIMATE')
modifier.ratio = .18
bpy.context.view_layer.objects.active = house
bpy.ops.object.modifier_apply(modifier=modifier.name)

# Split AFTER decimation so collapse cannot smear roof material IDs across the boundary.
# Split faces on the roof's underside planes: no centroid-only jagged paint boundary.
bm = bmesh.new(); bm.from_mesh(house.data)
for sign in [-1, 1]:
    bmesh.ops.bisect_plane(bm, geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                          plane_co=Vector((0, .46, 0)), plane_no=Vector((sign*.82, 1, 0)), dist=0.000001)
bm.to_mesh(house.data); bm.free(); house.data.update()
for name in ['Walls', 'Roof']:
    house.data.materials.append(bpy.data.materials.new(name))
for face in house.data.polygons:
    center = face.center
    face.material_index = int(center.y + .82 * abs(center.x) > .460001)


# A closed, manifold leaf replaces all old door fragments (including its rear surface).
door = arch_prism('Door', .342, -.878, -.31, .712, .778)
bevel = door.modifiers.new('RoundedTimberEdge', 'BEVEL'); bevel.width = .009; bevel.segments = 3
bpy.context.view_layer.objects.active = door
bpy.ops.object.modifier_apply(modifier=bevel.name)
# Six fitted timber planks and darker grain sit on the solid leaf. Every detail moves with its hinge.
wood_details = []
def clip_x(poly, boundary, keep_right):
    result = []
    for a, b in zip(poly, poly[1:] + poly[:1]):
        ain = a[0] >= boundary if keep_right else a[0] <= boundary
        bin = b[0] >= boundary if keep_right else b[0] <= boundary
        if ain: result.append(a)
        if ain != bin:
            t = (boundary - a[0]) / (b[0] - a[0])
            result.append((boundary, a[1] + t * (b[1] - a[1])))
    return result

for index in range(6):
    left = -.342 + index * .114 + .002
    right = left + .110
    outline = clip_x(clip_x(arch_outline(.342, -.876, -.31), left, True), right, False)
    n = len(outline)
    vertices = [(x,y,z) for z in [.774, .791] for x,y in outline]
    faces = [list(reversed(range(n))), list(range(n,2*n))] + [[j,(j+1)%n,(j+1)%n+n,j+n] for j in range(n)]
    plank = object_mesh('Plank'+str(index), vertices, faces)
    bevel = plank.modifiers.new('SoftPlankEdge', 'BEVEL'); bevel.width = .002; bevel.segments = 2
    bpy.context.view_layer.objects.active = plank; bpy.ops.object.modifier_apply(modifier=bevel.name)
    wood_details.append((plank, 'WoodHoney' if index % 3 == 0 else 'WoodWarm' if index % 3 == 1 else 'WoodLight'))
    for grain in range(3):
        x = left + .023 + grain * .029
        top = -.31 + math.sqrt(max(0,.342**2 - x*x)) - .026
        vertices = []
        for step in range(25):
            y = -.85 + (top + .85) * step / 24
            wave = .004 * math.sin(step*.53 + index*1.7 + grain)
            vertices.extend([(x+wave-.001,y,.792),(x+wave+.001,y,.792)])
        faces = [[j*2,j*2+1,j*2+3,j*2+2] for j in range(24)]
        wood_details.append((object_mesh('Grain'+str(index)+'_'+str(grain),vertices,faces),'WoodGrain'))

# Traditional Z bracing makes the material readable at the small home-screen size.
def timber_beam(name, start, end, width, depth, material):
    center = (Vector(start) + Vector(end)) / 2
    delta = Vector(end) - Vector(start)
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    beam = bpy.context.object; beam.name = name
    beam.rotation_euler.z = math.atan2(delta.y,delta.x)
    beam.scale = (delta.length,width,depth)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bevel = beam.modifiers.new('RoundedBrace','BEVEL'); bevel.width = .007; bevel.segments = 3
    bpy.ops.object.modifier_apply(modifier=bevel.name)
    wood_details.append((beam,material))
for y in [-.72,-.32]:
    timber_beam('Brace'+str(y),(-.30,y,.812),(.30,y,.812),.055,.034,'WoodHoney')
timber_beam('DiagonalBrace',(-.27,-.69,.813),(.27,-.35,.813),.047,.035,'WoodHoney')

# Small brass knob; no high-poly fragments from the original source.
bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=.041, location=(.23, -.46, .834))
knob = bpy.context.object; knob.name = 'Knob'
for face in knob.data.polygons: face.use_smooth = True

out = Usd.Stage.CreateNew(str(output.with_suffix('.usdc')))
root = UsdGeom.Xform.Define(out, '/Home'); out.SetDefaultPrim(root.GetPrim())
UsdGeom.SetStageUpAxis(out, UsdGeom.Tokens.y); UsdGeom.SetStageMetersPerUnit(out, 1)
root.GetPrim().SetCustomDataByKey('sourceSHA256', hashlib.sha256(source.read_bytes()).hexdigest())
hinge = UsdGeom.Xform.Define(out, '/Home/DoorHinge')
hinge.AddTranslateOp().Set(Gf.Vec3d(-.355, -.89, .78))
materials = {}
colors = {'Walls': (.93,.82,.63), 'Roof': (.29,.075,.042), 'Door': (.39,.19,.065),
          'Knob': (.90,.60,.20), 'Interior': (.03,.012,.004),
          'WoodHoney': (.42,.215,.075), 'WoodWarm': (.32,.135,.038), 'WoodLight': (.38,.18,.055), 'WoodGrain': (.15,.055,.018)}
for name, color in colors.items():
    mat = UsdShade.Material.Define(out, '/Home/Materials/' + name)
    shader = UsdShade.Shader.Define(out, str(mat.GetPath()) + '/Surface')
    shader.CreateIdAttr('UsdPreviewSurface')
    shader.CreateInput('diffuseColor', Sdf.ValueTypeNames.Color3f).Set(Gf.Vec3f(*color))
    shader.CreateInput('roughness', Sdf.ValueTypeNames.Float).Set(.82)
    mat.CreateSurfaceOutput().ConnectToSource(shader.ConnectableAPI(), 'surface'); materials[name] = mat

face_totals = {}
def export_mesh(obj, name, material_index=None, hinged=False, material_name=None):
    data = obj.data; data.calc_loop_triangles()
    triangles = [t for t in data.loop_triangles if material_index is None or data.polygons[t.polygon_index].material_index == material_index]
    used = sorted(set(i for t in triangles for i in t.vertices)); remap = {old:new for new,old in enumerate(used)}
    vertices = [tuple(obj.matrix_world @ data.vertices[i].co) for i in used]
    if hinged: vertices = [(x+.355, y+.89, z-.78) for x,y,z in vertices]
    prim_name = ''.join(c if c.isalnum() or c == '_' else '_' for c in name)
    path = ('/Home/DoorHinge/' if hinged else '/Home/') + prim_name
    usd = UsdGeom.Mesh.Define(out, path); usd.CreatePointsAttr(vertices)
    usd.CreateFaceVertexCountsAttr([3]*len(triangles))
    usd.CreateFaceVertexIndicesAttr([remap[i] for t in triangles for i in t.vertices])
    usd.CreateNormalsAttr([tuple(data.corner_normals[i].vector) for t in triangles for i in t.loops])
    usd.SetNormalsInterpolation('faceVarying'); usd.CreateSubdivisionSchemeAttr('none')
    usd.CreateDoubleSidedAttr(True)
    UsdShade.MaterialBindingAPI.Apply(usd.GetPrim()).Bind(materials[material_name or name]); face_totals[name] = len(triangles)

bpy.context.view_layer.update()
export_mesh(house, 'Walls', 0); export_mesh(house, 'Roof', 1)
export_mesh(door, 'Door', hinged=True); export_mesh(knob, 'Knob', hinged=True)
for detail, material in wood_details: export_mesh(detail, detail.name, hinged=True, material_name=material)
# Recessed back and floor remain stationary when the leaf opens.
for name, verts in {
    'InteriorBack': [(-.68,-.88,-.70),(.68,-.88,-.70),(.68,.25,-.70),(-.68,.25,-.70)],
    'InteriorFloor': [(-.68,-.883,-.70),(-.68,-.883,.78),(.68,-.883,.78),(.68,-.883,-.70)]
}.items():
    usd = UsdGeom.Mesh.Define(out, '/Home/' + name); usd.CreatePointsAttr(verts)
    usd.CreateFaceVertexCountsAttr([4]); usd.CreateFaceVertexIndicesAttr([0,1,2,3])
    usd.CreateDoubleSidedAttr(True); usd.CreateSubdivisionSchemeAttr('none')
    UsdShade.MaterialBindingAPI.Apply(usd.GetPrim()).Bind(materials['Interior'])
out.GetRootLayer().Save()
UsdUtils.CreateNewUsdzPackage(Sdf.AssetPath(str(output.with_suffix('.usdc'))), str(output))
output.with_suffix('.usdc').unlink()
metadata = {'source_filename': source.name, 'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
            'source_triangles': len(counts), 'runtime_triangles': face_totals,
            'door_hinge': [-.355,-.89,.78], 'door_opening': {'half_width': .36, 'spring_height': -.31, 'front_z': .78},
            'door_repair': 'solid beveled arch, exact boolean aperture, six timber planks with grain and Z braces',
            'roof_repair': 'faces split along underside planes before full terracotta material assignment',
            'materials': 'warm cream walls, terracotta roof, timber door, brass knob',
            'tool': 'Blender + USD, deterministic geometry preparation', 'paid_generation': False}
output.with_suffix('.json').write_text(json.dumps(metadata, indent=2)+'\n')
print('HOME_ASSET', json.dumps(metadata))
