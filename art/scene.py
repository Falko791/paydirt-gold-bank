"""Builds the wash-up room in Blender and renders it in layers for the Gold Bank's animation.

    blender --background --python art/scene.py -- <output folder> [layer ...] [--fast]

All layers share one camera, so they fit on top of each other: 100 pixels of the window are one metre here.
The sand and the gold are not in the pictures, src/Scene.cs moves them; marks.json tells it where things are.
"""
import bpy, json, math, os, random, sys
from mathutils import Vector, Matrix
from bpy_extras.object_utils import world_to_camera_view

argv = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(argv[0]); FAST = "--fast" in argv
ONLY = [a for a in argv[1:] if not a.startswith("--")]
os.makedirs(OUT, exist_ok=True)
W, H = 1000, 680                    # the window's canvas
random.seed(5)

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 24 if FAST else 160
sc.cycles.use_denoising = True
sc.cycles.film_transparent_glass = True
sc.render.film_transparent = True
sc.view_settings.view_transform = "Standard"
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"


# ---------------------------------------------------------------- materials
def hexc(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c) + (1,)


def material(name, col, rough=0.55, metal=0.0, wear=0.0, bump=0.0, scale=6.0, dark=None, coat=0.0, soft=0.05):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; p = nt.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = hexc(col); p.inputs["Roughness"].default_value = rough; p.inputs["Metallic"].default_value = metal
    p.inputs["Coat Weight"].default_value = coat; p.inputs["Coat Roughness"].default_value = 0.08
    if wear or bump:
        co = nt.nodes.new("ShaderNodeTexCoord"); nz = nt.nodes.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = scale; nz.inputs["Detail"].default_value = 8; nz.inputs["Roughness"].default_value = 0.65
        nt.links.new(co.outputs["Object"], nz.inputs["Vector"])
        if wear:
            r = nt.nodes.new("ShaderNodeValToRGB"); r.color_ramp.elements[0].position = 0.24 + wear * 0.3; r.color_ramp.elements[1].position = 0.24 + wear * 0.3 + soft
            r.color_ramp.elements[0].color = hexc(dark or "#3A2414"); r.color_ramp.elements[1].color = hexc(col)
            nt.links.new(nz.outputs["Fac"], r.inputs["Fac"]); nt.links.new(r.outputs["Color"], p.inputs["Base Color"])
        if bump:
            b = nt.nodes.new("ShaderNodeBump"); b.inputs["Strength"].default_value = bump; b.inputs["Distance"].default_value = 0.03
            nt.links.new(nz.outputs["Fac"], b.inputs["Height"]); nt.links.new(b.outputs["Normal"], p.inputs["Normal"])
    return m


M = dict(
    yellow=material("yellow", "#F2B90F", 0.42, wear=0.34, dark="#8C5A14", scale=6),
    steel=material("steel", "#93A0A8", 0.34, 0.3, wear=0.3, dark="#6A6258", scale=6),
    dark=material("dark", "#4A4643", 0.45, 0.2, wear=0.3, dark="#2B2420", scale=6),
    blue=material("blue", "#2F6FA6", 0.4, wear=0.32, dark="#1D4468", scale=6),
    red=material("red", "#C23B22", 0.4, wear=0.25, dark="#7C2415", scale=5),
    deck=material("deck", "#1F7F80", 0.16, wear=0.75, dark="#17686B", scale=1.6, coat=1.0, soft=0.3),
    riffle=material("riffle", "#F0D9A0", 0.35, coat=0.6),
    wood=material("wood", "#A8713C", 0.7, wear=0.5, dark="#7A4F28", scale=4, bump=0.4, soft=0.3),
    rubber=material("rubber", "#1C1A19", 0.8),
    mat=material("mat", "#3F8F3A", 0.8, wear=0.25, dark="#33792F", scale=9, soft=0.3),
    mud=material("mud", "#7A5230", 0.4, wear=0.5, dark="#5A3A20", scale=7, bump=0.8, coat=0.7, soft=0.3),
    sand=material("sand", "#C79A5C", 0.85, wear=0.5, dark="#A87C46", scale=30, bump=0.9, soft=0.3),
    black=material("black", "#1A1614", 0.45, 0.3, wear=0.3, dark="#070606", scale=30, bump=0.9),
    gold=material("gold", "#FFC21E", 0.3, 0.75),
    label=material("label", "#F4E6CC", 0.8),
)
glass = bpy.data.materials.new("glass"); glass.use_nodes = True
g = glass.node_tree.nodes["Principled BSDF"]
g.inputs["Base Color"].default_value = (0.93, 0.98, 1, 1); g.inputs["Transmission Weight"].default_value = 1; g.inputs["Roughness"].default_value = 0.02; g.inputs["IOR"].default_value = 1.12
M["glass"] = glass
gp = M["gold"].node_tree.nodes["Principled BSDF"]; gp.inputs["Emission Color"].default_value = hexc("#F5A60A"); gp.inputs["Emission Strength"].default_value = 0.22

# ---------------------------------------------------------------- building blocks; every object goes into a layer
layers = {}


def put(ob, layer, mat):
    c = layers.get(layer)
    if c is None:
        c = layers[layer] = bpy.data.collections.new(layer); sc.collection.children.link(c)
    c.objects.link(ob)
    if mat == "riffle": ob.name = "fine"
    if mat: ob.data.materials.append(M[mat])
    return ob


def mesh(name, verts, faces, layer, mat, at=None, smooth=False):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in verts], [], faces); me.update()
    ob = bpy.data.objects.new(name, me)
    if at is not None: ob.matrix_world = at
    if smooth:
        for p in me.polygons: p.use_smooth = True
    return put(ob, layer, mat)


def bevel(ob, w=0.015, n=3):
    b = ob.modifiers.new("b", "BEVEL"); b.width = w; b.segments = n; b.limit_method = "ANGLE"
    for p in ob.data.polygons: p.use_smooth = True
    ob.modifiers.new("n", "WEIGHTED_NORMAL"); return ob


def box(c, s, layer, mat, rot=None, b=0.015):
    x, y, z = (v / 2 for v in s)
    v = [(i * x, j * y, k * z) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)]
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return bevel(mesh("box", v, f, layer, mat, Matrix.Translation(c) @ (rot or Matrix())), min(b, min(s) * 0.3))


def lathe(profile, layer, mat, at, n=48):
    v, f = [], []
    for r, z in profile:
        for i in range(n): a = 2 * math.pi * i / n; v.append((r * math.cos(a), r * math.sin(a), z))
    for k in range(len(profile) - 1):
        for i in range(n): j = (i + 1) % n; f.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    ob = mesh("lathe", v, f, layer, mat, at, True); e = ob.modifiers.new("e", "EDGE_SPLIT"); e.split_angle = math.radians(40); return ob


def rod(a, b, r, layer, mat, n=24):
    a, b = Vector(a), Vector(b); d = b - a
    return lathe([(0.0001, 0), (r, 0), (r, d.length), (0.0001, d.length)], layer, mat, Matrix.Translation(a) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4(), n)


def fine(*a): rod(*a).name = "fine"          # too small for an ink line


def bolt(p, n, layer, r=0.03): fine(p, Vector(p) + Vector(n) * 0.025, r, layer, "steel", 6)


def beam(a, b, w, h, layer, mat):
    a, b = Vector(a), Vector(b); d = b - a
    return box((a + b) / 2, (d.length, w, h), layer, mat, d.to_track_quat("X", "Z").to_matrix().to_4x4())


def trough(a, b, w, h, layer, mat, t=0.03, ends=(True, True)):
    """open channel from a to b (middle of its floor)"""
    a, b = Vector(a), Vector(b); d = b - a; m = Matrix.Translation((a + b) / 2) @ d.to_track_quat("X", "Z").to_matrix().to_4x4(); L = d.length
    def part(c, s): ob = box((0, 0, 0), s, layer, mat, None, 0.01); ob.matrix_world = m @ Matrix.Translation(c); return ob
    part((0, 0, 0), (L, w, t)); near = part((0, -w / 2, h / 2), (L, t, h + t)); part((0, w / 2, h / 2), (L, t, h + t))
    for s, on in zip((-1, 1), ends):
        if on: part((s * L / 2, 0, h / 2), (t, w + t, h + t))
    return near


# ---------------------------------------------------------------- shaker table
DL, DW, TILT = 4.3, 2.3, math.radians(5)
DECK = Matrix.Translation((0.05, 0, 1.40)) @ Matrix.Rotation(TILT, 4, "X") @ Matrix.Rotation(math.radians(-0.8), 4, "Y")
def dk(u, v, z=0.0): return DECK @ Vector(((u - 0.5) * DL, (0.5 - v) * DW, z))          # u along, v from the back to the front edge


def deckbox(c, s, mat, b=0.012): box((0, 0, 0), s, "deck", mat, None, b).matrix_world = DECK @ Matrix.Translation(c)


deckbox((0, 0, -0.05), (DL, DW, 0.10), "deck")
deckbox((0, DW / 2 + 0.03, 0.02), (DL + 0.08, 0.06, 0.24), "yellow")                     # back rail
deckbox((-DL / 2 - 0.02, 0, 0.0), (0.06, DW + 0.1, 0.20), "yellow")                      # head end
deckbox((0, -DW / 2 - 0.01, -0.07), (DL + 0.02, 0.05, 0.14), "yellow")
deckbox((DL / 2 + 0.01, 0, -0.07), (0.05, DW, 0.14), "yellow")
for i in range(17):
    v = 0.15 + i * 0.047; end = 0.95 - i * 0.037
    L = (end - 0.03) * DL
    deckbox((-DL / 2 + 0.03 * DL + L / 2, (0.5 - v) * DW, 0.012), (L, 0.022, 0.03), "riffle", 0.008)
for x in (-1.5, -0.5, 0.5, 1.5): deckbox((x, 0, -0.17), (0.10, DW - 0.2, 0.14), "steel")

# frame
for y in (-0.8, 0.8):
    box((0, y, 1.02), (4.5, 0.12, 0.04), "base", "blue"); box((0, y, 0.82), (4.5, 0.12, 0.04), "base", "blue"); box((0, y, 0.92), (4.5, 0.035, 0.2), "base", "blue")
    for x in (-1.95, -0.65, 0.65, 1.95): box((x, y, 0.92), (0.03, 0.11, 0.17), "base", "blue")
for x in (-1.95, 1.95):
    box((x, 0, 0.92), (0.12, 1.6, 0.16), "base", "blue")
    for y in (-0.8, 0.8):
        box((x, y, 0.42), (0.14, 0.14, 0.8), "base", "blue"); box((x, y, 0.03), (0.34, 0.34, 0.06), "base", "dark")
        for a in (-0.11, 0.11): bolt((x + a, y - 0.11, 0.06), (0, 0, 1), "base")
    beam((x, -0.74, 0.12), (x, 0.74, 0.78), 0.05, 0.08, "base", "blue")
beam((-1.85, -0.8, 0.14), (-0.75, -0.8, 0.8), 0.05, 0.08, "base", "blue"); beam((1.85, -0.8, 0.14), (0.75, -0.8, 0.8), 0.05, 0.08, "base", "blue")
for x in (-1.4, 1.4):
    for y in (-0.8, 0.8): rod((x, y, 1.04), (x, y, 1.30), 0.07, "base", "rubber")          # rubber buffers

# drive: motor, wheel with eccentric, rod to the deck
box((-2.62, -0.35, 0.62), (0.62, 1.05, 0.08), "base", "dark")
for y in (-0.8, 0.1): box((-2.62, y, 0.31), (0.5, 0.1, 0.6), "base", "blue")
rod((-2.62, -0.05, 0.90), (-2.62, -0.62, 0.90), 0.23, "base", "red", 40)
for k in range(8): rod((-2.62, -0.10 - k * 0.06, 0.90), (-2.62, -0.125 - k * 0.06, 0.90), 0.255, "base", "red", 40)
rod((-2.62, -0.62, 0.90), (-2.62, -0.70, 0.90), 0.19, "base", "dark", 40)
box((-2.62, -0.33, 1.17), (0.24, 0.26, 0.14), "base", "dark")
rod((-2.62, -0.70, 0.90), (-2.62, -0.84, 0.90), 0.30, "base", "yellow", 48); rod((-2.62, -0.84, 0.90), (-2.62, -0.88, 0.90), 0.09, "base", "steel")
rod((-2.52, -0.92, 1.03), (-2.14, -0.92, 1.30), 0.035, "deck", "steel"); rod((-2.52, -0.97, 1.03), (-2.52, -0.86, 1.03), 0.075, "deck", "steel"); box((-2.12, -0.92, 1.31), (0.12, 0.16, 0.16), "deck", "steel")

# wash water along the back
wy, wz = DW / 2 + 0.22, 1.95
rod((-1.7, wy, wz), (2.15, wy, wz), 0.055, "base", "steel")
for x in (-1.6, 2.0): rod((x, wy, 0.9), (x, wy, wz), 0.04, "base", "steel")
for k in range(13):
    x = -1.45 + k * 0.28; fine((x, wy, wz), (x, wy - 0.17, wz - 0.10), 0.026, "base", "steel", 12)
rod((2.15, wy, wz), (2.27, wy, wz), 0.075, "base", "steel"); lathe([(0.10, -0.015), (0.13, 0), (0.10, 0.015), (0.08, 0), (0.10, -0.015)], "base", "red", Matrix.Translation((2.02, wy, wz + 0.17)))
rod((2.02, wy, wz), (2.02, wy, wz + 0.17), 0.018, "base", "steel")

# sand launder along the front, the heap in it, black-sand pan, gold chute
SX0, SX1, SY = -2.15, 2.05, -DW / 2 - 0.30
near = trough((SX0, SY, 0.62), (SX1, SY, 0.62), 0.55, 0.34, "launder", "wood", 0.05)
for x in (-1.7, 0, 1.7): box((x, SY - 0.31, 0.78), (0.09, 0.05, 0.44), "front", "dark"); bolt((x, SY - 0.33, 0.9), (0, -1, 0), "front"); bolt((x, SY - 0.33, 0.66), (0, -1, 0), "front")
for x in (-1.7, 1.7): box((x, SY, 0.29), (0.12, 0.42, 0.58), "launder", "wood")
layers["front"].objects.link(near)                     # drawn again over the falling sand
PAN = (2.52, -0.42)
lathe([(0.0001, 0), (0.24, 0), (0.40, 0.26), (0.43, 0.26), (0.43, 0.29), (0.38, 0.29), (0.22, 0.03), (0.0001, 0.03)], "launder", "steel", Matrix.Translation((PAN[0], PAN[1], 0.45)))
rod((PAN[0], PAN[1], 0.0), (PAN[0], PAN[1], 0.45), 0.06, "launder", "dark"); rod((PAN[0], PAN[1], 0.0), (PAN[0], PAN[1], 0.04), 0.24, "launder", "dark")


def heap(x0, x1, y, w, z, top, layer, mat, nx=90, ny=20):
    v, f = [], []
    for i in range(nx + 1):
        for j in range(ny + 1):
            a, b = i / nx, j / ny; s = math.sin(math.pi * b) ** 0.6 * (math.sin(math.pi * min(1, a * 1.25 + 0.02)) ** 0.7 if a < 0.79 else 0.02)
            v.append((x0 + (x1 - x0) * a, y + (b - 0.5) * w, z + top * max(0, s) * (0.86 + 0.14 * math.sin(a * 23) * math.sin(b * 9 + a * 11)) + random.uniform(0, 0.012)))
    for i in range(nx):
        for j in range(ny): k = i * (ny + 1) + j; f.append((k, k + ny + 1, k + ny + 2, k + 1))
    mesh("heap", v, f, layer, mat, None, True)


heap(SX0 + 0.05, SX1 - 0.05, SY, 0.5, 0.78, 0.42, "sandheap", "sand")
lathe([(0.39, 0.0), (0.30, 0.05), (0.18, 0.12), (0.07, 0.16), (0.0001, 0.17)], "blackheap", "black", Matrix.Translation((PAN[0], PAN[1], 0.70)))
JAR = (3.62, 0.15)
CH0, CH1 = Vector((2.24, DW / 2 - 0.30, 1.50)), Vector((3.30, 0.28, 1.30))
trough(CH0, CH1, 0.26, 0.10, "chute", "steel", 0.025, (True, False))
rod((2.75, 0.62, 0.0), (2.75, 0.62, 1.36), 0.035, "base", "dark"); rod((2.75, 0.62, 0.0), (2.75, 0.62, 0.04), 0.2, "base", "dark")

# ---------------------------------------------------------------- mat rack, catch box, launder to the table
MX0, MX1, MZ0, MZ1, MY = -4.62, -2.95, 1.86, 3.12, 0.75
LEAN = Matrix.Translation(((MX0 + MX1) / 2, MY, MZ0)) @ Matrix.Rotation(math.radians(-16), 4, "X")
MW, MH = MX1 - MX0, MZ1 - MZ0
def mt(x, z, y=0.0): return LEAN @ Vector(((x - 0.5) * MW, y, (1 - z) * MH))              # x across, z from the top down
def matbox(c, s, layer, mat, b=0.01):
    ob = box((0, 0, 0), s, layer, mat, None, b); ob.matrix_world = LEAN @ Matrix.Translation(c); return ob


for s in (-1, 1):
    matbox((s * (MW / 2 + 0.07), 0.03, MH / 2 - 0.92), (0.09, 0.09, MH + 1.95), "base", "yellow")
    foot = LEAN @ Vector((s * (MW / 2 + 0.07), 0.03, MH + 0.05)); beam(foot, (foot.x, foot.y + 0.9, 0.05), 0.07, 0.07, "base", "yellow")
matbox((0, 0.03, MH + 0.09), (MW + 0.36, 0.12, 0.12), "base", "yellow"); matbox((0, 0.06, MH / 2), (MW, 0.02, MH), "base", "dark")
for x in (-0.6, -0.2, 0.2, 0.6): matbox((x, -0.05, MH + 0.03), (0.10, 0.07, 0.13), "base", "steel")
for lay in ("matclean", "matfull"):
    matbox((0, 0.02, MH / 2), (MW - 0.02, 0.03, MH), lay, "mat")
    for k in range(30): matbox((0, -0.005, (k + 0.5) * MH / 30), (MW - 0.03, 0.035, 0.022), lay, "mat", 0.006).name = "fine"
n, v, f = 60, [], []
for i in range(n + 1):
    for j in range(n + 1):
        a, b = i / n, j / n; e = min(a, 1 - a, b, 1 - b) * 14
        h = 0.030 + 0.030 * math.sin(a * 17 + b * 5) * math.sin(b * 21 - a * 7) + random.uniform(-0.012, 0.016)
        v.append(LEAN @ Vector(((a - 0.5) * (MW - 0.03), 0.01 - max(-0.02, h) * min(1, e), b * MH)))
for i in range(n):
    for j in range(n): k = i * (n + 1) + j; f.append((k, k + n + 1, k + n + 2, k + 1))
mesh("mud", v, f, "matfull", "mud", None, True)


def flakes(points, size, layer):
    v, f = [], []
    for p in points:
        m = Matrix.Rotation(random.uniform(0, 6.3), 3, random.choice("XYZ")) @ Matrix.Rotation(random.uniform(0, 6.3), 3, "X"); s = size * random.uniform(0.6, 1.3); k = len(v)
        for q in ((-1, -.7, 0), (1, -.8, 0), (1.1, .7, 0), (-.8, .9, 0), (0, 0, .5), (0, 0, -.5)): v.append(Vector(p) + m @ (Vector(q) * s))
        f += [(k + a, k + b, k + c) for a, b, c in ((0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5))]
    return mesh("flakes", v, f, layer, "gold")


flakes([mt(random.uniform(.04, .96), random.uniform(.03, .97), -random.uniform(.05, .075)) for _ in range(260)], 0.020, "matfull")
BX = (MX0 + MX1) / 2
trough((MX0 - 0.10, MY - 0.30, 1.64), (MX1 + 0.12, MY - 0.30, 1.58), 0.62, 0.30, "catch", "steel", 0.035, (True, True))
FE = dk(0.045, 0.17, 0.14); trough((MX1 + 0.05, MY - 0.28, 1.72), (FE.x, FE.y, FE.z + 0.02), 0.30, 0.10, "catch", "steel", 0.025, (False, False))
# spray bar, drawn at the top of the mat; the animation moves it down
rod(mt(-0.13, 0.0, -0.17), mt(1.13, 0.0, -0.17), 0.05, "bar", "steel")
for k in range(11): p = mt(0.04 + k * 0.092, 0.0, -0.17); fine(p, p + Vector((0, 0.05, -0.10)), 0.024, "bar", "steel", 12)
for s in (-0.13, 1.13): rod(mt(s, 0, -0.22), mt(s, 0, -0.10), 0.085, "bar", "red")

# ---------------------------------------------------------------- the jar, once per fill level
JR, JH = 0.52, 1.52
at = Matrix.Translation((JAR[0], JAR[1], 0.0)); JZ = -0.35
at = Matrix.Translation((JAR[0], JAR[1], JZ))
lathe([(0.0001, 0.0), (JR - 0.06, 0.0), (JR, 0.06), (JR, JH - 0.28), (JR - 0.03, JH - 0.18), (JR - 0.13, JH - 0.08), (JR - 0.13, JH), (JR - 0.17, JH), (JR - 0.17, JH - 0.09), (JR - 0.07, JH - 0.2), (JR - 0.04, JH - 0.28), (JR - 0.04, 0.08), (JR - 0.09, 0.05), (0.0001, 0.05)], "jar", "glass", at, 72)
for z in (JH - 0.05, JH - 0.01): lathe([(JR - 0.125, z - 0.012), (JR - 0.10, z), (JR - 0.125, z + 0.012)], "jar", "glass", at, 72)
LEVELS = 12


def fill(level):
    for ob in [o for o in bpy.data.objects if o.name.startswith("fill")]: bpy.data.objects.remove(ob)
    if level == 0: return
    r = JR - 0.055; h = 0.06 + (JH - 0.42) * level / LEVELS; rnd = random.Random(3); pts = []
    def top(x, y): d = math.hypot(x, y) / r; return h + 0.10 * (1 - d * d) * min(1, level / 3)
    for _ in range(5200):
        a = rnd.uniform(0, 2 * math.pi)
        if rnd.random() < 0.72: q = r * rnd.uniform(0.95, 1.0); x, y = q * math.cos(a), q * math.sin(a); z = rnd.uniform(0.06, 1.62); 
        else: q = r * math.sqrt(rnd.random()); x, y = q * math.cos(a), q * math.sin(a); z = None
        t = top(x, y)
        if z is None: z = t + rnd.uniform(-0.01, 0.012)
        elif z > t: continue
        pts.append(at @ Vector((x, y, z)))
    ob = flakes(pts, 0.034, "jar"); ob.name = "fill"
    prof = [(0.0001, 0.055), (r * 0.95, 0.055), (r * 0.95, h - 0.01), (r * 0.5, h + 0.06 * min(1, level / 3)), (0.0001, h + 0.085 * min(1, level / 3))]
    ob = lathe(prof, "jar", "gold", at, 48); ob.name = "fill core"


# ---------------------------------------------------------------- light, camera, ink lines
def area(p, to, size, power, col):
    l = bpy.data.lights.new("a", "AREA"); l.size = size; l.energy = power; l.color = col
    o = bpy.data.objects.new("a", l); sc.collection.objects.link(o); o.location = p; o.rotation_euler = (Vector(to) - Vector(p)).to_track_quat("-Z", "Y").to_euler()


sun = bpy.data.lights.new("sun", "SUN"); sun.energy = 2.7; sun.angle = math.radians(4); sun.color = (1, 0.93, 0.80)
so = bpy.data.objects.new("sun", sun); sc.collection.objects.link(so); so.rotation_euler = Vector((0.55, 0.62, -1.0)).to_track_quat("-Z", "Y").to_euler()
area((-5, -6, 5), (0, 0, 1), 5, 260, (1, 0.9, 0.75)); area((6, 2, 5), (1, 0, 1), 4, 220, (0.75, 0.88, 1))
wd = bpy.data.worlds.new("w"); sc.world = wd; wd.use_nodes = True; nt = wd.node_tree; bg = nt.nodes["Background"]
co = nt.nodes.new("ShaderNodeTexCoord"); sp = nt.nodes.new("ShaderNodeSeparateXYZ"); rp = nt.nodes.new("ShaderNodeValToRGB")
nt.links.new(co.outputs["Generated"], sp.inputs[0]); nt.links.new(sp.outputs["Z"], rp.inputs[0]); nt.links.new(rp.outputs[0], bg.inputs[0])
rp.color_ramp.elements[0].color = hexc("#6B4C33"); rp.color_ramp.elements[1].color = hexc("#FFF3DC"); rp.color_ramp.elements[1].position = 0.75; bg.inputs[1].default_value = 0.72

cam = bpy.data.cameras.new("c"); co_ = bpy.data.objects.new("c", cam); sc.collection.objects.link(co_); sc.camera = co_
cam.type = "ORTHO"; cam.ortho_scale = 10.0; cam.clip_end = 100
view = Matrix.Rotation(math.radians(-11), 4, "Z") @ Matrix.Rotation(math.radians(58), 4, "X")
co_.matrix_world = Matrix.Translation(Vector((-0.42, 0, 2.14)) + view @ Vector((0, 0, 30))) @ view
sc.render.resolution_x, sc.render.resolution_y = W, H
ink = hasattr(sc.render, "use_freestyle")
if ink:
    sc.render.use_freestyle = True; vl = bpy.context.view_layer; vl.use_freestyle = True
    fs = vl.freestyle_settings; fs.crease_angle = math.radians(128)
    ls = fs.linesets[0] if fs.linesets else fs.linesets.new("ink")
    ls.select_silhouette = True; ls.select_border = True; ls.select_crease = False; ls.select_external_contour = True
    ls.select_by_collection = True
    if ls.linestyle is None: ls.linestyle = bpy.data.linestyles.new("ink")
    ls.linestyle.color = hexc("#120A05")[:3]


def px(p):
    bpy.context.view_layer.update(); q = world_to_camera_view(sc, co_, Vector(p)); return [round(q.x * W, 2), round((1 - q.y) * H, 2)]


marks = dict(deck=[px(dk(u, v, 0.03)) for u, v in ((0, 0), (1, 0), (1, 1), (0, 1))], mat=[px(mt(x, z, -0.05)) for x, z in ((0, 0), (1, 0), (1, 1), (0, 1))],
             feed=px(dk(0.045, 0.2)), chute=[px(CH0 + Vector((0, 0, 0.04))), px(CH1 + Vector((0, 0, 0.04)))], launder=[px((SX0, SY, 0.85)), px((SX1, SY, 0.85))],
             nozzles=[px((-1.45 + k * 0.28, wy - 0.17, wz - 0.10)) for k in range(13)], catch=[px((MX1 - 0.05, MY - 0.28, 1.76)), px((FE.x, FE.y, FE.z + 0.06))],
             pan=px((PAN[0], PAN[1], 0.74)), jarTop=px((JAR[0], JAR[1], JZ + JH)), jarFloor=px((JAR[0], JAR[1] - JR, JZ + 0.06)), jarFull=px((JAR[0], JAR[1] - JR * 0.7, JZ + 0.06 + JH - 0.42)),
             jarSide=[px((JAR[0] - JR * math.cos(math.radians(-11)), JAR[1] + JR * math.sin(math.radians(11)), JZ + 0.5)), px((JAR[0] + JR, JAR[1], JZ + 0.5))], levels=LEVELS)


def render(name, show, scale):
    seen = {ob for lay in show for ob in layers[lay].objects}
    for lay, c in layers.items():
        for ob in c.objects:
            ob.visible_camera = ob in seen                      # the rest still throws its shadow, but these come and go:
            ob.hide_render = ob not in seen and lay in ("jar", "matclean", "matfull", "bar", "sandheap", "blackheap")
    if ink:
        g = bpy.data.collections.get("inked") or bpy.data.collections.new("inked")
        for ob in list(g.objects): g.objects.unlink(ob)
        for lay in show:
            for ob in layers[lay].objects:
                if not ob.name.startswith(("flakes", "fill", "heap", "fine")): g.objects.link(ob)
        ls.collection = g; ls.linestyle.thickness = 2.3
    sc.render.resolution_percentage = int(100 * scale); sc.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True); print("LAYER", name, flush=True)


S = 1 if FAST else 2
jobs = [("all", ["base", "deck", "catch", "chute", "launder", "front", "matfull", "bar", "jar", "sandheap", "blackheap"])] if "all" in ONLY else []
jobs += [(n, l) for n, l in (("base", ["base"]), ("matclean", ["matclean"]), ("matfull", ["matfull"]), ("bar", ["bar"]), ("catch", ["catch"]), ("deck", ["deck"]), ("sandheap", ["sandheap"]), ("blackheap", ["blackheap"]), ("chute", ["chute"]), ("launder", ["launder"]), ("front", ["front"])) if not ONLY or n in ONLY]
for n, l in jobs:
    if n == "all": fill(8)
    render(n, l, S)
if not ONLY or "jar" in ONLY:
    for k in range(LEVELS + 1): fill(k); render("jar%02d" % k, ["jar"], 1 if FAST else 3)


def pack():
    """cuts every layer to what is on it and writes marks.txt: one line a layer, its file and its place in the window"""
    import numpy as np
    lines = ["mark %s %s" % (k, " ".join("%g" % n for q in (v if isinstance(v, list) and isinstance(v[0], list) else [v]) for n in (q if isinstance(q, list) else [q]))) for k, v in marks.items()]
    files = sorted(f for f in os.listdir(OUT) if f.endswith(".png") and f != "all.png" and not f.startswith("cut_")); jar = None
    for f in files:
        im = bpy.data.images.load(os.path.join(OUT, f)); w, h = im.size; a = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(a); a = a.reshape(h, w, 4)[::-1]
        on = a[..., 3] > 0.01; ys, xs = np.where(on.any(1))[0], np.where(on.any(0))[0]; q = (xs[0], ys[0], xs[-1] + 1, ys[-1] + 1)
        if f.startswith("jar"): jar = jar or q; q = jar                    # one frame for all levels
        c = a[q[1]:q[3], q[0]:q[2]][::-1]; o = bpy.data.images.new("o", q[2] - q[0], q[3] - q[1], alpha=True); o.pixels.foreach_set(c.ravel()); o.filepath_raw = os.path.join(OUT, "cut_" + f); o.file_format = "PNG"; o.save()
        k = w / W; lines.append("layer %s %g %g %g %g" % (f[:-4], q[0] / k, q[1] / k, (q[2] - q[0]) / k, (q[3] - q[1]) / k))
    open(os.path.join(OUT, "marks.txt"), "w", newline="\n").write("\n".join(lines) + "\n")


if not ONLY: pack()
print("INK", ink)
