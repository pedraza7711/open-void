# Genera el catalogo de decoracion de las viviendas y lo exporta a GLB.
#
# Se ejecuta DENTRO de Blender (MCP: execute_blender_code con
# exec(open(RUTA, encoding="utf-8").read())). Cada objeto se construye con
# la API de datos -sin bpy.ops de mallas, que en el contexto del MCP no
# tiene objeto activo- y se exporta por separado a
# client/assets/decoracion/<id>.glb. Ademas escribe
# server/catalogo_decoracion.json con las medidas reales de cada pieza:
# la huella que el servidor usa para validar colocaciones sale de aqui, no
# de una tabla escrita a mano que pudiera desviarse del modelo.
#
# CONVENCION DE EJES (Blender, Z arriba): el origen de cada pieza es el
# CENTRO DE SU HUELLA A NIVEL DEL SUELO, y el FRENTE mira a +Y. El
# exportador glTF pasa (x, y, z) a (x, z, -y), asi que en Godot el frente
# queda en -Z, que es la convencion del resto del juego. Medidas en
# metros: la casa mide 9 x 7 x 3 y el piloto 1,9.

import bpy
import bmesh
import json
import math
import os
from mathutils import Vector

SALIDA = r"E:\naves mmo\client\assets\decoracion"
MANIFIESTO = r"E:\naves mmo\server\catalogo_decoracion.json"
os.makedirs(SALIDA, exist_ok=True)


def material(nombre, color, rugosidad=0.7, metal=0.0, emision=None, fuerza=0.0, alfa=1.0):
    m = bpy.data.materials.get(nombre)
    if m is None:
        m = bpy.data.materials.new(nombre)
        m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    p.inputs["Roughness"].default_value = rugosidad
    p.inputs["Metallic"].default_value = metal
    e = emision if emision is not None else (0.0, 0.0, 0.0)
    p.inputs["Emission Color"].default_value = (e[0], e[1], e[2], 1.0)
    p.inputs["Emission Strength"].default_value = fuerza if emision is not None else 0.0
    # Transparencia real: el exportador glTF marca alphaMode=BLEND cuando el
    # material se renderiza mezclado y el alfa es menor que 1.
    p.inputs["Alpha"].default_value = alfa
    m.surface_render_method = "BLENDED" if alfa < 1.0 else "DITHERED"
    return m


class Pieza:
    def __init__(self, mats):
        self.mats = mats
        self.v = []
        self.f = []   # (indices, indice_material)

    def hexa(self, c, mi):
        """Hexaedro general: 4 esquinas de una capa y las 4 de la otra, en
        orden ciclico. bmesh reorienta las normales despues."""
        b = len(self.v)
        self.v.extend(c)
        for q in ((0, 3, 2, 1), (4, 5, 6, 7), (3, 7, 6, 2),
                  (0, 1, 5, 4), (1, 2, 6, 5), (0, 4, 7, 3)):
            self.f.append(([b + i for i in q], mi))

    def caja(self, cx, cy, z0, sx, sy, sz, mi):
        x0, x1 = cx - sx / 2, cx + sx / 2
        y0, y1 = cy - sy / 2, cy + sy / 2
        z1 = z0 + sz
        self.hexa([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                   (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], mi)

    def cil(self, cx, cy, z0, r0, r1, h, mi, lados=16):
        b = len(self.v)
        for k in range(lados):
            a = 2 * math.pi * k / lados
            self.v.append((cx + math.cos(a) * r0, cy + math.sin(a) * r0, z0))
        for k in range(lados):
            a = 2 * math.pi * k / lados
            self.v.append((cx + math.cos(a) * r1, cy + math.sin(a) * r1, z0 + h))
        for k in range(lados):
            k2 = (k + 1) % lados
            self.f.append(([b + k, b + k2, b + lados + k2, b + lados + k], mi))
        self.f.append((list(range(b + lados - 1, b - 1, -1)), mi))
        self.f.append((list(range(b + lados, b + 2 * lados)), mi))

    def tubo(self, p0, p1, r0, r1, mi, lados=8):
        """Cilindro entre dos puntos cualesquiera (patas inclinadas, asas,
        brazos): la version horizontal/oblicua de cil()."""
        a = Vector(p0)
        d = Vector(p1) - a
        if d.length < 1e-6:
            return
        eje = d.normalized()
        aux = Vector((0, 0, 1)) if abs(eje.z) < 0.95 else Vector((1, 0, 0))
        u = eje.cross(aux).normalized()
        w = eje.cross(u).normalized()
        b = len(self.v)
        for extremo, r in ((a, r0), (a + d, r1)):
            for k in range(lados):
                t = 2 * math.pi * k / lados
                q = extremo + (u * math.cos(t) + w * math.sin(t)) * r
                self.v.append((q.x, q.y, q.z))
        for k in range(lados):
            k2 = (k + 1) % lados
            self.f.append(([b + k, b + k2, b + lados + k2, b + lados + k], mi))
        self.f.append((list(range(b + lados - 1, b - 1, -1)), mi))
        self.f.append((list(range(b + lados, b + 2 * lados)), mi))

    def caja_rot(self, cx, cy, z0, sx, sy, sz, yaw, mi):
        """Caja girada `yaw` radianes alrededor del eje vertical que pasa por
        (cx, cy): muros en ángulo, patas abiertas, paneles inclinados."""
        c, s = math.cos(yaw), math.sin(yaw)
        pts = []
        for z in (z0, z0 + sz):
            for (dx, dy) in ((-sx / 2, -sy / 2), (sx / 2, -sy / 2), (sx / 2, sy / 2), (-sx / 2, sy / 2)):
                pts.append((cx + dx * c - dy * s, cy + dx * s + dy * c, z))
        self.hexa(pts, mi)

    def anillo(self, cx, cy, cz, R, r, mi, seg=24, plano="xy", lados=5):
        """Aro hecho de tramos de tubo: llantas, marcos redondos, órbitas."""
        for k in range(seg):
            a1, a2 = 2 * math.pi * k / seg, 2 * math.pi * (k + 1) / seg
            if plano == "xy":
                p0 = (cx + math.cos(a1) * R, cy + math.sin(a1) * R, cz)
                p1 = (cx + math.cos(a2) * R, cy + math.sin(a2) * R, cz)
            elif plano == "xz":
                p0 = (cx + math.cos(a1) * R, cy, cz + math.sin(a1) * R)
                p1 = (cx + math.cos(a2) * R, cy, cz + math.sin(a2) * R)
            else:
                p0 = (cx, cy + math.cos(a1) * R, cz + math.sin(a1) * R)
                p1 = (cx, cy + math.cos(a2) * R, cz + math.sin(a2) * R)
            self.tubo(p0, p1, r, r, mi, lados=lados)

    def esfera(self, cx, cy, cz, r, mi, lados=12, anillos=7, achat=1.0):
        b = len(self.v)
        self.v.append((cx, cy, cz + r * achat))
        for i in range(1, anillos):
            fi = math.pi * i / anillos
            for k in range(lados):
                a = 2 * math.pi * k / lados
                self.v.append((cx + math.sin(fi) * math.cos(a) * r,
                               cy + math.sin(fi) * math.sin(a) * r,
                               cz + math.cos(fi) * r * achat))
        self.v.append((cx, cy, cz - r * achat))
        polo_n, polo_s = b, len(self.v) - 1
        for k in range(lados):
            k2 = (k + 1) % lados
            self.f.append(([polo_n, b + 1 + k2, b + 1 + k], mi))
        for i in range(anillos - 2):
            r0 = b + 1 + i * lados
            r1 = r0 + lados
            for k in range(lados):
                k2 = (k + 1) % lados
                self.f.append(([r0 + k, r0 + k2, r1 + k2, r1 + k], mi))
        ult = b + 1 + (anillos - 2) * lados
        for k in range(lados):
            k2 = (k + 1) % lados
            self.f.append(([ult + k, ult + k2, polo_s], mi))

    def lamina(self, base, direccion, ancho, largo, grosor, mi, punta=0.2):
        """Hoja o placa estrecha que arranca en `base` y sigue `direccion`,
        afilandose hacia la punta."""
        b0 = Vector(base)
        d = Vector(direccion).normalized()
        lado = d.cross(Vector((0, 0, 1)))
        if lado.length < 1e-6:
            lado = Vector((1, 0, 0))
        lado.normalize()
        n = lado.cross(d).normalized() * (grosor / 2)
        pt = b0 + d * largo
        s0 = lado * (ancho / 2)
        s1 = lado * (ancho * punta / 2)
        cs = []
        for signo in (-1, 1):
            o = n * signo
            cs.extend([b0 - s0 + o, b0 + s0 + o, pt + s1 + o, pt - s1 + o])
        self.hexa([(c.x, c.y, c.z) for c in cs], mi)

    def objeto(self, nombre):
        me = bpy.data.meshes.new(nombre)
        me.from_pydata(self.v, [], [f[0] for f in self.f])
        for m in self.mats:
            me.materials.append(m)
        for p, (_, mi) in zip(me.polygons, self.f):
            p.material_index = mi
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        # Bisel solo en aristas vivas (>50 grados): los lados de un cilindro
        # o una esfera ya son suaves y biselarlos solo multiplica caras.
        bm.edges.ensure_lookup_table()
        vivas = [e for e in bm.edges
                 if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.87]
        if vivas:
            try:
                bmesh.ops.bevel(bm, geom=vivas, offset=0.007, offset_type='OFFSET',
                                segments=1, affect='EDGES', clamp_overlap=True)
            except Exception:
                pass
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(nombre, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


# --- Materiales compartidos: un mismo vocabulario da unidad al conjunto ---
METAL = material("deco_metal", (0.13, 0.14, 0.17), 0.40, 0.85)
METAL_CL = material("deco_metal_claro", (0.55, 0.57, 0.62), 0.35, 0.9)
CASCO = material("deco_casco", (0.66, 0.68, 0.72), 0.50, 0.25)
BLANCO = material("deco_blanco", (0.86, 0.88, 0.90), 0.45, 0.1)
TELA = material("deco_tela", (0.20, 0.32, 0.45), 0.95)
TELA2 = material("deco_tela_clara", (0.74, 0.76, 0.80), 0.95)
CUERO = material("deco_cuero", (0.34, 0.16, 0.10), 0.7)
MADERA = material("deco_madera", (0.40, 0.26, 0.15), 0.8)
MADERA_CL = material("deco_madera_clara", (0.66, 0.50, 0.32), 0.8)
NARANJA = material("deco_naranja", (0.85, 0.42, 0.10), 0.6, 0.2)
ROJO = material("deco_rojo", (0.62, 0.12, 0.12), 0.7)
AMARILLO = material("deco_amarillo", (0.85, 0.68, 0.14), 0.6, 0.1)
LUZ = material("deco_luz", (1.0, 0.85, 0.55), 0.4, 0.0, (1.0, 0.72, 0.30), 6.0)
LUZ_CIAN = material("deco_luz_cian", (0.3, 0.9, 1.0), 0.3, 0.0, (0.15, 0.85, 0.95), 5.0)
LUZ_VERDE = material("deco_luz_verde", (0.3, 1.0, 0.5), 0.3, 0.0, (0.2, 1.0, 0.4), 4.0)
PANTALLA = material("deco_pantalla", (0.10, 0.55, 0.60), 0.3, 0.0, (0.15, 0.85, 0.95), 3.5)
VERDE = material("deco_verde", (0.16, 0.44, 0.20), 0.8)
VERDE2 = material("deco_verde_oscuro", (0.10, 0.30, 0.14), 0.8)
TIERRA = material("deco_tierra", (0.20, 0.13, 0.09), 1.0)
ALFOMBRA = material("deco_alfombra", (0.46, 0.14, 0.16), 1.0)
ALFOMBRA2 = material("deco_alfombra_borde", (0.15, 0.11, 0.13), 1.0)
DORADO = material("deco_dorado", (0.80, 0.62, 0.22), 0.4, 0.9)
LIBRO = [material("deco_libro%d" % i, c, 0.85) for i, c in enumerate([
    (0.55, 0.14, 0.14), (0.16, 0.30, 0.52), (0.80, 0.62, 0.20),
    (0.20, 0.42, 0.26), (0.85, 0.85, 0.82), (0.42, 0.22, 0.46)])]


# ============================ DORMITORIO ============================

def cama():
    p = Pieza([MADERA, BLANCO, TELA, METAL, LUZ_CIAN, TELA2])
    for sx in (-0.56, 0.56):
        for sy in (-1.0, 1.0):
            p.caja(sx, sy, 0.0, 0.09, 0.09, 0.15, 3)                  # patas
    p.caja(0, 0, 0.15, 1.22, 2.15, 0.16, 0)                          # somier
    p.caja(0, 0, 0.145, 1.0, 1.9, 0.01, 4)                           # luz bajo el somier
    p.caja(0, 0.02, 0.31, 1.12, 1.98, 0.22, 1)                       # colchon
    p.caja(0, 0.42, 0.53, 1.14, 1.20, 0.05, 2)                       # manta
    p.caja(0, -0.20, 0.53, 1.14, 0.16, 0.055, 5)                     # dobladillo
    for sx in (-0.29, 0.29):
        p.caja(sx, -0.78, 0.53, 0.50, 0.34, 0.11, 5)                 # almohadas
        p.caja(sx, -0.78, 0.64, 0.44, 0.28, 0.03, 5)
    p.caja(0, -1.14, 0.15, 1.30, 0.10, 1.00, 0)                      # cabecero
    p.caja(0, -1.14, 1.15, 1.38, 0.14, 0.07, 3)                      # remate
    for sx in (-0.42, 0, 0.42):
        p.caja(sx, -1.085, 0.55, 0.30, 0.02, 0.50, 3)                # paneles
    p.caja(0, 1.11, 0.15, 1.22, 0.07, 0.36, 0)                       # piecero
    return p.objeto("deco_cama")


def mesita():
    p = Pieza([MADERA, MADERA_CL, METAL, LUZ, TELA2])
    for sx in (-0.21, 0.21):
        for sy in (-0.18, 0.18):
            p.tubo((sx, sy, 0.0), (sx, sy, 0.13), 0.025, 0.03, 2)
    p.caja(0, 0, 0.12, 0.50, 0.44, 0.42, 0)
    p.caja(0, 0, 0.54, 0.56, 0.50, 0.03, 1)
    p.caja(0, 0.225, 0.36, 0.42, 0.02, 0.15, 1)                     # cajon alto
    p.caja(0, 0.225, 0.17, 0.42, 0.02, 0.15, 1)                     # cajon bajo
    p.caja(0, 0.24, 0.42, 0.14, 0.02, 0.025, 2)
    p.caja(0, 0.24, 0.23, 0.14, 0.02, 0.025, 2)
    # (sin adornos incrustados: lo que se ponga encima lo pone el jugador)
    return p.objeto("deco_mesita")


def armario():
    p = Pieza([METAL, CASCO, METAL_CL, LUZ_CIAN])
    for sx in (-0.48, 0.48):
        for sy in (-0.24, 0.24):
            p.caja(sx, sy, 0.0, 0.08, 0.08, 0.06, 0)
    p.caja(0, 0, 0.06, 1.10, 0.60, 1.98, 0)
    for sx in (-0.275, 0.275):
        p.caja(sx, 0.305, 0.12, 0.52, 0.02, 1.86, 1)                # puertas
        p.caja(sx, 0.31, 0.12, 0.42, 0.005, 0.34, 2)                # panel inferior
        p.caja(sx, 0.31, 1.55, 0.42, 0.005, 0.34, 2)                # panel superior
    p.caja(-0.04, 0.33, 0.85, 0.025, 0.03, 0.34, 2)
    p.caja(0.04, 0.33, 0.85, 0.025, 0.03, 0.34, 2)
    p.caja(0, 0.30, 2.0, 1.12, 0.04, 0.06, 0)                       # cornisa
    p.caja(0, 0.325, 1.995, 0.9, 0.006, 0.012, 3)                   # luz
    return p.objeto("deco_armario")


# ============================== SALON ==============================

def sofa():
    p = Pieza([TELA, METAL, TELA2, LUZ_CIAN])
    for sx in (-0.90, 0.90):
        for sy in (-0.38, 0.38):
            p.tubo((sx, sy, 0.0), (sx, sy, 0.13), 0.025, 0.035, 1)
    p.caja(0, 0, 0.11, 2.02, 0.92, 0.16, 1)                         # bastidor
    p.caja(0, 0, 0.105, 1.7, 0.7, 0.01, 3)                          # luz bajo el bastidor
    for sx in (-0.65, 0, 0.65):
        p.caja(sx, 0.04, 0.27, 0.61, 0.76, 0.17, 0)                 # cojines de asiento
        p.caja(sx, -0.33, 0.42, 0.61, 0.20, 0.42, 0)                # cojines de respaldo
    for sx in (-0.96, 0.96):
        p.caja(sx, 0, 0.11, 0.16, 0.92, 0.55, 2)                    # brazos
        p.caja(sx, 0, 0.66, 0.20, 0.92, 0.07, 2)
    p.caja(0, -0.44, 0.27, 2.02, 0.06, 0.60, 2)                     # trasera
    p.caja(-0.65, 0.05, 0.44, 0.40, 0.14, 0.32, 3)                  # cojin decorativo
    return p.objeto("deco_sofa")


def mesa():
    p = Pieza([MADERA, METAL, LUZ, METAL_CL])
    p.caja(0, 0, 0.72, 1.60, 0.90, 0.05, 0)
    p.caja(0, 0, 0.66, 1.46, 0.76, 0.06, 1)                         # faldon
    p.caja(0, 0, 0.771, 1.10, 0.16, 0.008, 3)                       # camino de mesa
    p.caja(0, 0.405, 0.771, 1.50, 0.012, 0.006, 2)                  # filo luminoso
    for sx in (-0.70, 0.70):
        for sy in (-0.35, 0.35):
            p.tubo((sx, sy, 0.0), (sx, sy, 0.72), 0.030, 0.045, 1)
    p.tubo((-0.70, 0, 0.18), (0.70, 0, 0.18), 0.02, 0.02, 1)
    # (sin adornos incrustados: lo que se ponga encima lo pone el jugador)
    return p.objeto("deco_mesa")


def silla():
    p = Pieza([TELA, METAL, MADERA_CL])
    for sx in (-0.19, 0.19):
        p.tubo((sx, 0.19, 0.0), (sx, 0.17, 0.44), 0.02, 0.028, 1)
        p.tubo((sx, -0.19, 0.0), (sx, -0.19, 0.44), 0.02, 0.028, 1)
    p.caja(0, 0, 0.42, 0.46, 0.46, 0.05, 1)
    p.caja(0, 0.005, 0.47, 0.44, 0.43, 0.06, 0)                     # cojin
    for sx in (-0.20, 0.20):
        p.tubo((sx, -0.21, 0.47), (sx, -0.23, 0.92), 0.018, 0.018, 1)
    p.caja(0, -0.225, 0.62, 0.46, 0.05, 0.22, 0)                    # respaldo
    p.caja(0, -0.23, 0.86, 0.46, 0.05, 0.05, 1)
    for sx in (-0.25, 0.25):
        p.caja(sx, 0.0, 0.66, 0.03, 0.36, 0.03, 2)                  # reposabrazos
        p.tubo((sx, 0.12, 0.47), (sx, 0.12, 0.66), 0.014, 0.014, 1)
    return p.objeto("deco_silla")


def taburete():
    p = Pieza([CUERO, METAL, METAL_CL])
    p.cil(0, 0, 0.66, 0.18, 0.20, 0.06, 0)
    p.cil(0, 0, 0.62, 0.16, 0.18, 0.04, 1)
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.4
        p.tubo((math.cos(a) * 0.05, math.sin(a) * 0.05, 0.62),
               (math.cos(a) * 0.20, math.sin(a) * 0.20, 0.0), 0.020, 0.018, 1)
    p.cil(0, 0, 0.26, 0.135, 0.135, 0.02, 2)
    return p.objeto("deco_taburete")


def estanteria():
    p = Pieza([METAL, NARANJA, CASCO, LUZ, TIERRA] + LIBRO)
    p.caja(-0.58, 0, 0.0, 0.05, 0.34, 2.00, 0)
    p.caja(0.58, 0, 0.0, 0.05, 0.34, 2.00, 0)
    p.caja(0, -0.16, 0.0, 1.20, 0.02, 2.00, 0)
    for z in (0.0, 0.44, 0.88, 1.32, 1.76, 1.97):
        p.caja(0, 0, z, 1.16, 0.34, 0.035, 0)
    p.caja(0, 0.17, 1.965, 1.16, 0.01, 0.035, 3)                    # filo luminoso
    # Libros: tandas de lomos de alto y grosor variables.
    x = -0.52
    fila = 0
    n = 0
    while fila < 3:
        z0 = (0.035, 0.475, 0.915)[fila]
        grosor = 0.03 + 0.012 * (n % 4)
        alto = 0.24 + 0.05 * ((n * 7) % 4)
        if x + grosor > 0.10 + 0.2 * fila:
            x = -0.52
            fila += 1
            continue
        p.caja(x + grosor / 2, 0.02, z0, grosor, 0.22, alto, 5 + (n % 6))
        x += grosor + 0.004
        n += 1
    p.caja(0.28, 0.02, 0.475, 0.34, 0.24, 0.22, 1)
    p.caja(0.30, 0.02, 0.915, 0.30, 0.24, 0.26, 2)
    p.caja(-0.30, 0.0, 1.355, 0.36, 0.26, 0.20, 1)
    p.cil(0.28, 0.0, 1.355, 0.09, 0.07, 0.12, 2)                    # maceta
    p.esfera(0.28, 0.0, 1.55, 0.10, 6)
    p.caja(0.05, 0.02, 1.795, 0.60, 0.24, 0.16, 2)
    return p.objeto("deco_estanteria")


def lampara():
    p = Pieza([METAL, LUZ, METAL_CL])
    p.cil(0, 0, 0.0, 0.22, 0.20, 0.03, 0)
    p.cil(0, 0, 0.03, 0.14, 0.05, 0.05, 2)
    p.tubo((0, 0, 0.08), (0, 0, 1.45), 0.020, 0.016, 0)
    p.esfera(0, 0, 0.75, 0.04, 2)
    p.cil(0, 0, 1.44, 0.13, 0.13, 0.02, 2)
    p.cil(0, 0, 1.46, 0.11, 0.21, 0.28, 1)
    p.cil(0, 0, 1.74, 0.20, 0.10, 0.02, 0)
    p.esfera(0, 0, 1.58, 0.06, 1)
    return p.objeto("deco_lampara")


def alfombra():
    p = Pieza([ALFOMBRA, ALFOMBRA2, DORADO, TELA2])
    p.caja(0, 0, 0.0, 2.40, 1.60, 0.012, 1)
    p.caja(0, 0, 0.012, 2.14, 1.34, 0.008, 0)
    p.caja(0, 0, 0.020, 1.70, 0.18, 0.004, 2)
    p.caja(0, 0.34, 0.020, 1.90, 0.03, 0.004, 2)
    p.caja(0, -0.34, 0.020, 1.90, 0.03, 0.004, 2)
    for sy in (-1, 1):
        for k in range(21):
            p.caja(-1.10 + k * 0.11, sy * 0.86, 0.0, 0.025, 0.12, 0.008, 3)
    return p.objeto("deco_alfombra")


def pantalla():
    p = Pieza([METAL, PANTALLA, LUZ_CIAN, CASCO])
    for sx in (-0.55, 0.55):
        p.caja(sx, -0.05, 0.0, 0.10, 0.60, 0.04, 0)
    p.caja(0, -0.05, 0.04, 0.12, 0.10, 0.92, 0)
    p.caja(0, -0.05, 0.96, 1.70, 0.05, 0.96, 0)                     # marco
    p.caja(0, -0.022, 1.00, 1.60, 0.01, 0.88, 1)                    # pantalla
    p.caja(0, -0.018, 1.00, 0.02, 0.005, 0.88, 3)
    p.caja(0, -0.018, 1.00, 1.60, 0.005, 0.02, 3)
    p.caja(0.70, -0.02, 0.965, 0.10, 0.006, 0.014, 2)               # testigo
    return p.objeto("deco_pantalla")


def holomesa():
    p = Pieza([METAL, CASCO, LUZ_CIAN, METAL_CL])
    p.cil(0, 0, 0.0, 0.38, 0.32, 0.08, 0)
    p.cil(0, 0, 0.08, 0.26, 0.16, 0.66, 1)
    p.cil(0, 0, 0.74, 0.40, 0.40, 0.05, 3)
    p.cil(0, 0, 0.79, 0.34, 0.34, 0.012, 2)                         # emisor
    p.esfera(0, 0, 1.18, 0.24, 2, lados=14, anillos=8)              # holograma
    for k in range(24):
        a = 2 * math.pi * k / 24
        p.caja(math.cos(a) * 0.34, math.sin(a) * 0.34, 1.17, 0.05, 0.02, 0.012, 2)
    for k in range(12):
        a = 2 * math.pi * k / 12 + 0.26
        p.caja(math.cos(a) * 0.25, math.sin(a) * 0.25, 0.83, 0.03, 0.03, 0.02, 2)
    for k in range(28):                                             # anillo orbital vertical
        a1, a2 = 2 * math.pi * k / 28, 2 * math.pi * (k + 1) / 28
        p.tubo((math.cos(a1) * 0.36, 0, 1.18 + math.sin(a1) * 0.36),
               (math.cos(a2) * 0.36, 0, 1.18 + math.sin(a2) * 0.36), 0.008, 0.008, 2, lados=4)
    return p.objeto("deco_holomesa")


def consola():
    p = Pieza([METAL, PANTALLA, CASCO, LUZ, LUZ_CIAN, LUZ_VERDE])
    p.caja(0, 0, 0.0, 0.90, 0.55, 0.92, 0)
    p.caja(0, 0.03, 0.92, 0.96, 0.62, 0.05, 2)                      # tapa
    # Pantalla inclinada hacia quien mira desde el frente (+Y).
    p.hexa([(-0.42, 0.14, 0.97), (0.42, 0.14, 0.97), (0.42, 0.30, 0.97), (-0.42, 0.30, 0.97),
            (-0.42, -0.20, 1.40), (0.42, -0.20, 1.40), (0.42, -0.12, 1.40), (-0.42, -0.12, 1.40)], 2)
    p.hexa([(-0.37, 0.15, 0.99), (0.37, 0.15, 0.99), (0.37, 0.31, 0.99), (-0.37, 0.31, 0.99),
            (-0.37, -0.16, 1.36), (0.37, -0.16, 1.36), (0.37, -0.08, 1.36), (-0.37, -0.08, 1.36)], 1)
    for i in range(3):
        for j in range(4):
            p.caja(-0.25 + j * 0.11, 0.17 - i * 0.055, 0.972, 0.07, 0.035, 0.012, 3 + (i + j) % 3)
    for k in range(6):
        p.caja(-0.26 + k * 0.10, 0.278, 0.20, 0.06, 0.01, 0.36, 2)  # rejillas
    p.caja(0.36, 0.278, 0.72, 0.05, 0.01, 0.05, 5)
    p.caja(0.28, 0.278, 0.72, 0.05, 0.01, 0.05, 3)
    return p.objeto("deco_consola")


def escritorio():
    p = Pieza([MADERA, METAL, MADERA_CL, PANTALLA, METAL_CL, LUZ])
    p.caja(0, 0, 0.72, 1.60, 0.75, 0.04, 2)
    p.caja(-0.62, 0, 0.0, 0.36, 0.66, 0.72, 0)                      # modulo de cajones
    for k in range(3):
        p.caja(-0.62, 0.335, 0.05 + k * 0.22, 0.32, 0.01, 0.19, 2)
        p.caja(-0.62, 0.345, 0.12 + k * 0.22, 0.12, 0.012, 0.02, 4)
    for sy in (-0.33, 0.33):
        p.tubo((0.72, sy, 0.0), (0.72, sy, 0.72), 0.025, 0.03, 1)
    p.caja(0.72, 0, 0.30, 0.03, 0.62, 0.03, 1)
    # (sin adornos incrustados: lo que se ponga encima lo pone el jugador)
    return p.objeto("deco_escritorio")


# ===================== ALMACENAJE / COCINA / TALLER =====================

def caja_carga():
    p = Pieza([CASCO, METAL, LUZ, NARANJA])
    p.caja(0, 0, 0.0, 1.00, 0.70, 0.70, 0)
    for sx in (-0.5, 0.5):
        for sy in (-0.35, 0.35):
            p.caja(sx, sy, 0.0, 0.07, 0.07, 0.72, 1)                # montantes
    p.caja(0, 0, 0.66, 1.05, 0.75, 0.05, 1)                         # tapa
    p.caja(0, 0.36, 0.30, 0.50, 0.012, 0.06, 2)                     # luz
    for sx in (-0.25, 0, 0.25):
        p.caja(sx, 0.355, 0.06, 0.03, 0.012, 0.52, 1)               # nervios
    for sx in (-0.5, 0.5):
        p.caja(sx * 1.06, 0, 0.30, 0.03, 0.30, 0.06, 1)             # asas laterales
    p.caja(0, 0.36, 0.52, 0.22, 0.012, 0.09, 3)                     # etiqueta
    return p.objeto("deco_caja")


def nevera():
    p = Pieza([BLANCO, METAL_CL, PANTALLA, LUZ_CIAN, METAL])
    for sx in (-0.32, 0.32):
        for sy in (-0.28, 0.28):
            p.caja(sx, sy, 0.0, 0.06, 0.06, 0.04, 4)
    p.caja(0, 0, 0.04, 0.80, 0.75, 1.80, 0)
    p.caja(0, 0.376, 1.00, 0.80, 0.004, 0.012, 4)                   # junta de puertas
    p.caja(0.30, 0.395, 1.10, 0.035, 0.035, 0.55, 1)                # asa
    p.caja(0.30, 0.395, 0.28, 0.035, 0.035, 0.45, 1)
    p.caja(0.0, 0.378, 1.50, 0.22, 0.006, 0.14, 2)                  # pantalla
    p.caja(-0.385, 0.20, 0.3, 0.012, 0.30, 1.4, 3)                  # luz lateral
    p.caja(0, 0, 1.84, 0.70, 0.60, 0.02, 4)                         # rejilla superior
    return p.objeto("deco_nevera")


def banco_trabajo():
    p = Pieza([MADERA, METAL, NARANJA, METAL_CL, LUZ, ROJO, AMARILLO])
    p.caja(0, 0, 0.86, 1.80, 0.72, 0.06, 0)
    for sx in (-0.85, 0.85):
        for sy in (-0.30, 0.30):
            p.caja(sx, sy, 0.0, 0.07, 0.07, 0.86, 1)
    p.caja(0, 0, 0.24, 1.72, 0.62, 0.03, 1)
    p.caja(-0.48, 0.0, 0.27, 0.56, 0.36, 0.24, 2)                   # caja de herramientas
    p.caja(-0.48, 0.19, 0.42, 0.20, 0.012, 0.04, 3)
    p.caja(0.15, 0.0, 0.27, 0.36, 0.30, 0.16, 1)
    p.caja(0, -0.35, 0.92, 1.76, 0.03, 0.85, 1)                     # panel trasero
    for k in range(7):                                              # herramientas colgadas
        x = -0.70 + k * 0.23
        p.caja(x, -0.32, 1.28, 0.03, 0.02, 0.32, 3)
        p.caja(x, -0.32, 1.56, 0.09, 0.02, 0.06, 3 if k % 2 else 5)
        p.caja(x, -0.32, 1.06, 0.05, 0.02, 0.10, 6 if k % 3 == 0 else 3)
    p.caja(-0.70, 0.22, 0.92, 0.16, 0.12, 0.12, 1)                  # tornillo de banco
    p.caja(-0.70, 0.30, 0.94, 0.16, 0.04, 0.08, 3)
    p.tubo((0.72, -0.28, 0.92), (0.72, -0.28, 1.45), 0.014, 0.014, 1)
    p.tubo((0.72, -0.28, 1.45), (0.55, -0.05, 1.50), 0.014, 0.014, 1)
    p.cil(0.55, -0.05, 1.42, 0.05, 0.09, 0.08, 4)                   # flexo de taller
    return p.objeto("deco_banco")


# ========================= PLANTAS Y ADORNOS =========================

def planta():
    p = Pieza([CASCO, TIERRA, VERDE, VERDE2])
    p.cil(0, 0, 0.0, 0.16, 0.24, 0.36, 0)
    p.cil(0, 0, 0.35, 0.26, 0.26, 0.04, 0)
    p.cil(0, 0, 0.39, 0.22, 0.22, 0.005, 1)
    for k in range(9):
        a = 2 * math.pi * k / 9
        p.lamina((math.cos(a) * 0.04, math.sin(a) * 0.04, 0.40),
                 (math.cos(a) * 0.55, math.sin(a) * 0.55, 0.85), 0.16, 0.60, 0.012,
                 2 + (k % 2), punta=0.12)
    for k in range(6):
        a = 2 * math.pi * k / 6 + 0.3
        p.lamina((math.cos(a) * 0.02, math.sin(a) * 0.02, 0.40),
                 (math.cos(a) * 0.22, math.sin(a) * 0.22, 1.0), 0.13, 0.78, 0.012,
                 3, punta=0.10)
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.9
        p.lamina((math.cos(a) * 0.03, math.sin(a) * 0.03, 0.40),
                 (math.cos(a) * 0.85, math.sin(a) * 0.85, 0.35), 0.15, 0.50, 0.010,
                 2, punta=0.15)
    return p.objeto("deco_planta")


def arbol():
    p = Pieza([CASCO, TIERRA, MADERA, VERDE, VERDE2])
    p.cil(0, 0, 0.0, 0.26, 0.36, 0.50, 0)
    p.cil(0, 0, 0.49, 0.38, 0.38, 0.05, 0)
    p.cil(0, 0, 0.54, 0.33, 0.33, 0.005, 1)
    p.tubo((0, 0, 0.54), (0.02, 0, 1.45), 0.06, 0.035, 2, lados=10)
    p.tubo((0.02, 0, 1.15), (0.34, 0.10, 1.52), 0.030, 0.018, 2)
    p.tubo((0.02, 0, 1.25), (-0.32, -0.08, 1.62), 0.030, 0.018, 2)
    p.tubo((0.02, 0, 1.40), (0.05, 0.28, 1.78), 0.025, 0.015, 2)
    for (x, y, z, r, mi) in ((0.02, 0.0, 1.85, 0.42, 3), (0.36, 0.10, 1.62, 0.30, 4),
                             (-0.34, -0.08, 1.72, 0.32, 3), (0.06, 0.30, 1.90, 0.28, 4),
                             (-0.10, -0.26, 1.60, 0.26, 4), (0.28, -0.22, 1.92, 0.26, 3),
                             (-0.30, 0.20, 1.95, 0.24, 4), (0.05, -0.05, 2.15, 0.26, 3)):
        p.esfera(x, y, z, r, mi, lados=12, anillos=7, achat=0.85)
    return p.objeto("deco_arbol")


def maqueta():
    p = Pieza([CASCO, BLANCO, METAL_CL, LUZ_CIAN, NARANJA, DORADO])
    p.cil(0, 0, 0.0, 0.32, 0.26, 0.80, 0)
    p.cil(0, 0, 0.80, 0.36, 0.36, 0.04, 5)
    p.caja(0, 0.26, 0.45, 0.24, 0.012, 0.12, 3)                     # placa
    p.tubo((0, 0, 0.84), (0, 0, 1.10), 0.025, 0.025, 2)
    # Nave en miniatura, morro hacia +Y. Se dibuja a escala 1 y se levanta
    # sobre el soporte: S agranda la maqueta, que a 0.3 se perdia.
    S = 1.7
    Z = 1.02

    def pt(x, y, z):
        return (x * S, y * S, Z + (z - 1.05) * S)

    p.hexa([pt(-0.07, -0.26, 1.05), pt(0.07, -0.26, 1.05), pt(0.02, 0.30, 1.08), pt(-0.02, 0.30, 1.08),
            pt(-0.07, -0.26, 1.17), pt(0.07, -0.26, 1.17), pt(0.02, 0.30, 1.12), pt(-0.02, 0.30, 1.12)], 1)
    for s in (-1, 1):
        p.hexa([pt(s * 0.07, -0.20, 1.10), pt(s * 0.30, -0.26, 1.10), pt(s * 0.30, -0.14, 1.10), pt(s * 0.06, 0.06, 1.10),
                pt(s * 0.07, -0.20, 1.12), pt(s * 0.30, -0.26, 1.12), pt(s * 0.30, -0.14, 1.12), pt(s * 0.06, 0.06, 1.12)], 2)
        p.caja(s * 0.30 * S, -0.24 * S, Z + 0.04 * S, 0.03 * S, 0.09 * S, 0.05 * S, 4)
        p.caja(s * 0.045 * S, -0.29 * S, Z + 0.03 * S, 0.05 * S, 0.05 * S, 0.06 * S, 3)
    p.caja(0, 0.02 * S, Z + 0.10 * S, 0.05 * S, 0.14 * S, 0.03 * S, 3)   # cabina
    return p.objeto("deco_maqueta")


# id, funcion, nombre, categoria
CATALOGO = [
    ("cama", cama, "Cama", "dormitorio"),
    ("mesita", mesita, "Mesita de noche", "dormitorio"),
    ("armario", armario, "Armario", "dormitorio"),
    ("sofa", sofa, "Sofá", "salon"),
    ("mesa", mesa, "Mesa", "salon"),
    ("silla", silla, "Silla", "salon"),
    ("taburete", taburete, "Taburete", "salon"),
    ("estanteria", estanteria, "Estantería", "salon"),
    ("lampara", lampara, "Lámpara de pie", "iluminacion"),
    ("alfombra", alfombra, "Alfombra", "salon"),
    ("pantalla", pantalla, "Pantalla mural", "tecnologia"),
    ("holomesa", holomesa, "Holomesa", "tecnologia"),
    ("consola", consola, "Consola", "tecnologia"),
    ("escritorio", escritorio, "Escritorio", "tecnologia"),
    ("caja", caja_carga, "Caja de carga", "almacenaje"),
    ("nevera", nevera, "Nevera", "cocina"),
    ("banco", banco_trabajo, "Banco de trabajo", "taller"),
    ("planta", planta, "Planta", "plantas"),
    ("arbol", arbol, "Árbol en maceta", "plantas"),
    ("maqueta", maqueta, "Maqueta de nave", "adornos"),
]

HERRAMIENTAS = os.path.normpath(os.path.join(os.path.dirname(MANIFIESTO), "..", "tools"))
for _extra in ("blender_decoracion_extra.py", "blender_decoracion_swg1.py",
               "blender_decoracion_swg2.py", "blender_decoracion_swg3.py",
               "blender_decoracion_swg4.py", "blender_decoracion_swg5.py", "blender_decoracion_swg6.py",
               "blender_decoracion_swg7.py",
               # Solo para el interior de las naves (ambito "nave").
               "blender_decoracion_nave1.py", "blender_decoracion_nave2.py",
               "blender_decoracion_nave3.py", "blender_decoracion_nave4.py",
               "blender_decoracion_nave5.py", "blender_decoracion_nave6.py",
               # Los asientos de pasaje de los viajeros (llevan plazas).
               "blender_decoracion_pasaje.py"):
    _ruta = os.path.join(HERRAMIENTAS, _extra)
    if os.path.exists(_ruta):
        exec(open(_ruta, encoding="utf-8").read(), globals())

# Limpieza previa para poder relanzar el script sin duplicar.
for ob in [o for o in bpy.data.objects if o.name.startswith("deco_")]:
    bpy.data.objects.remove(ob, do_unlink=True)

# SOLO_PREFIJOS = ("ps_",) antes del exec() rehace solo esas piezas y las
# mezcla en el catalogo que ya hay (sin reexportar las otras trescientas).
SOLO = tuple(globals().get("SOLO_PREFIJOS") or ())
if SOLO:
    CATALOGO = [e for e in CATALOGO if e[0].startswith(SOLO)]

objetos = []
manifiesto = []
for entrada in CATALOGO:
    id_, fn, nombre, categoria = entrada[:4]
    # Montaje: "suelo" (apoyado, por defecto) o "pared" (el fondo del
    # modelo, y=0, se pega al muro y el objeto conserva su altura).
    # Ambito: "interior" (por defecto), "exterior" o "ambos".
    montaje = entrada[4] if len(entrada) > 4 else "suelo"
    ambito = entrada[5] if len(entrada) > 5 else "interior"
    ob = fn()
    objetos.append(ob)
    xs = [v.co.x for v in ob.data.vertices]
    ys = [v.co.y for v in ob.data.vertices]
    zs = [v.co.z for v in ob.data.vertices]
    manifiesto.append({
        "id": id_,
        "nombre": nombre,
        "categoria": categoria,
        "montaje": montaje,
        "ambito": ambito,
        "modelo": "res://assets/decoracion/%s.glb" % id_,
        # Huella y alto reales, en metros. En Godot: ancho = X, fondo = Z.
        "ancho": round(max(xs) - min(xs), 3),
        "fondo": round(max(ys) - min(ys), 3),
        "alto": round(max(zs), 3),
        # Cota del punto mas bajo: 0 en lo que se apoya, mayor en lo colgado.
        "elevacion": round(min(zs), 3),
    })
    # Lo que no sale de la malla (asientos de pasaje: clase, plazas, manos, precio).
    if len(entrada) > 6:
        manifiesto[-1].update(entrada[6])

# Exportar cada uno por separado, en el origen.
exportados = []
for entrada, ob in zip(CATALOGO, objetos):
    id_ = entrada[0]
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    ruta = os.path.join(SALIDA, id_ + ".glb")
    try:
        bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB',
                                  use_selection=True, export_apply=True,
                                  export_yup=True)
        exportados.append(id_)
    except Exception as e:
        exportados.append("FALLO " + id_ + ": " + str(e))

if SOLO:
    with open(MANIFIESTO, encoding="utf-8") as f:
        previo = json.load(f)["objetos"]
    nuevos = {m["id"]: m for m in manifiesto}
    manifiesto = [nuevos.pop(m["id"], m) for m in previo] + list(nuevos.values())
with open(MANIFIESTO, "w", encoding="utf-8") as f:
    json.dump({"version": 1, "objetos": manifiesto}, f, ensure_ascii=False, indent=1)

# Cuadricula de muestra para verlos juntos (despues de exportar).
for i, ob in enumerate(objetos):
    fila, col = divmod(i, 10)
    ob.location = (col * 2.9, 9.6 - fila * 4.8, 0.0)

result = {"exportados": exportados, "n": len(objetos)}
