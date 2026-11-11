# BASE COMUN DE LOS KITS DE LOS HITOS (23/10/2026)
#
# Los hitos (server/hitos.js) son miles de sitios pequeños por planeta: restos de naves, antenas,
# campamentos, minas, piedras antiguas, geologia, chatarra militar y balizas de socorro. Cada familia
# tiene su kit (tools/blender_hitos_<familia>_kit.py, prefijo de 3 letras: hn_, ha_, hc_, hm_, hx_,
# hg_, hv_, hs_) y todos salen de aqui: las primitivas y materiales del kit de las ruinas
# (blender_ruinas_kit.py, que a su vez trae G, material, exporta... de blender_pueblo_kit.py), mas una
# paleta propia (ht_*) y la exportacion por familia:
#
#   client/assets/hitos/<familia>/<pieza>.glb  +  kit.json   (copia en server/hitos_kits/<familia>.json)
#
# El kit.json lleva ademas `prefijo` y `suelo` (piezas planas que se pisan con las demas), que lee
# server/hitos.js. Uso, al principio de un kit de familia:
#
#   _H = {"SOLO_CONSTRUIR": True}
#   exec(open(r"E:\naves mmo\tools\blender_hitos_comun.py", encoding="utf-8").read(), _H)
#   globals().update({k: v for k, v in _H.items() if not k.startswith("__") and k != "SOLO_CONSTRUIR"})
#
# y al final:  familia("naufragios", "hn_", PIEZAS, SUELO)   (PIEZAS = [(nombre, funcion), ...])
#
# ANCLAS de los hitos, ademas de las de las ruinas (luz, baliza):
#   nucleo  [x, y, z]  donde el jugador pulsa [E] para registrar o recoger (la pieza principal)
#   fx      [x, y, z, tipo]  efecto animado del cliente: "geiser", "humo", "vapor", "fuego", "chispas", "glifo"
#
# Hoja de fotos de un kit (todas sus piezas en rejilla con su nombre):  hoja(familia, salida_png)
#
#   "E:/BLENDER/blender.exe" -b --python tools/blender_hitos_<familia>_kit.py              (exporta)
#   "E:/BLENDER/blender.exe" -b --python tools/blender_hitos_<familia>_kit.py -- --hoja X.png (y la hoja)

import bpy
import json
import math
import os
import random
import sys
from mathutils import Vector, Matrix

_R = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_ruinas_kit.py", encoding="utf-8").read(), _R)
for _k, _v in _R.items():
    if not _k.startswith("__") and _k not in ("SALIDA", "SERVIDOR", "genera_todo", "genera_solo",
                                                "construye_todo", "_piezas", "_escribe"):
        globals()[_k] = _v
_D = _R["_D"]

RAIZ_ASSETS = r"E:\naves mmo\client\assets\hitos"
RAIZ_SERVIDOR = r"E:\naves mmo\server\hitos_kits"

# ------------------------------------------------------------ paleta de los hitos
_ht = {
    # pinturas de nave y de maquina, gastadas
    "naval_azul": ((0.20, 0.27, 0.38), 0.75, 0.3), "naval_rojo": ((0.46, 0.13, 0.10), 0.75, 0.2),
    "naval_blanco": ((0.70, 0.70, 0.68), 0.7, 0.2), "naval_amarillo": ((0.70, 0.54, 0.12), 0.75, 0.2),
    "naval_naranja": ((0.72, 0.32, 0.08), 0.75, 0.2), "militar_verde": ((0.27, 0.30, 0.21), 0.85, 0.2),
    "militar_arena": ((0.55, 0.47, 0.32), 0.85, 0.2), "militar_gris": ((0.33, 0.35, 0.36), 0.8, 0.3),
    "metal_viejo": ((0.38, 0.38, 0.37), 0.6, 0.6), "cobre": ((0.52, 0.30, 0.17), 0.6, 0.7),
    "goma": ((0.05, 0.05, 0.05), 0.9, 0.0), "panel_solar": ((0.05, 0.08, 0.16), 0.25, 0.4),
    "dorado_termico": ((0.62, 0.48, 0.16), 0.35, 0.8),
    # telas, pieles y lonas
    "lona_azul": ((0.21, 0.29, 0.40), 0.95, 0.0), "lona_roja": ((0.50, 0.18, 0.12), 0.95, 0.0),
    "lona_crema": ((0.66, 0.60, 0.46), 0.95, 0.0), "lona_verde_osc": ((0.20, 0.27, 0.18), 0.95, 0.0),
    "piel": ((0.40, 0.29, 0.19), 0.95, 0.0), "piel_clara": ((0.60, 0.50, 0.37), 0.95, 0.0),
    "tela_franjas": ((0.56, 0.32, 0.13), 0.95, 0.0), "paracaidas_blanco": ((0.78, 0.76, 0.70), 0.9, 0.0),
    "paracaidas_naranja": ((0.80, 0.36, 0.10), 0.9, 0.0),
    # piedra trabajada, hueso, bronce
    "piedra_tallada": ((0.55, 0.51, 0.45), 0.95, 0.0), "piedra_oscura": ((0.25, 0.24, 0.23), 0.95, 0.0),
    "piedra_roja": ((0.50, 0.29, 0.21), 0.95, 0.0), "piedra_verde": ((0.29, 0.35, 0.29), 0.95, 0.0),
    "marmol": ((0.76, 0.74, 0.70), 0.7, 0.0), "bronce": ((0.43, 0.31, 0.15), 0.5, 0.8),
    "hueso": ((0.78, 0.74, 0.62), 0.85, 0.0), "hueso_viejo": ((0.60, 0.54, 0.42), 0.9, 0.0),
    # roca natural
    "arenisca": ((0.62, 0.42, 0.26), 0.95, 0.0), "arenisca_clara": ((0.74, 0.58, 0.40), 0.95, 0.0),
    "estrato_osc": ((0.40, 0.27, 0.19), 0.95, 0.0), "basalto": ((0.14, 0.14, 0.15), 0.9, 0.0),
    "azufre": ((0.74, 0.67, 0.18), 0.9, 0.0), "toba": ((0.68, 0.64, 0.55), 0.95, 0.0),
    "travertino": ((0.80, 0.74, 0.62), 0.9, 0.0), "roca_gris": ((0.44, 0.43, 0.41), 0.95, 0.0),
    "obsidiana": ((0.05, 0.05, 0.07), 0.15, 0.2),
}
# Lo que brilla (no se une al color de vertice: conserva su material y su emision).
_ht_brilla = {
    "glifo_cian": ((0.15, 0.85, 1.0), 6.0), "glifo_ambar": ((1.0, 0.62, 0.15), 6.0),
    "cristal_violeta": ((0.55, 0.30, 0.95), 2.5), "cristal_cian": ((0.30, 0.85, 0.95), 2.5),
    "cristal_ambar": ((1.0, 0.58, 0.20), 2.5), "cristal_verde": ((0.35, 1.0, 0.45), 2.5),
    "luz_blanca": ((1.0, 0.97, 0.88), 8.0), "luz_verde": ((0.2, 1.0, 0.4), 6.0),
    "pantalla": ((0.20, 0.60, 0.90), 3.0), "lava": ((1.0, 0.35, 0.05), 8.0),
}
for _k, (_c, _rug, _met) in _ht.items():
    MT[_k] = material("ht_" + _k, _c, _rug, _met)
    UNIDOS[_k] = (0.85, 0.4 if _rug > 0.7 else 0.25)
for _k, (_c, _f) in _ht_brilla.items():
    MT[_k] = material("ht_" + _k, _c, 0.4, 0.0, _c, _f)
MT["agua_geiser"] = material("ht_agua_geiser", (0.55, 0.72, 0.80), 0.08, 0.0)
_D["ADOBE"] = set(_D["ADOBE"]) | {"piedra_tallada", "piedra_oscura", "piedra_roja", "piedra_verde", "arenisca",
                                  "arenisca_clara", "estrato_osc", "toba", "travertino", "roca_gris", "hueso", "hueso_viejo"}
_D["MAT_UNIDO"] = material("ht_unido", (1.0, 1.0, 1.0), 0.85)


# ------------------------------------------------------------ ayudas comunes de los hitos

def nucleo(g, x, y, z):
    """Donde se pulsa [E] (la pieza principal del hito)."""
    g.ancla("nucleo", x, y, z)


def fx(g, x, y, z, tipo):
    g.ancla("fx", x, y, z, tipo)


def disco(g, m, cx, cz, r, y0, y1, k, lados=16, rnd=None, irregular=0.0):
    """Disco (o mancha irregular) horizontal entre y0 e y1: charcos, cenizas, coronas de crater."""
    pts = []
    for j in range(lados):
        a = math.tau * j / lados
        rr = r * (1.0 + (rnd.uniform(-irregular, irregular) if rnd else 0.0))
        pts.append((cx + math.cos(a) * rr, cz + math.sin(a) * rr))
    p = g.p
    b = len(p.v)
    n = len(pts)
    for y in (y0, y1):
        for (x, z) in pts:
            p.v.append(g._v(*m.p(x, y, z)))
    p.f.append((list(range(b + n - 1, b - 1, -1)), g.i(k)))
    p.f.append((list(range(b + n, b + 2 * n)), g.i(k)))
    for j in range(n):
        j2 = (j + 1) % n
        p.f.append(([b + j, b + j2, b + n + j2, b + n + j], g.i(k)))


def tela(g, m, w, d, alto, k, rnd, n=6, caida=0.6):
    """Tela caida sobre el suelo (paracaidas, lona): rejilla n x n con bultos al azar, grosor minimo."""
    alturas = [[max(0.02, alto * rnd.uniform(0.0, 1.0) ** 2 * (1.0 - caida * (abs(i / n - 0.5) + abs(j / n - 0.5))))
                for j in range(n + 1)] for i in range(n + 1)]
    for i in range(n):
        for j in range(n):
            x0, x1 = -w / 2 + w * i / n, -w / 2 + w * (i + 1) / n
            z0, z1 = -d / 2 + d * j / n, -d / 2 + d * (j + 1) / n
            a, b, c, dd = alturas[i][j], alturas[i + 1][j], alturas[i + 1][j + 1], alturas[i][j + 1]
            g.hexa([m.p(x0, a, z0), m.p(x1, b, z0), m.p(x1, c, z1), m.p(x0, dd, z1),
                    m.p(x0, a + 0.03, z0), m.p(x1, b + 0.03, z0), m.p(x1, c + 0.03, z1), m.p(x0, dd + 0.03, z1)], k)


def cable(g, m, a, b, comba, k, r=0.025, n=6):
    """Cable colgado entre a y b con su comba hacia abajo."""
    A, B = Vector(a), Vector(b)
    prev = A
    for i in range(1, n + 1):
        t = i / n
        q = A.lerp(B, t) + Vector((0, -comba * 4 * t * (1 - t), 0))
        tubo(g, m, tuple(prev), tuple(q), r, k, lados=4)
        prev = q


# ------------------------------------------------------------ exportacion por familia

def _limpia(prefijo):
    for o in list(bpy.data.objects):
        if o.name.startswith(prefijo) or o.name.startswith("_hoja"):
            bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.users == 0:
            bpy.data.meshes.remove(me)


def familia(nombre, prefijo, piezas, suelo=(), solo=None, exportar=True):
    """Construye las piezas (todas o las de `solo`), exporta los glb y escribe el kit.json de la familia."""
    salida = os.path.join(RAIZ_ASSETS, nombre)
    os.makedirs(salida, exist_ok=True)
    os.makedirs(RAIZ_SERVIDOR, exist_ok=True)
    _D["SALIDA"] = salida
    for t in (COLISIONES, ANCLAS, HUELLAS, ALTURAS):
        t.clear()
    _limpia(prefijo)
    obs = []
    for n, fn in piezas:
        if solo and n not in solo:
            continue
        ob = fn()
        if ob.name != n:
            ob.name = n
        obs.append(ob)
    res = []
    if exportar:
        res = [(ob.name, exporta(ob, ob.name), len(ob.data.polygons)) for ob in obs]
        datos = {"prefijo": prefijo, "familia": nombre, "suelo": list(suelo), "piezas": dict(COLISIONES),
                 "anclas": dict(ANCLAS), "huellas": dict(HUELLAS), "alturas": dict(ALTURAS)}
        ruta_srv = os.path.join(RAIZ_SERVIDOR, nombre + ".json")
        if solo and os.path.exists(ruta_srv):
            with open(ruta_srv, encoding="utf-8") as f:
                viejo = json.load(f)
            for clave in ("piezas", "anclas", "huellas", "alturas"):
                viejo.setdefault(clave, {}).update(datos[clave])
            viejo["suelo"] = list(suelo)
            datos = viejo
        for ruta in (os.path.join(salida, "kit.json"), ruta_srv):
            with open(ruta, "w", encoding="utf-8") as f:
                json.dump(datos, f, indent=0, ensure_ascii=False)
        for n, kb, caras in res:
            print("[HITOS] %-26s %4d KB  %5d caras" % (n, kb, caras))
    return obs


def hoja(obs, salida, res=(480, 360), suelo=(0.36, 0.33, 0.27)):
    """Hoja de fotos: cada pieza en su propia foto (encuadrada a su tamaño, a tres cuartos desde lo alto)
    en `<salida sin .png>_fotos/NN_<pieza>.png`. tools/hitos_hoja.py las junta en una rejilla rotulada."""
    sc = bpy.context.scene
    for o in list(sc.objects):
        if o.name.startswith("_hoja") or o.name in ("Cube", "Light", "Camera"):
            bpy.data.objects.remove(o, do_unlink=True)
    for m in bpy.data.materials:
        if m.use_nodes and m.name.endswith("_unido"):
            nt = m.node_tree
            bsdf = nt.nodes.get("Principled BSDF")
            at = nt.nodes.get("_col") or nt.nodes.new("ShaderNodeVertexColor")
            at.name = "_col"
            at.layer_name = "Col"
            nt.links.new(at.outputs["Color"], bsdf.inputs["Base Color"])
    S = 400.0
    me = bpy.data.meshes.new("_hoja_suelo")
    me.from_pydata([(-S, -S, -0.02), (S, -S, -0.02), (S, S, -0.02), (-S, S, -0.02)], [], [(0, 1, 2, 3)])
    su = bpy.data.objects.new("_hoja_suelo", me)
    sc.collection.objects.link(su)
    ms = bpy.data.materials.get("_hoja_suelo_m") or bpy.data.materials.new("_hoja_suelo_m")
    ms.use_nodes = True
    ms.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*suelo, 1)
    su.data.materials.append(ms)
    sol = bpy.data.objects.new("_hoja_sol", bpy.data.lights.new("_hoja_sol", "SUN"))
    sol.data.energy = 3.4
    sol.rotation_euler = (math.radians(48), 0, math.radians(30))
    sc.collection.objects.link(sol)
    w = sc.world or bpy.data.worlds.new("Mundo")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.55, 0.68, 0.85, 1)
    bg.inputs["Strength"].default_value = 0.9
    cam = bpy.data.objects.new("_hoja_cam", bpy.data.cameras.new("_hoja_cam"))
    sc.collection.objects.link(cam)
    cam.data.lens = 50
    sc.camera = cam
    motores = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items]
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in motores else 'BLENDER_EEVEE'
    sc.view_settings.view_transform = 'Standard'
    sc.view_settings.exposure = -0.3
    sc.render.resolution_x, sc.render.resolution_y = res
    carpeta = os.path.splitext(salida)[0] + "_fotos"
    os.makedirs(carpeta, exist_ok=True)
    for f in os.listdir(carpeta):
        os.remove(os.path.join(carpeta, f))
    for i, o in enumerate(obs):
        for x in sc.objects:
            if not x.name.startswith("_hoja"):
                x.hide_render = x is not o
        o.location = (0, 0, 0)
        o.rotation_euler = (0, 0, 0)
        bb = [Vector(c) for c in o.bound_box]
        lo = Vector((min(c.x for c in bb), min(c.y for c in bb), min(c.z for c in bb)))
        hi = Vector((max(c.x for c in bb), max(c.y for c in bb), max(c.z for c in bb)))
        centro = (lo + hi) / 2
        radio = max((hi - lo).length / 2, 1.0)
        az, el = math.radians(145), math.radians(28)
        d = Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))
        cam.location = centro + d * radio * 3.1
        cam.rotation_euler = (centro - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(carpeta, "%02d_%s.png" % (i, o.name))
        bpy.ops.render.render(write_still=True)
    print("[HITOS] fotos:", carpeta)


def principal(nombre, prefijo, piezas, suelo=()):
    """Lo que hace un kit lanzado con blender -b --python: exporta y, con -- --hoja X.png, hace la hoja.
    Con -- --solo a,b,c solo esas piezas."""
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    solo = None
    salida_hoja = None
    for i, a in enumerate(args):
        if a == "--solo" and i + 1 < len(args):
            solo = args[i + 1].split(",")
        if a == "--hoja" and i + 1 < len(args):
            salida_hoja = args[i + 1]
    obs = familia(nombre, prefijo, piezas, suelo, solo=solo, exportar="--sin_exportar" not in args)
    if salida_hoja:
        hoja(obs, salida_hoja)
