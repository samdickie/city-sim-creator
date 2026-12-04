"""Renders the Build menu pictures (assets/icons/<item>.png) in Blender.

Each picture is a little diorama of one plot, built from the same building
models the game uses (tools/make_buildings.py) and the same colours, laid out
like the game lays them out, with the same stone, slate, grass and tarmac photos.

    python tools/make_menu_pictures.py assets/icons assets/textures [only_this_item]
"""
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_buildings as mb  # noqa: E402

# Colours from scripts/world3d.gd. The game treats its building and prop colours
# as sRGB (its shaders make them linear), so those are passed with srgb=True here;
# the ground, trees and the shader's own fixed colours are linear.
RED_SANDSTONE = (0.60, 0.34, 0.27)
BLONDE_SANDSTONE = (0.80, 0.69, 0.52)
WHITE_RENDER = (0.90, 0.89, 0.85)
CREAM_RENDER = (0.86, 0.80, 0.67)
GREY_RENDER = (0.66, 0.66, 0.64)
SLATE = (0.25, 0.27, 0.31)
SHED_METAL = (0.55, 0.58, 0.62)
SHED_GREEN = (0.36, 0.45, 0.40)
CONCRETE = (0.64, 0.64, 0.62)
PAVEMENT = (0.66, 0.65, 0.62)
DRIVEWAY = (0.58, 0.56, 0.53)
COURT = (0.55, 0.54, 0.50)
CAR_PARK = (0.20, 0.20, 0.21)
YARD = (0.50, 0.50, 0.48)
LAWN = (0.33, 0.52, 0.24)
HONEY_STONE = (0.84, 0.71, 0.50)
CREAM_STONE = (0.88, 0.84, 0.74)
MODERN_WHITE = (0.92, 0.92, 0.90)
GLASS_FRAME = (0.30, 0.33, 0.36)
TRIM = (0.93, 0.91, 0.86)
POLICE_BLUE = (0.10, 0.20, 0.50)
FIRE_RED = (0.72, 0.08, 0.06)
CROSS_RED = (0.82, 0.06, 0.06)
AMBULANCE_YELLOW = (0.92, 0.84, 0.16)
CRANE_YELLOW = (0.95, 0.74, 0.10)
SOIL = (0.32, 0.23, 0.16)
TURBINE_WHITE = (0.92, 0.93, 0.93)
PANEL_BLUE = (0.10, 0.15, 0.28)
TANK_GREY = (0.64, 0.70, 0.74)
GREEN_SPEC = (0.42, 0.68, 0.30)
BUNKER_SAND = (0.86, 0.80, 0.62)
BUS_RED = (0.70, 0.12, 0.12)
TRAIN_RED = (0.62, 0.12, 0.18)
TEAM_BLUE = (0.12, 0.28, 0.62)
HULL_WHITE = (0.94, 0.94, 0.92)
SHIP_HULL = (0.20, 0.22, 0.26)
CHARCOAL = (0.22, 0.23, 0.25)
PLANT_BLUE = (0.34, 0.41, 0.48)
GAS_SILVER = (0.78, 0.80, 0.82)
GAS_BLUE = (0.10, 0.36, 0.56)
NUCLEAR_CONCRETE = (0.80, 0.80, 0.78)
NUCLEAR_BLUE = (0.30, 0.42, 0.56)
HEDGE = (0.16, 0.30, 0.12)
POLICE_ROOF = (0.17, 0.24, 0.40)
COPPER_GREEN = (0.40, 0.64, 0.54)
SALTIRE_BLUE = (0.0, 0.37, 0.72)
GLASS_BLUE = (0.24, 0.38, 0.52)
CONTAINERS = [(0.62, 0.18, 0.12), (0.12, 0.30, 0.55), (0.75, 0.55, 0.10), (0.20, 0.45, 0.30)]
CAR_PAINT = [(0.55, 0.05, 0.05), (0.05, 0.12, 0.35), (0.85, 0.85, 0.85), (0.08, 0.08, 0.08), (0.45, 0.45, 0.47)]

TEXTURES = {}
AVERAGES = {}
_materials = {}


# ------------------------------------------------------------------ materials

def _load_textures(folder):
    for name in ("sandstone", "slate", "grass", "tarmac"):
        path = os.path.join(folder, name + ".jpg")
        if os.path.exists(path):
            img = bpy.data.images.load(path)
            TEXTURES[name] = img
            px = list(img.pixels[:])   # linear floats, RGBA
            n = len(px) // 4
            step = max(1, n // 4000)
            sums = [0.0, 0.0, 0.0]
            count = 0
            for k in range(0, n, step):
                for c in range(3):
                    sums[c] += px[k * 4 + c]
                count += 1
            AVERAGES[name] = [s / count for s in sums]


def _textured(nodes, links, tex, tint, metres):
    """A colour = tint x (photo / its average colour), projected from the box sides."""
    coord = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (1 / metres, 1 / metres, 1 / metres)
    links.new(coord.outputs["Object"], mapping.inputs["Vector"])
    img = nodes.new("ShaderNodeTexImage")
    img.image = TEXTURES[tex]
    img.projection = "BOX"
    img.projection_blend = 0.3
    links.new(mapping.outputs["Vector"], img.inputs["Vector"])
    avg = AVERAGES[tex]
    mix = nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    links.new(img.outputs["Color"], mix.inputs["A"])
    mix.inputs["B"].default_value = (tint[0] / avg[0], tint[1] / avg[1], tint[2] / avg[2], 1.0)
    return mix.outputs["Result"]


def lin(c):
    """An sRGB colour made linear (as the game's shaders do)."""
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c[:3])


def material(kind, tint=(0.8, 0.8, 0.8), rough=0.85, metal=0.0, emit=None, srgb=False):
    """kind: 'plain', 'stone' (sandstone photo), 'slate', 'grass', 'tarmac' or 'glass'.
    srgb: the tint is an sRGB colour from the game (made linear here)."""
    if srgb:
        tint = lin(tint)
    key = (kind, tuple(round(c, 4) for c in tint), rough, metal)
    if key in _materials:
        return _materials[key]
    m = bpy.data.materials.new("%s_%d" % (kind, len(_materials)))
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    photo = {"stone": ("sandstone", 3.0), "slate": ("slate", 2.5), "grass": ("grass", 6.0),
             "tarmac": ("tarmac", 4.0)}.get(kind)
    if photo and photo[0] in TEXTURES:
        links.new(_textured(nodes, links, photo[0], tint, photo[1]), bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (tint[0], tint[1], tint[2], 1.0)
    _materials[key] = m
    return m


def model_materials(wall, roof, r):
    """One material per model part, as the game's model shader colours them."""
    def pick(x, options):
        return options[int(x * 6) % 6]
    doors = [(0.08, 0.16, 0.32), (0.10, 0.24, 0.16), (0.45, 0.08, 0.08), (0.05, 0.05, 0.06),
             (0.32, 0.10, 0.16), (0.06, 0.28, 0.30)]
    fascias = [(0.04, 0.16, 0.10), (0.03, 0.06, 0.20), (0.03, 0.03, 0.035), (0.36, 0.03, 0.04),
               (0.62, 0.42, 0.06), (0.04, 0.22, 0.24)]
    awnings = [(0.55, 0.10, 0.10), (0.10, 0.32, 0.20), (0.10, 0.16, 0.38), (0.50, 0.40, 0.10),
               (0.15, 0.15, 0.15), (0.45, 0.18, 0.30)]
    finish = (r * 3.3) % 1    # flat roofs: membrane, gravel or sedum
    lead = (0.045, 0.048, 0.052) if finish < 0.55 else (0.12, 0.118, 0.112)
    green = (0.10, 0.12, 0.04) if finish < 0.45 else (0.12, 0.118, 0.112)
    parts = {
        "stone": material("stone", wall, srgb=True), "roof": material("slate", roof, 0.65, srgb=True),
        "glass": material("plain", (0.05, 0.07, 0.09), 0.08, 0.35), "frame": material("plain", (0.88, 0.87, 0.82), 0.55),
        "door": material("plain", pick((r * 3.7) % 1, doors), 0.4), "metal": material("plain", (0.09, 0.09, 0.10), 0.45, 0.4),
        "pot": material("plain", (0.30, 0.11, 0.06)), "fascia": material("plain", pick((r * 5.3) % 1, fascias), 0.35),
        "render": material("plain", wall, srgb=True), "awning": material("plain", pick((r * 2.9) % 1, awnings)),
        "lead": material("plain", lead, 0.8), "cladding": material("plain", wall, 0.5, 0.35, srgb=True),
        "sheet": material("plain", roof, 0.5, 0.35, srgb=True), "accent": material("plain", roof, 0.4, srgb=True),
        "curtain": material("plain", tuple(c * 0.8 for c in lin(wall)), 0.05, 0.55),
        "display": material("plain", (0.10, 0.09, 0.08), 0.06, 0.3), "beacon": material("plain", (0.5, 0.04, 0.03)),
        "lamp": material("plain", (0.80, 0.80, 0.76), 0.5), "office": material("plain", (0.06, 0.07, 0.085), 0.05, 0.4),
        "green": material("plain", green, 0.95),
        "cool": material("plain", (0.50, 0.50, 0.48) if finish < 0.6 else (0.36, 0.34, 0.31), 0.85),
    }
    return [parts[name] for name in mb.MATERIALS]


# ------------------------------------------------------------------ the plot
# Plot frame, as in the game: "along" runs along the street (x), "back" is the
# distance in from the street edge, which is at y = +25 (the street is in front).

def _y(back, d):
    return 25.0 - back - d / 2


def _mesh_object(name, builder, materials):
    me = bpy.data.meshes.new(name)
    me.from_pydata(builder.verts, [], builder.faces)
    me.update()
    for m in materials:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", builder.mats)
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj


# The Bay Area's versions of the sandstone models (as world3d.gd CALIFORNIA and
# MODEL_VARIANTS), so the menu matches the game. Empty it for the old look.
CALIFORNIA_MODELS = {"terrace": "ca_townhouse", "terrace_b": "ca_townhouse_b",
                     "tenement3": "ca_apartments3", "tenement4": "ca_apartments4"}


def model(name, along, back, w, d, total_h=None, wall=BLONDE_SANDSTONE, roof=SLATE, r=0.3, z0=0.0, turn=0):
    """turn: quarter turns anticlockwise seen from above (w and d are the model's own, before turning)."""
    if CALIFORNIA_MODELS:
        if name.startswith("classical"):
            name = "ca_" + name
        name = CALIFORNIA_MODELS.get(name, name)
        if name.startswith("ca_") and roof == SLATE:
            roof = CLAY_TILE
    builder, dims = mb.MODELS[name]()
    if total_h is None:
        total_h = dims[2] + dims[3]          # as built, unstretched
    obj = _mesh_object(name, builder, model_materials(wall, roof, r))
    obj.location = (along, _y(back, d if turn % 2 == 0 else w), z0)
    obj.scale = (w / dims[0], d / dims[1], total_h / (dims[2] + dims[3]))
    obj.rotation_euler = (0.0, 0.0, math.pi / 2 * turn)
    return obj


def box(along, back, w, d, h, colour, z0=0.0, kind="plain", rough=0.85, srgb=True):
    b = mb.Builder()
    y = _y(back, d)
    b.box(along - w / 2, along + w / 2, y - d / 2, y + d / 2, z0, z0 + h, "stone")
    return _mesh_object("box", b, [material(kind, colour, rough, srgb=srgb)] * len(mb.MATERIALS))


def slab(along, back, w, d, colour, lift=0.0, kind="plain"):
    return box(along, back, w, d, 0.12 + lift, colour, 0.0, kind)


def gabled(along, back, w, d, h, rise, colour, roof=SLATE, windows=True):
    """A simple block with a slate roof and rows of windows (like the game's plain blocks)."""
    box(along, back, w, d, h, colour, kind="stone")
    b = mb.Builder()
    y = _y(back, d)
    if rise > 0:
        sec = [(y - d / 2 - 0.4, h - 0.1), (y + d / 2 + 0.4, h - 0.1), (y, h + rise)]
        b.extrude_x(sec, along - w / 2 - 0.2, along + w / 2 + 0.2, "stone")
        _mesh_object("roof", b, [material("slate", roof, 0.65, srgb=True)] * len(mb.MATERIALS))
    if windows:
        g = mb.Builder()
        floors = max(1, int(h / 3.0))
        for f in range(floors):
            z = 1.0 + f * 3.0
            x = along - w / 2 + 1.6
            while x < along + w / 2 - 1.2:
                g.box(x - 0.55, x + 0.55, y + d / 2, y + d / 2 + 0.05, z, z + 1.5, "stone")
                x += 2.8
        _mesh_object("windows", g, [material("plain", (0.05, 0.07, 0.09), 0.1, 0.3)] * len(mb.MATERIALS))


def cylinder(along, back, radius, h, colour, z0=0.0, taper=1.0, srgb=True):
    b = mb.Builder()
    y = _y(back, 0)
    sides = 24
    bottom = [(along + radius * math.cos(2 * math.pi * k / sides), y + radius * math.sin(2 * math.pi * k / sides))
              for k in range(sides)]
    top = [(along + radius * taper * math.cos(2 * math.pi * k / sides), y + radius * taper * math.sin(2 * math.pi * k / sides))
           for k in range(sides)]
    pts = [(x, yy, z0) for x, yy in bottom] + [(x, yy, z0 + h) for x, yy in top]
    faces = [list(range(sides))[::-1], list(range(sides, 2 * sides))]
    for k in range(sides):
        j = (k + 1) % sides
        faces.append([k, j, sides + j, sides + k])
    b._add(pts, faces, "stone")
    return _mesh_object("cyl", b, [material("plain", colour, 0.8, srgb=srgb)] * len(mb.MATERIALS))


def tree(along, back, h=9.0, colour=(0.20, 0.36, 0.13), kind="broad"):
    cylinder(along, back, 0.18 + h * 0.015, h * 0.5, (0.30, 0.22, 0.15), srgb=False)
    y = _y(back, 0)
    if kind == "conifer":
        for k in range(3):
            cylinder(along, back, h * (0.22 - k * 0.05), h * 0.3, colour, h * (0.2 + k * 0.22), 0.0, srgb=False)
        return
    for dx, dy, dz, s in ((0, 0, 0.62, 0.32), (0.18, 0.1, 0.55, 0.22), (-0.15, -0.12, 0.6, 0.24), (0.05, -0.15, 0.75, 0.2)):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=h * s,
                                              location=(along + dx * h, y + dy * h, h * dz))
        o = bpy.context.active_object
        o.scale = (1.0, 1.0, 0.85)
        o.data.materials.append(material("plain", (colour[0] * (1 + dx), colour[1] * (1 + dz * 0.2), colour[2]), 0.95))


def car(along, back, colour, across=False):
    w, d = (1.8, 4.2) if not across else (4.2, 1.8)
    box(along, back, w, d, 0.8, colour, 0.25, rough=0.3)
    box(along, back + (0.3 if not across else 0), w * 0.85, d * 0.5, 0.6, (0.06, 0.08, 0.10), 1.05, rough=0.2,
        srgb=False)


def hedge(along, back, w, d, h=1.1):
    box(along, back, w, d, h, HEDGE, rough=0.95)


def fence(depth=48.0):
    for (a, b, w, d) in ((0, 0.5, 48, 0.15), (0, depth - 1.5, 48, 0.15), (-24, 0.5, 0.15, depth - 2), (24, 0.5, 0.15, depth - 2)):
        box(a, b, w, d, 2.4, (0.35, 0.38, 0.36))


def ground(kind="grass", sea=False, road=True):
    """The plot as a thick tile, with the street in front (and the sea for marinas and harbours)."""
    b = mb.Builder()
    b.box(-25, 25, -25, 25, -3.0, -0.02, "stone")
    _mesh_object("ground", b, [material("grass" if kind == "grass" else "plain",
                                        (0.20, 0.30, 0.12) if kind == "grass" else kind, 0.95)] * len(mb.MATERIALS))
    s = mb.Builder()
    s.box(-25.05, 25.05, -25.05, 25.05, -6.0, -3.0, "stone")
    _mesh_object("soil", s, [material("plain", (0.22, 0.16, 0.11))] * len(mb.MATERIALS))
    if road:
        t = mb.Builder()
        t.box(-25, 25, 25, 37, -3.0, 0.0, "stone")
        _mesh_object("road", t, [material("tarmac", (0.16, 0.16, 0.17), 0.9)] * len(mb.MATERIALS))
        for k in range(5):
            m = mb.Builder()
            m.box(-22 + k * 10, -18 + k * 10, 30.9, 31.1, 0.0, 0.03, "stone")
            _mesh_object("line", m, [material("plain", (0.9, 0.9, 0.86))] * len(mb.MATERIALS))
    if sea:
        w = mb.Builder()
        w.box(-25, 25, -60, -25, -4.0, -0.6, "stone")
        _mesh_object("sea", w, [material("plain", (0.04, 0.12, 0.18), 0.05, 0.2)] * len(mb.MATERIALS))


# ------------------------------------------------------------------ the items

STUCCO_WHITE = (0.93, 0.91, 0.86)
STUCCO_CREAM = (0.90, 0.84, 0.70)
STUCCO_SAND = (0.84, 0.74, 0.58)
STUCCO_PEACH = (0.90, 0.74, 0.62)
CLAY_TILE = (0.70, 0.36, 0.24)
SHINGLE_GREY = (0.40, 0.40, 0.40)
OFFICE_GLASS = (0.30, 0.38, 0.46)


def palm(along, back, h=12.0):
    """A Californian fan palm: a slim trunk and a tuft of drooping fronds (the game's TreeKind.PALM)."""
    cylinder(along, back, 0.32, h, (0.42, 0.34, 0.25), taper=0.7, srgb=False)
    y = _y(back, 0)
    for k in range(8):
        a = 2 * math.pi * k / 8
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=1.0,
                                              location=(along + math.cos(a) * 1.5, y + math.sin(a) * 1.5, h - 0.4))
        o = bpy.context.active_object
        o.scale = (2.0, 0.45, 0.22)
        o.rotation_euler = (0.0, math.radians(18), a)
        o.data.materials.append(material("plain", (0.13, 0.24, 0.08), 0.9))


def homes_0():
    # Californian homes, as the game draws low-density plots: a ranch house, a
    # Spanish revival villa, a Spanish bungalow and a modern house.
    ground()
    names = ["ranch", "ca_villa", "mission", "ca_modern"]
    walls = [STUCCO_CREAM, STUCCO_WHITE, STUCCO_PEACH, STUCCO_WHITE]
    roofs = [SHINGLE_GREY, CLAY_TILE, CLAY_TILE, SHINGLE_GREY]
    for k, along in enumerate((-17.25, -5.75, 5.75, 17.25)):
        w = 8.0 if names[k] in ("ranch", "mission") else 7.4
        house = along - 5.3 + w / 2
        model(names[k], house, 6.0, w, 8.0, None, walls[k], roofs[k], r=0.17 * k + 0.1)
        slab(along - 5.3 + w + 1.5, 0.0, 2.6, 14.0, DRIVEWAY)
        if k % 2 == 0:
            car(along - 5.3 + w + 1.5, 1.0, CAR_PAINT[k])
        if k % 2 == 1:
            palm(house - w / 2 + 0.5, 2.0, 11.0 + k)
        tree(along + 1.5, 24.0, 8.0)


def homes_1():
    ground()
    for row_back, kinds in ((4.0, ("terrace", "terrace_b", "terrace")), (37.0, ("terrace_b", "terrace", "terrace_b"))):
        for along, name in zip((-15.5, 0.0, 15.5), kinds):
            model(name, along, row_back, 15.0, 8.5, 9.4, STUCCO_CREAM if row_back < 10 else STUCCO_PEACH)
        hedge(0.0, row_back - 3.6, 47.0, 0.7, 1.0)
    slab(0.0, 0.0, 48.0, 3.0, PAVEMENT)
    slab(0.0, 23.0, 48.0, 3.0, DRIVEWAY)
    for along in (-14.0, 9.0, 20.0):
        tree(along, 17.0, 8.0)


def modern_block(along, back, w, d, storeys, cladding, glassy=False, variant="modern_floor"):
    """A modern block stacked from storeys, as the game builds it, with balconies."""
    floor = "glass_floor" if glassy else variant
    model("modern_base", along, back, w, d, 4.6, cladding)
    body = max(storeys - 3, 1)
    for f in range(body):
        model(floor, along, back, w, d, 3.2, cladding, z0=4.6 + f * 3.2)
        side = 0.22 if f % 2 == 0 else -0.22
        box(along + w * side, back - 1.6, w * 0.44, 1.6, 0.22, TRIM, 4.6 + f * 3.2)
        box(along + w * side, back - 1.6, w * 0.44, 0.08, 1.05, (0.55, 0.66, 0.72), 4.82 + f * 3.2, rough=0.1)
    model("modern_top", along, back, w, d, None, cladding, z0=4.6 + body * 3.2)


TIMBER = (0.56, 0.38, 0.23)


def homes_2():
    ground("grass")
    model("classical6_bays", -12.5, 3.0, 21.0, 13.0, 27.6, STUCCO_CREAM)
    modern_block(12.5, 3.0, 21.0, 13.0, 8, TIMBER)
    slab(0.0, 17.5, 46.0, 15.0, LAWN)
    for along in (-15, 0, 15):
        tree(along, 25.0, 9.0)
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)


def car_park_front(from_back, to_back):
    """The car park in front of a set-back strip mall or office, palms at its corners (world3d _front_car_park)."""
    slab(0.0, from_back, 46.0, to_back - from_back, CAR_PARK)
    for k in range(7):
        car(-18 + k * 6, from_back + 2.8, CAR_PAINT[k % 5])
    for k in range(5):
        car(-14 + k * 7, to_back - 3.0, CAR_PAINT[(k + 2) % 5])
    for along in (-20.5, 20.5):
        palm(along, from_back + 1.5, 11.0)


def shops_0():
    # A strip mall set back behind its car park (the game's small shops).
    ground()
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)
    car_park_front(3.5, 20.5)
    model("strip_mall", 0.0, 21.0, 46.0, 17.0, 8.0, STUCCO_CREAM, CLAY_TILE, r=0.3)


def shops_1():
    ground()
    # Main-street shops with flats above (the game's medium-density shops).
    model("ca_mainstreet3", -12.5, 3.0, 23.0, 18.0, 11.1, STUCCO_PEACH, CLAY_TILE, r=0.15)
    model("ca_mainstreet3_b", 12.5, 3.0, 23.0, 18.0, 11.1, STUCCO_WHITE, (0.80, 0.52, 0.40), r=0.5)
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)
    slab(0.0, 17.0, 47.0, 31.0, CAR_PARK)
    for k in range(7):
        car(-17 + k * 6, 22.0, CAR_PAINT[(k + 2) % 5])


def shops_2():
    ground()
    model("classical5_shops", -12.5, 3.0, 23.0, 18.0, 24.2, STUCCO_CREAM, r=0.4)
    model("classical6_shops", 12.5, 3.0, 23.0, 18.0, 27.6, STUCCO_SAND, r=0.7)
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)
    box(0.0, 28.0, 40.0, 19.0, 9.0, CONCRETE)


def offices_0():
    # A low glass office set back behind its car park (the game's small offices).
    ground()
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)
    car_park_front(3.5, 18.5)
    model("glass_office2", 0.0, 19.5, 40.0, 18.0, 10.0, OFFICE_GLASS, MODERN_WHITE, r=0.4)
    slab(0.0, 39.5, 44.0, 8.0, CAR_PARK)


def offices_1():
    ground()
    model("classical4", -12.5, 3.0, 23.0, 18.0, 19.9, STUCCO_WHITE, r=0.5)
    modern_block(12.5, 3.0, 23.0, 18.0, 6, (0.80, 0.81, 0.80), glassy=True)
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)
    slab(0.0, 25.0, 44.0, 23.0, CAR_PARK)
    for k in range(7):
        car(-17 + k * 6, 30.0, CAR_PAINT[(k + 3) % 5])


def offices_2():
    ground()
    modern_block(-12.5, 3.0, 23.0, 18.0, 13, (0.30, 0.36, 0.44), glassy=True)
    modern_block(12.5, 3.0, 23.0, 18.0, 10, (0.78, 0.80, 0.82), glassy=True)
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)
    box(0.0, 28.0, 40.0, 19.0, 9.0, CONCRETE)


def industry():
    ground(YARD)
    model("shed", 0.0, 6.0, 34.0, 28.0, 10.2, SHED_METAL, (0.44, 0.46, 0.50))
    for k in range(4):
        box(-14.0 + k * 3.0, 40.0, 2.5, 6.1, 2.6 * (1 + k % 2), CONTAINERS[k])
    for k in range(3):
        car(12.0 + k * 3.0, 0.8, CAR_PAINT[k])


def road():
    ground()
    slab(0.0, 19.0, 50.0, 12.0, (0.16, 0.16, 0.17), kind="tarmac")
    slab(0.0, 16.0, 50.0, 3.0, PAVEMENT)
    slab(0.0, 31.0, 50.0, 3.0, PAVEMENT)
    for k in range(5):
        slab(-20 + k * 10, 24.8, 4.0, 0.25, (0.9, 0.9, 0.86), 0.02)
    for along in (-16, 4, 18):
        tree(along, 6.0, 8.0)
    car(-6.0, 22.0, CAR_PAINT[0], across=True)


def avenue():
    """Two lanes each way, a planted strip down the middle (as road.gdshader draws kind 1)."""
    ground(road=False)
    slab(0.0, 15.0, 50.0, 20.0, (0.16, 0.16, 0.17), kind="tarmac")
    slab(0.0, 15.0, 50.0, 2.2, PAVEMENT, 0.03)
    slab(0.0, 32.8, 50.0, 2.2, PAVEMENT, 0.03)
    slab(0.0, 23.5, 50.0, 3.0, (0.30, 0.44, 0.18), 0.05)
    for back in (20.25, 29.55):
        for k in range(5):
            slab(-20 + k * 10, back, 4.0, 0.2, (0.9, 0.9, 0.86), 0.02)
    for along in (-17, 0, 17):
        tree(along, 25.0, 6.0)
    for along in (-19, -6, 7, 20):
        tree(along, 9.0, 8.0)
    car(-8.0, 17.6, CAR_PAINT[0], across=True)
    car(6.0, 20.9, CAR_PAINT[2], across=True)
    car(-2.0, 30.2, CAR_PAINT[1], across=True)


def motorway():
    """Three lanes each way, hard shoulders and a barrier (as road.gdshader draws kind 2)."""
    ground(road=False)
    slab(0.0, 11.0, 50.0, 28.0, (0.16, 0.16, 0.17), kind="tarmac")
    slab(0.0, 24.1, 50.0, 1.8, (0.50, 0.50, 0.48), 0.03)
    box(0.0, 24.75, 50.0, 0.5, 0.8, (0.64, 0.64, 0.62))
    for off in (1.35, 12.0):
        for sign in (-1, 1):
            slab(0.0, 25.0 + sign * off - 0.1, 50.0, 0.2, (0.9, 0.9, 0.86), 0.02)
    for off in (5.0, 8.5):
        for sign in (-1, 1):
            for k in range(5):
                slab(-20 + k * 10, 25.0 + sign * off - 0.1, 4.0, 0.2, (0.9, 0.9, 0.86), 0.02)
    car(-10.0, 14.3, CAR_PAINT[0], across=True)
    car(8.0, 17.8, CAR_PAINT[2], across=True)
    car(-2.0, 21.2, CAR_PAINT[3], across=True)
    car(12.0, 27.5, CAR_PAINT[1], across=True)
    car(-14.0, 34.6, CAR_PAINT[4], across=True)


def grid():
    ground()
    slab(0.0, 19.0, 50.0, 12.0, (0.16, 0.16, 0.17), kind="tarmac")
    slab(0.0, 0.0, 12.0, 50.0, (0.16, 0.16, 0.17), lift=0.02, kind="tarmac")
    for (a, b) in ((-15, 4), (15, 36)):
        model("villa", a, b, 7.4, 8.0, 9.0, RED_SANDSTONE)


def bulldoze():
    ground((0.32, 0.25, 0.18))
    for k, (a, b, s) in enumerate(((-8, 18, 3.0), (-3, 22, 2.2), (4, 16, 2.6), (8, 26, 1.8))):
        box(a, b, s * 3, s * 2.5, s, (0.45 + k * 0.03, 0.40, 0.34))
    box(10.0, 8.0, 3.0, 6.0, 2.2, CRANE_YELLOW, 0.6)
    box(10.0, 9.0, 2.4, 2.4, 2.0, CRANE_YELLOW, 2.8)
    box(10.0, 4.0, 3.4, 1.0, 1.4, (0.25, 0.25, 0.25), 0.3)


def reclaim():
    """Reclaim land: sandy new land pushed out into the water, a dump truck tipping fill at its edge."""
    ground((0.50, 0.38, 0.22), sea=True, road=False)                    # the new land, sand-coloured fill (linear)
    slab(0.0, 0.0, 50.0, 14.0, (0.42, 0.56, 0.28))                      # the old shore at the front
    for k, (a, b, s) in enumerate(((-15, 50, 2.6), (-5, 52, 2.2), (6, 50, 2.8), (16, 53, 2.0))):
        box(a, b, s * 3, s * 2.6, s * 0.8 + 0.6, (0.74 + k * 0.02, 0.64, 0.47), -1.2)   # heaps tipped into the water
    box(2.0, 30.0, 3.4, 4.0, 3.0, CRANE_YELLOW, 0.8)                    # dump truck: cab
    box(2.0, 34.0, 3.6, 8.0, 1.6, (0.30, 0.30, 0.30), 0.6)              # chassis
    box(2.0, 35.0, 3.4, 7.0, 2.4, CRANE_YELLOW, 2.0)                    # body
    for (a, b) in ((0.2, 31.0), (3.8, 31.0), (0.2, 37.0), (3.8, 37.0)):
        box(a, b, 0.8, 1.8, 1.8, (0.12, 0.12, 0.12), 0.0)               # wheels


def park():
    ground()
    slab(0.0, 0.0, 3.0, 50.0, (0.72, 0.66, 0.52))
    slab(0.0, 23.0, 50.0, 3.0, (0.72, 0.66, 0.52), 0.02)
    for (a, b, h) in ((-14, 8, 12), (-16, 36, 10), (13, 10, 9), (16, 34, 13), (-6, 40, 8), (7, 4, 8)):
        tree(a, b, h)
    tree(14, 22, 11, (0.10, 0.22, 0.13), "conifer")
    box(-6.0, 26.5, 2.0, 0.6, 0.9, (0.40, 0.28, 0.18))


def wood_tree(along, back, h, kind, rnd, spread=1.0):
    """A tree as the game's woods draw them (world3d.gd _tree): game colours, so made linear."""
    y = _y(back, 0)
    if kind == "spruce":
        cylinder(along, back, 0.35, h * 0.3, (0.30, 0.22, 0.15))
        green = (0.11, 0.24, 0.15)
        for k in range(3):
            shade = rnd.uniform(0.85, 1.15)
            cylinder(along, back, h * (0.21 - k * 0.05), h * (0.5 - k * 0.08), tuple(c * shade for c in green),
                     h * (0.12 + k * 0.24), 0.0)
        return
    if kind == "birch":
        cylinder(along, back, 0.25, h * 0.62, (0.80, 0.78, 0.72))
        green, parts = (0.36, 0.48, 0.18), [(0, 0, 0.6, 0.17), (0.04, -0.03, 0.76, 0.14)]
    else:
        cylinder(along, back, 0.4, h * 0.5, (0.30, 0.22, 0.15))
        green = (rnd.uniform(0.20, 0.28), rnd.uniform(0.33, 0.42), rnd.uniform(0.11, 0.16))
        w = rnd.uniform(0.5, 0.75) * spread * 0.5
        parts = [(0, 0, 0.64, w)] + [(rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), rnd.uniform(0.55, 0.78),
                                      w * rnd.uniform(0.5, 0.65)) for _ in range(2)]
    for dx, dy, dz, s in parts:
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=h * s, location=(along + dx * h, y + dy * h, h * dz))
        o = bpy.context.active_object
        o.scale = (1.0, 1.0, 0.75)
        shade = rnd.uniform(0.85, 1.15)
        o.data.materials.append(material("plain", tuple(c * shade for c in green), 0.95, srgb=True))


def woodland():
    """Planted woodland as the game draws it: close mixed trees on the woods' dark floor, bigger and
    closer inside, thinner at the edge with birch there, and a stand of spruce."""
    import random
    rnd = random.Random(11)
    ground((0.20, 0.27, 0.12), road=False)
    box(0.0, 0.5, 49.0, 49.0, 0.08, (0.20, 0.27, 0.12), 0.0)   # the woods' dark floor (terrain WOOD_FLOOR, sRGB)
    n = 5
    for gy in range(n):
        for gx in range(n):
            along = -20.0 + gx * 10.0 + rnd.uniform(-2.5, 2.5)
            back = 5.0 + gy * 10.0 + rnd.uniform(-2.5, 2.5)
            edge = gx in (0, n - 1) or gy in (0, n - 1)
            if edge and rnd.random() < 0.35:
                continue          # thinner at the edge
            if 3 <= gx and gy <= 1:
                kind = "spruce"   # a stand of conifers
            elif edge and rnd.random() < 0.35:
                kind = "birch"
            else:
                kind = "broad"
            h = rnd.uniform(9.0, 13.0) if edge else rnd.uniform(13.0, 17.0)
            wood_tree(along, back, h, kind, rnd, 1.15 if edge else 1.6)


def coal():
    ground(YARD)
    model("coal_plant", 0.0, 3.0, 44.0, 44.0, None, CONCRETE, PLANT_BLUE)
    fence()


def gas():
    ground(YARD)
    model("gas_plant", 0.0, 3.0, 44.0, 44.0, None, GAS_SILVER, GAS_BLUE)
    fence()


def nuclear():
    ground(YARD)
    model("nuclear_plant", 0.0, 2.0, 46.0, 46.0, None, NUCLEAR_CONCRETE, NUCLEAR_BLUE)
    fence()


def wind():
    ground()
    slab(0.0, 22.0, 8.0, 8.0, YARD)
    cylinder(0.0, 25.0, 1.5, 62.0, TURBINE_WHITE, taper=0.6)
    y = _y(25.0, 0)
    b = mb.Builder()
    b.box(-1.5, 1.5, y - 4.5, y + 4.5, 60.5, 63.5, "stone")
    for k in range(3):
        a = math.radians(20 + k * 120)
        cx, cz = 0.0, 62.0
        tip = (cx + 34 * math.cos(a), cz + 34 * math.sin(a))
        nx, nz = -math.sin(a) * 0.7, math.cos(a) * 0.7
        pts = [(cx + nx, y + 4.6, cz + nz), (cx - nx, y + 4.6, cz - nz), (tip[0], y + 4.6, tip[1]),
               (cx + nx, y + 4.9, cz + nz), (cx - nx, y + 4.9, cz - nz), (tip[0], y + 4.9, tip[1])]
        b._add(pts, [[0, 2, 1], [3, 4, 5], [0, 1, 4, 3], [1, 2, 5, 4], [2, 0, 3, 5]], "stone")
    _mesh_object("turbine", b, [material("plain", TURBINE_WHITE, 0.4, srgb=True)] * len(mb.MATERIALS))


def solar():
    ground()
    for k in range(6):
        y = _y(0, 0) - 7.0 - k * 7.2
        b = mb.Builder()
        t = math.radians(25)
        pts = [(-22, y - 1.8 * math.cos(t), 0.6), (22, y - 1.8 * math.cos(t), 0.6),
               (22, y + 1.8 * math.cos(t), 0.6 + 3.6 * math.sin(t)), (-22, y + 1.8 * math.cos(t), 0.6 + 3.6 * math.sin(t))]
        pts += [(x, yy, z + 0.12) for x, yy, z in pts]
        b.hexa(pts, "stone")
        _mesh_object("panel", b, [material("plain", PANEL_BLUE, 0.15, 0.4, srgb=True)] * len(mb.MATERIALS))


def power_line():
    ground()
    for along, back in ((-12.0, 12.0), (12.0, 38.0)):
        for dx in (-2.0, 2.0):
            box(along + dx, back, 0.4, 0.4, 26.0, (0.55, 0.57, 0.6))
        box(along, back, 10.0, 0.5, 0.5, (0.55, 0.57, 0.6), 22.0)
        box(along, back, 7.0, 0.5, 0.5, (0.55, 0.57, 0.6), 25.0)


def water_pump():
    ground(YARD)
    gabled(-12.0, 5.0, 12.0, 9.0, 5.5, 3.0, RED_SANDSTONE, windows=False)
    for along in (6.0, 18.0):
        cylinder(along, 21.0, 5.0, 7.0, TANK_GREY)
    box(0.0, 12.0, 20.0, 0.8, 0.8, CHARCOAL)
    fence()


def water_tower():
    ground()
    slab(0.0, 10.0, 30.0, 30.0, YARD)
    model("water_tower", 0.0, 17.0, 16.0, 16.0, None, CONCRETE)
    box(14.0, 4.0, 6.0, 5.0, 3.0, CONCRETE)


def landfill():
    ground(SOIL)
    slab(0.0, 6.0, 44.0, 40.0, SOIL, 1.5)
    slab(0.0, 10.0, 34.0, 32.0, (0.40, 0.36, 0.30), 3.5)
    slab(2.0, 15.0, 22.0, 22.0, (0.36, 0.34, 0.29), 5.5)
    slab(-20.0, 0.0, 4.0, 10.0, YARD)
    box(-20.0, 2.0, 2.6, 7.0, 3.2, CRANE_YELLOW)
    fence()


def recycling():
    ground(YARD)
    model("shed", -5.0, 8.0, 32.0, 20.0, 12.0, SHED_GREEN, (0.44, 0.46, 0.50))
    for k in range(6):
        box(-19.0 + k * 6.5, 40.0, 2.6, 6.0, 2.4, [(0.20, 0.45, 0.25), (0.15, 0.30, 0.60), (0.50, 0.35, 0.20), (0.55, 0.55, 0.55)][k % 4])


def incinerator():
    ground(YARD)
    model("shed", -6.0, 14.0, 28.0, 22.0, 20.0, SHED_METAL, (0.44, 0.46, 0.50))
    box(-6.0, 5.0, 20.0, 9.0, 8.0, CONCRETE)
    cylinder(15.0, 30.0, 2.0, 55.0, (0.80, 0.80, 0.78))
    for k in range(2):
        box(13.0 + k * 5.0, 6.0, 2.6, 8.0, 3.4, (0.22, 0.42, 0.28))
    fence()


def police():
    ground()
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)
    model("classical3", -7.0, 4.0, 30.0, 15.0, 17.4, BLONDE_SANDSTONE, POLICE_ROOF, r=0.05)
    box(-7.0, 3.6, 9.0, 0.3, 0.8, POLICE_BLUE, 3.3)
    gabled(-12.0, 19.0, 18.0, 12.0, 7.0, 0.0, BLONDE_SANDSTONE)
    box(-12.0, 18.85, 18.3, 12.3, 0.8, POLICE_BLUE, 5.6)
    flag(10.0, 1.5, 0.0, 9.0)
    slab(16.0, 3.0, 16.0, 45.0, CAR_PARK)
    for k in range(4):
        car(12.5 + (k % 2) * 7.0, 6.0 + (k // 2) * 8.0, (0.95, 0.95, 0.95))
    hedge(-7.0, 21.0, 30.0, 0.8, 1.2)


def fire():
    ground()
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)
    slab(-5.0, 3.0, 34.0, 5.0, CONCRETE)
    model("fire_station", -5.0, 8.0, 34.0, 18.0, None, RED_SANDSTONE, FIRE_RED)
    model("fire_tower", 19.0, 12.0, 6.0, 6.0, None, RED_SANDSTONE)
    slab(0.0, 27.0, 49.0, 22.0, YARD)
    box(-12.0, 30.0, 2.6, 8.5, 3.2, FIRE_RED)
    box(-6.0, 30.0, 2.6, 8.5, 3.2, FIRE_RED)


def school():
    ground()
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)
    model("school", -4.0, 4.0, 38.0, 13.0, None, RED_SANDSTONE)
    slab(20.0, 3.0, 8.0, 15.0, CAR_PARK)
    slab(0.0, 19.0, 46.0, 29.0, LAWN)
    for b in (21.0, 46.0):
        slab(0.0, b, 38.0, 0.15, (0.92, 0.92, 0.88), 0.03)
    slab(0.0, 21.0, 0.15, 25.0, (0.92, 0.92, 0.88), 0.03)
    for k in range(4):
        tree(-21.5 + k * 14.3, 47.0, 9.0)


def hospital():
    ground()
    slab(18.5, 3.0, 12.0, 45.0, CAR_PARK)
    model("hospital", -6.0, 13.0, 34.0, 22.0, None, MODERN_WHITE, CROSS_RED)
    box(-6.0, 4.0, 16.0, 9.0, 5.0, (0.10, 0.17, 0.24), rough=0.08)
    box(-6.0, 4.0 - 0.6, 18.0, 0.6, 0.5, TRIM, 5.0)
    box(-6.0, 17.0, 14.0, 14.0, 0.3, CHARCOAL, 19.9)
    for along, w, d in ((-8.5, 1.0, 6.0), (-3.5, 1.0, 6.0), (-6.0, 4.0, 1.0)):
        box(along, 24.0 - d / 2, w, d, 0.05, WHITE_RENDER, 20.2)
    for along in (15.5, 21.0):
        box(along, 5.0, 2.3, 6.0, 2.8, AMBULANCE_YELLOW)


def police_office():
    ground()
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)
    model("classical2", -8.0, 4.0, 18.0, 11.0, 13.1, BLONDE_SANDSTONE, (0.17, 0.24, 0.40))
    box(-8.0, 3.85, 2.4, 0.25, 3.0, tuple(c * 0.65 for c in POLICE_BLUE))
    box(-8.0, 3.85, 7.0, 0.25, 0.7, POLICE_BLUE, 3.2)
    box(-3.0, 2.6, 0.16, 0.16, 3.0, CHARCOAL)
    box(-3.0, 2.4, 0.5, 0.5, 0.6, POLICE_BLUE, 3.0)
    slab(14.0, 3.0, 14.0, 20.0, CAR_PARK)
    car(11.0, 6.0, (0.95, 0.95, 0.95))
    car(16.0, 6.0, CAR_PAINT[3])
    hedge(-8.0, 17.0, 32.0, 0.8, 1.2)
    for k in range(3):
        tree(-19.0 + k * 16.0, 40.0, 8.5)


def fire_small():
    ground()
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)
    slab(-6.0, 3.0, 20.0, 5.0, CONCRETE)
    gabled(-6.0, 8.0, 20.0, 14.0, 6.6, 2.2, RED_SANDSTONE, windows=False)
    for k in range(2):
        box(-10.6 + k * 9.2, 7.85, 7.0, 0.25, 4.8, FIRE_RED)
    gabled(10.0, 10.0, 8.0, 9.0, 3.6, 1.6, RED_SANDSTONE)
    slab(0.0, 23.0, 49.0, 26.0, YARD)
    box(-10.5, 24.0, 2.6, 8.5, 3.2, FIRE_RED)
    box(18.0, 6.0, 1.6, 1.6, 9.0, RED_SANDSTONE)


def clinic():
    ground()
    slab(0.0, 0.0, 49.0, 3.0, PAVEMENT)
    box(-7.0, 7.0, 28.0, 14.0, 7.0, MODERN_WHITE)
    for k in range(7):
        box(-18.5 + k * 3.6, 6.9, 2.2, 0.15, 1.5, (0.10, 0.17, 0.24), 1.2, rough=0.08)
        box(-18.5 + k * 3.6, 6.9, 2.2, 0.15, 1.5, (0.10, 0.17, 0.24), 4.4, rough=0.08)
    box(2.0, 6.8, 0.9, 0.25, 2.7, (0.10, 0.55, 0.30), 3.6)
    box(2.0, 6.8, 2.7, 0.25, 0.9, (0.10, 0.55, 0.30), 4.5)
    box(-16.0, 4.0, 8.0, 3.2, 3.6, (0.10, 0.17, 0.24), rough=0.08)
    box(-16.0, 3.7, 9.0, 3.8, 0.4, TRIM, 3.6)
    slab(16.0, 3.0, 14.0, 22.0, CAR_PARK)
    for k in range(3):
        car(11.5 + k * 4.0, 6.0, CAR_PAINT[k])
    box(16.0, 16.0, 2.3, 6.0, 2.8, AMBULANCE_YELLOW)
    hedge(-7.0, 23.0, 30.0, 0.8, 1.2)
    for k in range(3):
        tree(-19.0 + k * 16.0, 40.0, 8.5)


def golf():
    ground((0.30, 0.48, 0.20))
    model("clubhouse", -14.0, 2.0, 18.0, 11.0, None, MODERN_WHITE, TIMBER, r=0.4)
    slab(2.0, 1.0, 12.0, 9.0, CAR_PARK)
    car(-1.0, 2.0, CAR_PAINT[1])
    car(4.0, 2.0, CAR_PAINT[2])
    slab(4.0, 18.0, 13.0, 11.0, GREEN_SPEC)
    slab(-6.0, 15.0, 5.0, 3.5, BUNKER_SAND)
    slab(13.0, 27.0, 4.5, 3.0, BUNKER_SAND)
    slab(-2.0, 43.0, 6.0, 4.0, GREEN_SPEC)
    box(6.0, 22.0, 0.08, 0.08, 2.4, (0.95, 0.95, 0.95))
    box(6.45, 22.0, 0.9, 0.05, 0.6, (0.85, 0.12, 0.10), 1.8)
    tree(-20, 10, 10, (0.10, 0.22, 0.13), "conifer")
    tree(20, 38, 9)
    tree(-18, 36, 11, (0.10, 0.22, 0.13), "conifer")


def dome(along, back, z, radius, colour=COPPER_GREEN):
    """A copper dome on a drum with a lantern, stepped as the game draws it."""
    cylinder(along, back, radius, radius * 0.7, tuple(c * 0.75 for c in colour), z)
    up = z + radius * 0.7
    for k in range(3):
        r = radius * (0.95 - k * 0.27)
        h = radius * (0.38 - k * 0.06)
        cylinder(along, back, r, h, colour, up)
        up += h
    cylinder(along, back, radius * 0.16, radius * 0.5, WHITE_RENDER, up)


def flag(along, back, z, tall):
    cylinder(along, back, 0.12, tall, WHITE_RENDER, z)
    box(along + 1.1, back, 2.2, 0.06, 1.4, SALTIRE_BLUE, z + tall - 1.4)


def library():
    ground()
    slab(0.0, 0.0, 49.0, 9.0, PAVEMENT)
    model("classical2", 0.0, 9.0, 26.0, 16.0, 14.0, CREAM_STONE, r=0.6)
    for k in range(4):
        box(-5.0 + k * 3.33, 6.0, 0.9, 0.9, 7.5, CREAM_STONE)
    box(0.0, 5.5, 12.0, 4.0, 0.9, CREAM_STONE, 7.5)
    dome(0.0, 17.0, 13.1, 4.0)
    for (a, b) in ((-20, 12), (20, 12), (-20, 26), (20, 26)):
        tree(a, b, 9.0)


def museum():
    ground()
    slab(0.0, 0.0, 49.0, 10.0, PAVEMENT)
    model("classical3", -5.0, 10.0, 34.0, 20.0, 17.4, HONEY_STONE, r=0.2)
    for k in range(6):
        box(-13.0 + k * 3.2, 7.0, 0.9, 0.9, 10.5, (0.92, 0.82, 0.62))
    box(-5.0, 6.5, 18.0, 4.0, 0.9, (0.92, 0.82, 0.62), 10.5)
    dome(-5.0, 20.0, 16.5, 5.5)
    model("museum_wing", 18.0, 14.0, 12.0, 16.0, None, HONEY_STONE)


def stadium():
    ground((0.45, 0.45, 0.43))
    slab(0.0, 14.0, 32.0, 22.0, LAWN)
    slab(0.0, 24.9, 0.15, 22.0, (0.92, 0.92, 0.88), 0.03)
    for back in (7.0, 37.0):
        model("stand", 0.0, back, 42.0, 6.0, None, CONCRETE, TEAM_BLUE, turn=2 if back < 20 else 0)
    for along in (-20.0, 20.0):
        model("stand", along, 14.0, 22.0, 4.0, 6.0, CONCRETE, TEAM_BLUE, turn=-1 if along < 0 else 1)
    for (a, b) in ((-22, 5), (22, 5), (-22, 44), (22, 44)):
        cylinder(a, b, 0.5, 30.0, CHARCOAL)
        box(a, b, 3.5, 0.6, 1.6, (1.0, 0.98, 0.9), 29.0)


def marina():
    ground(sea=True)
    model("clubhouse", -8.0, 5.0, 18.0, 11.0, None, MODERN_WHITE, TIMBER, r=0.5)
    slab(10.0, 3.0, 22.0, 14.0, CAR_PARK)
    slab(0.0, 49.0, 2.4, 30.0, (0.55, 0.50, 0.42), -0.3)
    for k in range(4):
        back = 52.0 + k * 7.0
        for s in (-1, 1):
            box(s * 5.0, back, 8.0, 1.2, 0.5, (0.55, 0.50, 0.42), -0.4)
            box(s * 5.5, back + 2.0, 2.6, 8.0, 1.3, HULL_WHITE, -0.5)
            box(s * 5.5, back + 2.0, 0.15, 0.15, 11.0, (0.95, 0.95, 0.95), 0.8)


def town_hall():
    ground()
    slab(0.0, 0.0, 49.0, 12.0, PAVEMENT)
    model("classical3", 0.0, 12.0, 36.0, 18.0, 17.4, BLONDE_SANDSTONE, r=0.9)
    for k in range(4):
        box(-5.0 + k * 3.33, 9.0, 0.9, 0.9, 11.0, (0.9, 0.82, 0.66))
    box(0.0, 8.5, 12.0, 4.0, 0.9, (0.9, 0.82, 0.66), 11.0)
    gabled(0.0, 16.0, 7.0, 7.0, 32.0, 5.0, BLONDE_SANDSTONE, roof=COPPER_GREEN)
    box(0.0, 15.8, 2.6, 0.2, 2.6, (0.95, 0.94, 0.9), 26.0)
    flag(0.0, 19.5, 37.0, 6.0)
    for along in (-18.0, 18.0):
        tree(along, 5.0, 8.0)


def bus_depot():
    ground(CAR_PARK)
    model("shed", 0.0, 24.0, 44.0, 22.0, 9.6, GREY_RENDER, (0.44, 0.46, 0.50))
    for k in range(5):
        box(-17.5 + k * 7.0, 4.0, 2.6, 12.0, 3.4, BUS_RED if k % 3 else (0.15, 0.45, 0.30))


def station():
    ground()
    model("classical2", 0.0, 3.0, 26.0, 11.0, 14.0, RED_SANDSTONE, r=0.33)
    slab(0.0, 15.0, 49.0, 4.0, PAVEMENT, 0.6)
    box(0.0, 15.0, 42.0, 5.0, 0.3, TRIM, 4.2)
    slab(0.0, 20.0, 49.0, 10.0, (0.30, 0.29, 0.28))
    for back in (22.0, 23.5, 26.0, 27.5):
        slab(0.0, back, 49.0, 0.12, (0.55, 0.55, 0.56), 0.1)
    box(-2.0, 21.6, 44.0, 3.0, 3.8, TRAIN_RED, 0.3)


def harbour():
    ground(CONCRETE, sea=True)
    model("shed", -10.0, 4.0, 26.0, 16.0, 12.0, SHED_METAL, (0.44, 0.46, 0.50))
    for k in range(8):
        box(6.0 + (k % 4) * 4.0, 8.0 + (k // 4) * 7.0, 2.5, 6.1, 2.6 * (1 + k % 2), CONTAINERS[k % 4])
    for along in (-12.0, 12.0):
        box(along, 46.0, 1.6, 1.6, 30.0, CRANE_YELLOW)
        box(along, 46.0, 1.4, 28.0, 1.4, CRANE_YELLOW, 28.0)
    box(0.0, 57.0, 44.0, 10.0, 6.5, SHIP_HULL, -2.0)
    box(-16.0, 57.0, 8.0, 9.0, 8.0, HULL_WHITE, 4.5)


def airport():
    ground((0.33, 0.47, 0.22), road=False)
    slab(0.0, 36.0, 50.0, 11.0, (0.20, 0.20, 0.21))                 # runway
    for k in range(4):
        slab(-18.0 + k * 12.0, 41.0, 6.0, 0.5, (0.92, 0.92, 0.88), 0.03)
    slab(0.0, 12.0, 50.0, 22.0, CONCRETE)                           # apron
    box(-8.0, 1.0, 30.0, 9.0, 5.0, (0.10, 0.17, 0.24), rough=0.08)  # terminal
    box(-8.0, 0.4, 31.0, 10.5, 0.5, MODERN_WHITE, 5.0)
    cylinder(17.0, 5.0, 1.5, 13.0, CONCRETE)                        # tower
    cylinder(17.0, 5.0, 2.8, 2.2, (0.10, 0.17, 0.22), 13.0)
    cylinder(17.0, 5.0, 3.1, 0.4, MODERN_WHITE, 15.2)
    for along, tail in ((-12.0, (0.10, 0.25, 0.55)), (6.0, (0.75, 0.10, 0.10))):
        box(along, 14.0, 1.8, 15.0, 1.8, (0.94, 0.94, 0.93), 1.0)
        box(along, 19.5, 15.0, 2.6, 0.3, (0.80, 0.81, 0.82), 1.3)
        box(along, 27.0, 5.5, 1.5, 0.25, (0.94, 0.94, 0.93), 2.2)
        box(along, 26.6, 0.3, 2.3, 2.8, tail, 2.8)


def _landmark(name, wall, second, back, w, d, kind="plain", colour=PAVEMENT, sea=False):
    ground(colour if kind == "plain" else "grass", sea=sea)
    model(name, 0.0, back, w, d, None, wall, second)


def big_ben(): _landmark("big_ben", (0.74, 0.62, 0.42), (0.20, 0.22, 0.25), 16.0, 36.0, 16.0)
def colosseum(): _landmark("colosseum", (0.80, 0.72, 0.58), (0.78, 0.68, 0.48), 6.0, 46.0, 38.0)
def great_pyramid(): _landmark("great_pyramid", (0.82, 0.72, 0.50), (0.78, 0.68, 0.48), 2.0, 46.0, 46.0, colour=(0.74, 0.66, 0.48))
def liberty(): _landmark("liberty", (0.70, 0.66, 0.58), (0.42, 0.68, 0.60), 8.0, 34.0, 34.0, kind="grass")
def taj_mahal(): _landmark("taj_mahal", (0.95, 0.94, 0.91), (0.95, 0.94, 0.91), 2.0, 46.0, 46.0, kind="grass")
def opera_house(): _landmark("opera_house", (0.70, 0.56, 0.48), (0.95, 0.94, 0.91), 6.0, 46.0, 38.0)
def eiffel(): _landmark("eiffel", (0.44, 0.35, 0.27), (0.30, 0.25, 0.20), 3.0, 44.0, 44.0, kind="grass")
def empire_state(): _landmark("empire_state", (0.74, 0.72, 0.67), (0.30, 0.32, 0.35), 10.0, 40.0, 28.0)


LADIES = [((0.84, 0.78, 0.90), (0.42, 0.22, 0.40)), ((0.95, 0.86, 0.62), (0.30, 0.42, 0.55)),
          ((0.70, 0.84, 0.80), (0.55, 0.22, 0.20)), ((0.96, 0.80, 0.78), (0.25, 0.35, 0.30)),
          ((0.74, 0.82, 0.92), (0.62, 0.40, 0.18)), ((0.92, 0.92, 0.86), (0.30, 0.40, 0.58))]   # world3d PAINTED_LADIES


def painted_ladies():
    ground()
    for k, (wall, trim) in enumerate(LADIES):
        model("painted_lady", -19.0 + k * 7.6, 3.0, 7.6, 14.0, None, wall, trim, r=0.15 * k)
    for along, back, h in ((-15, 30, 10), (-3, 36, 12), (9, 28, 9), (18, 40, 11)):
        tree(along, back, h)
    palm(-20.0, 42.0, 12.0)


def coit_tower(): _landmark("coit_tower", (0.90, 0.88, 0.82), (0.60, 0.58, 0.54), 8.0, 34.0, 34.0, kind="grass")
def ferry_building(): _landmark("ferry_building", (0.86, 0.84, 0.78), (0.38, 0.42, 0.44), 12.0, 46.0, 20.0, sea=True)
def fine_arts(): _landmark("fine_arts", (0.84, 0.70, 0.54), (0.72, 0.42, 0.30), 2.0, 46.0, 46.0, kind="grass")
def transamerica(): _landmark("transamerica", (0.92, 0.91, 0.88), (0.60, 0.60, 0.60), 5.0, 40.0, 40.0)
def salesforce_tower(): _landmark("salesforce_tower", (0.74, 0.80, 0.86), (0.92, 0.92, 0.90), 5.0, 40.0, 40.0)


GOLDEN_GATE_RED = (0.75, 0.22, 0.13)


def golden_gate():
    """A stretch of the Golden Gate over the Bay: the red deck, a tower each side and the
    main cables sagging between them, with hangers (as the game draws it)."""
    w = mb.Builder()
    w.box(-25, 25, -25, 25, -4.0, -0.6, "stone")
    _mesh_object("sea", w, [material("plain", (0.04, 0.12, 0.18), 0.05, 0.2)] * len(mb.MATERIALS))
    back, d = 20.0, 7.0
    box(0.0, back, 56.0, d, 1.6, GOLDEN_GATE_RED, z0=7.0)
    box(0.0, back + 1.0, 56.0, d - 2.0, 0.12, (0.16, 0.16, 0.17), z0=8.6)
    top = 46.0
    for a in (-16.0, 16.0):
        for leg_back in (back - 1.6, back + d + 0.1):
            box(a, leg_back, 2.6, 1.5, top + 4.0, GOLDEN_GATE_RED, z0=-1.0)
        for k in range(4):
            box(a, back - 1.6, 1.8, d + 3.2, 1.6, GOLDEN_GATE_RED, z0=20.0 + k * 8.0)
    # The main cables (as beads), down to the ends and sagging between the towers.
    for cable_back in (back - 0.9, back + d + 0.8):
        x = -28.0
        while x <= 28.0:
            if x < -16.0:
                z = 9.0 + (top - 9.0) * (x + 28.0) / 12.0
            elif x > 16.0:
                z = 9.0 + (top - 9.0) * (28.0 - x) / 12.0
            else:
                f = x / 16.0
                z = 11.0 + (top - 11.0) * f * f
            box(x, cable_back, 0.7, 0.7, 0.7, GOLDEN_GATE_RED, z0=z)
            if abs(round(x / 3.0) * 3.0 - x) < 0.2 and z > 11.0:
                box(x, cable_back + 0.25, 0.18, 0.18, z - 8.6, GOLDEN_GATE_RED, z0=8.6)
            x += 0.5


def alcatraz():
    """Alcatraz as the game draws it: a stepped rock in the Bay with scrubby green on
    its ledges, the pale cell house, the lighthouse and a water tower."""
    w = mb.Builder()
    w.box(-25, 25, -25, 25, -4.0, -0.6, "stone")
    _mesh_object("sea", w, [material("plain", (0.04, 0.12, 0.18), 0.05, 0.2)] * len(mb.MATERIALS))
    for k, (rw, rd, z0, rh, col) in enumerate([(44.0, 26.0, -1.0, 4.0, (0.42, 0.38, 0.33)),
                                               (36.0, 20.0, 3.0, 2.6, (0.50, 0.46, 0.40)),
                                               (29.0, 15.0, 5.6, 2.0, (0.46, 0.43, 0.36))]):
        box((k - 1) * 1.5, 25.0 - rd / 2 - 1.0 + (1 - k) * 1.2, rw, rd, rh, col, z0=z0)
        box((k - 1) * 1.5, 25.0 - rd / 2 - 1.0 + (1 - k) * 1.2, rw - 3.0, rd - 3.0, 0.3, (0.30, 0.40, 0.22), z0=z0 + rh)
    top = 7.9
    gabled(1.0, 19.0, 24.0, 8.0, 6.0, 0.0, (0.86, 0.84, 0.78))
    for o in bpy.context.scene.collection.objects[-2:]:
        o.location.z += top
    cylinder(-13.0, 22.0, 1.1, 14.0, (0.92, 0.92, 0.90), z0=top)
    cylinder(-13.0, 22.0, 1.5, 1.6, (0.20, 0.22, 0.24), z0=top + 14.0)
    cylinder(15.0, 26.0, 2.6, 4.0, (0.70, 0.68, 0.62), z0=top + 7.0)
    for dx, dy in ((-1.5, -1.5), (1.5, -1.5), (-1.5, 1.5), (1.5, 1.5)):
        box(15.0 + dx, 26.0 + dy, 0.4, 0.4, 7.5, (0.62, 0.60, 0.56), z0=top - 0.5)


def _district(colour, tall):
    ground()
    slab(0.0, 0.0, 50.0, 50.0, colour, 0.0)
    if tall:
        for f in range(20):
            model("glass_floor", -10.0, 6.0, 16.0, 14.0, 3.5, GLASS_BLUE, (0.15, 0.25, 0.34), z0=f * 3.5)
        model("crown_plant", -10.0, 6.0, 16.0, 14.0, None, GLASS_BLUE, (0.15, 0.25, 0.34), z0=70.0)
        model("classical6_shops", 12.0, 4.0, 21.0, 13.0, 27.6, HONEY_STONE)
    else:
        model("tenement4", -12.0, 3.0, 22.0, 13.0, 17.3, STUCCO_PEACH)
        model("ca_villa", 12.0, 6.0, 7.4, 8.0, 9.2, STUCCO_WHITE, CLAY_TILE)


def cbd():
    _district((0.45, 0.25, 0.70), True)


def conservation():
    _district((0.70, 0.45, 0.20), False)


def college():
    # A Mission revival college with a newer glass wing.
    ground()
    slab(0.0, 0.0, 49.0, 4.0, PAVEMENT)
    model("ca_college", -9.0, 4.0, 26.0, 14.0, None, STUCCO_WHITE, CLAY_TILE)
    modern_block(14.0, 6.0, 16.0, 18.0, 3, (0.55, 0.66, 0.74), glassy=True)
    slab(0.0, 26.0, 46.0, 20.0, LAWN)
    for k in range(3):
        tree(-20.0 + k * 13.0, 44.0, 9.0)


def university():
    # A Stanford-style quad with palms on the lawn.
    ground()
    slab(0.0, 0.0, 50.0, 50.0, LAWN)
    model("ca_quad", 4.0, 3.0, 40.0, 34.0, None, HONEY_STONE, CLAY_TILE)
    for (a, b) in ((-20.0, 40.0), (8.0, 44.0)):
        palm(a, b, 12.0)


def research_park():
    # A low lab with sun fins and solar panels, on a lawn with trees.
    ground()
    slab(0.0, 0.0, 50.0, 50.0, LAWN)
    model("ca_lab", -4.0, 6.0, 30.0, 22.0, None, MODERN_WHITE, TIMBER)
    for k in range(2):
        tree(16.0, 8.0 + k * 16.0, 9.0)


def tech_zone():
    # A glass office campus and a big shed (a data centre or works) on the zone's colour.
    ground()
    slab(0.0, 0.0, 50.0, 50.0, (0.16, 0.62, 0.64), 0.0)
    modern_block(-12.5, 3.0, 23.0, 18.0, 4, (0.30, 0.36, 0.44), glassy=True)
    model("shed", 12.5, 4.0, 21.0, 24.0, 10.2, SHED_METAL, (0.44, 0.46, 0.50))
    for along in (-23.4, -2.0):
        tree(along, 26.0, 7.0)


def normal():
    ground()
    model("terrace", -12.0, 4.0, 15.0, 8.5, 9.4, STUCCO_CREAM)
    model("ca_mainstreet2", 12.0, 3.0, 15.5, 13.0, 10.2, STUCCO_PEACH, CLAY_TILE)


# Big buildings (Dec 2026): a square of plots each in the game, shown here in the
# one 50 m frame at a smaller scale (world3d _plan_mall, _plan_arena,
# _plan_convention_centre, _plan_arcology).
MALL_STONE = (0.86, 0.82, 0.74)
ARENA_GLASS = (0.30, 0.40, 0.48)
ROOF_METAL = (0.62, 0.64, 0.66)


def shopping_mall():
    ground(PAVEMENT)
    slab(0.0, 0.5, 48.0, 13.0, CAR_PARK)
    for k in range(8):
        car(-20 + k * 5.6, 3.0, CAR_PAINT[k % 5])
    box(0.0, 16.0, 28.0, 16.0, 4.0, MALL_STONE)
    box(0.0, 20.0, 22.0, 5.0, 1.4, ARENA_GLASS, 4.0, rough=0.2)
    box(0.0, 14.0, 7.0, 3.0, 4.8, GLASS_FRAME, rough=0.2)
    for side, colour in ((-1, (0.72, 0.36, 0.30)), (1, (0.30, 0.42, 0.56))):
        box(side * 18.5, 13.0, 11.0, 22.0, 5.0, colour)
        box(side * 18.5, 12.6, 8.0, 0.4, 1.3, TRIM, 3.0)
    box(-22.0, 0.5, 0.5, 0.5, 7.0, CHARCOAL)
    box(-22.0, 0.5, 2.6, 0.4, 2.0, (0.72, 0.36, 0.30), 5.0)
    for along in (-12.0, 12.0):
        palm(along, 13.5, 9.0)


def arena():
    ground(PAVEMENT)
    cylinder(0.0, 24.0, 19.0, 4.0, ARENA_GLASS)
    cylinder(0.0, 24.0, 21.0, 6.0, (0.86, 0.86, 0.84), 4.0)
    cylinder(0.0, 24.0, 20.0, 0.6, (0.21, 0.28, 0.34), 10.0)
    cylinder(0.0, 24.0, 18.0, 1.8, ROOF_METAL, 10.6, 0.75)
    cylinder(0.0, 24.0, 12.0, 1.2, (0.70, 0.72, 0.74), 12.4, 0.6)
    for along in (-22.0, 22.0):
        palm(along, 3.0, 9.0)


def convention_centre():
    ground(PAVEMENT)
    box(0.0, 18.0, 46.0, 28.0, 8.0, (0.90, 0.90, 0.88))
    for k in range(4):
        box(0.0, 18.0 + k * 7.0, 47.0, 6.5, 1.4 + k * 0.8, (0.94, 0.94, 0.92), 8.0)
    box(0.0, 8.0, 34.0, 9.0, 10.0, GLASS_FRAME, rough=0.2)
    box(0.0, 6.0, 38.0, 13.0, 0.6, (0.90, 0.90, 0.88), 10.0)
    flags = ((0.80, 0.18, 0.16), (0.16, 0.34, 0.66), (0.95, 0.80, 0.25), (0.20, 0.55, 0.35))
    for k in range(6):
        box(-15 + k * 6, 2.0, 0.15, 0.15, 6.0, CHARCOAL)
        box(-14.5 + k * 6, 2.0, 1.0, 0.06, 1.5, flags[k % 4], 4.4)


def arcology():
    ground(PAVEMENT)
    z = 0.0
    for k, (size, h) in enumerate(((46.0, 7.0), (36.0, 7.5), (27.0, 8.0), (19.0, 8.5))):
        box(0.0, 25.0 - size / 2, size, size, h, (0.74, 0.74, 0.72) if k % 2 == 0 else (0.80, 0.78, 0.72), z, kind="stone")
        z += h
        box(0.0, 25.0 - size / 2 + 0.5, size - 1.0, size - 1.0, 0.5, (0.22, 0.40, 0.18), z)
    box(0.0, 19.0, 12.0, 12.0, 26.0, OFFICE_GLASS, z, rough=0.15)
    box(0.0, 20.5, 9.0, 9.0, 12.0, OFFICE_GLASS, z + 26.0, rough=0.15)
    cylinder(0.0, 25.0, 0.4, 14.0, (0.80, 0.80, 0.80), z + 38.0, 0.3)


ITEMS = {
    "homes_0": homes_0, "homes_1": homes_1, "homes_2": homes_2, "shops_0": shops_0, "shops_1": shops_1,
    "shops_2": shops_2, "offices_0": offices_0, "offices_1": offices_1, "offices_2": offices_2, "industry": industry, "road": road, "avenue": avenue, "motorway": motorway, "grid": grid, "bulldoze": bulldoze, "reclaim": reclaim, "park": park,
    "woodland": woodland,
    "coal": coal, "gas": gas, "nuclear": nuclear, "wind": wind, "solar": solar, "power_line": power_line,
    "water_pump": water_pump, "water_tower": water_tower, "landfill": landfill, "recycling": recycling, "incinerator": incinerator,
    "police": police, "police_office": police_office, "fire_small": fire_small, "clinic": clinic, "fire": fire, "school": school, "hospital": hospital, "golf": golf, "library": library,
    "museum": museum, "stadium": stadium, "marina": marina, "town_hall": town_hall, "bus_depot": bus_depot,
    "station": station, "harbour": harbour, "airport": airport,
    "big_ben": big_ben, "colosseum": colosseum, "great_pyramid": great_pyramid, "liberty": liberty,
    "taj_mahal": taj_mahal, "opera_house": opera_house, "eiffel": eiffel, "empire_state": empire_state, "painted_ladies": painted_ladies, "coit_tower": coit_tower,
    "ferry_building": ferry_building, "fine_arts": fine_arts, "transamerica": transamerica,
    "salesforce_tower": salesforce_tower, "golden_gate": golden_gate, "alcatraz": alcatraz, "cbd": cbd, "tech_zone": tech_zone, "college": college, "university": university, "research_park": research_park, "conservation": conservation, "normal": normal,
    "shopping_mall": shopping_mall, "arena": arena, "convention_centre": convention_centre, "arcology": arcology,
}
TALL = {"coal": 1.9, "incinerator": 1.7, "gas": 1.5, "nuclear": 1.45, "wind": 1.9, "cbd": 1.9, "power_line": 1.2, "harbour": 1.35,
        "marina": 1.2, "water_tower": 1.35, "stadium": 1.15, "town_hall": 1.25, "homes_2": 1.15,
        "hospital": 1.1, "shops_2": 1.15, "offices_1": 1.1, "offices_2": 1.6,
        "big_ben": 2.3, "liberty": 2.1, "eiffel": 2.9, "empire_state": 4.0, "taj_mahal": 1.2,
        "coit_tower": 2.0, "ferry_building": 2.0, "fine_arts": 1.3, "transamerica": 4.6, "salesforce_tower": 5.4, "golden_gate": 1.7, "alcatraz": 1.2,
        "arcology": 2.2}


# ------------------------------------------------------------------ render

def setup_scene():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 32
    scene.render.resolution_x = 256
    scene.render.resolution_y = 256
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.62, 0.72, 0.86, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    scene.world = world
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 4.2
    sun.angle = math.radians(3)
    sun_obj = bpy.data.objects.new("sun", sun)
    sun_obj.rotation_euler = (math.radians(42), math.radians(8), math.radians(-30))
    scene.collection.objects.link(sun_obj)
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam_obj = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    return scene, cam, cam_obj


def clear_items(keep):
    for obj in list(bpy.context.scene.collection.objects):
        if obj.name not in keep:
            bpy.data.objects.remove(obj, do_unlink=True)


def main():
    out_dir, tex_dir = sys.argv[1], sys.argv[2]
    only = set(filter(None, (sys.argv[3] if len(sys.argv) > 3 else "").split(",")))   # e.g. fire,school
    os.makedirs(out_dir, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _load_textures(tex_dir)
    scene, cam, cam_obj = setup_scene()
    keep = {"sun", "cam"}
    import mathutils
    for name, make in ITEMS.items():
        if only and name not in only:
            continue
        clear_items(keep)
        make()
        tall = TALL.get(name, 1.0)
        target = mathutils.Vector((0.0, 6.0, 3.0 + (tall - 1.0) * 22.0))
        yaw, pitch = math.radians(38), math.radians(32)
        direction = mathutils.Vector((math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch)))
        cam_obj.location = target + direction * 150.0
        cam_obj.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
        cam.ortho_scale = 60.0 * tall
        scene.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
        print("rendered", name)


if __name__ == "__main__":
    main()
