# KIT DE LOS PUEBLOS EXOTICOS: las piezas con que server/pueblos_exotico.js monta, de una semilla, cada
# puesto de carga de los planetas exoticos (familia 'exotico' de server/receta_planeta.js). Mismo sistema
# que el desierto, la nieve y el templado (tools/blender_pueblo_kit.py, _nieve_kit.py y _templado_kit.py,
# de los que se reutilizan G, objeto_blando, _une_materiales, exporta, perfil_capsula, rect_redondo, el
# peñasco facetado, el rover y unas cuantas piezas de atrezzo), con prefijo pe_ y su propia carpeta:
#   client/assets/pueblo_exotico/pe_<pieza>.glb  +  kit.json  (copia en server/pueblo_exotico_kit.json)
#
#   Con Blender abierto y el MCP:
#     ns = {"SOLO_CONSTRUIR": True}; exec(open(r"E:\naves mmo\tools\blender_pueblo_exotico_kit.py", encoding="utf-8").read(), ns)
#     ns["genera_todo"]()            # o ns["genera_solo"](["pe_modulo_a", ...]) / ns["construye_todo"](["..."])
#
# COORDENADAS: las de los otros kits. Ejes de GODOT (x, y arriba, z), metros, origen en el centro de la
# huella a ras de suelo y el FRENTE de cada pieza mirando a -Z. El generador gira en cualquier angulo.
#
# EL ESTILO (doce laminas del usuario, 17/10/2026): un PANTANO ALIENIGENA de noche, low-poly de colores
# saturados. Una isla de tierra con hierba entre canales de agua oscura; en medio, la plataforma de
# aterrizaje redonda con un anillo de luces ambar; alrededor, en corro, MODULOS prefabricados blancos de
# esquinas achaflanadas, con franjas y remates NARANJAS, ventanas calidas encendidas, puertas con
# escalerilla, respiraderos y antenas en el techo; algunos sobre PILOTES de madera con pasarelas de
# tablas que cruzan el agua; casetas de chapa oxidada con tuberias naranjas. La naturaleza manda: SETAS
# GIGANTES LUMINOSAS (cian, verde, morado, roja con lunares), corros de setas pequeñas encendidas,
# CIPRESES de pantano con raices en contrafuerte y MUSGO COLGANTE que brilla en verde, hongos de repisa
# encendidos en los troncos, pinos morados facetados, arboles paraguas, CRISTALES enormes que brillan,
# plantas rojas y turquesas, nenufares y juncos.
#
# ANCLAS: las de los otros kits (luz, baliza, luzbahia, terminal, mira, puestero, puerta, sala, abertura,
# vdentro, cable, humo).

import bpy
import json
import math
import os
import random
from mathutils import Vector

_T = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_pueblo_templado_kit.py", encoding="utf-8").read(), _T)
_D = _T["_D"]
material = _D["material"]
G = _D["G"]
MT = _D["MT"]
UNIDOS = _D["UNIDOS"]
exporta = _D["exporta"]
digito = _D["digito"]
digito_pared = _D["digito_pared"]
plato = _D["plato"]
rect_redondo = _T["rect_redondo"]
perfil_capsula = _T["perfil_capsula"]
peñasco = _T["peñasco"]
rover = _T["rover"]
muro_huecos = _T["muro_huecos"]
caja_madera = _D["caja_madera"]
barril = _D["barril"]
escalera_mano = _D["escalera_mano"]
anillo_perfil = _T["anillo_perfil"]
placa_solar = _T["placa_solar"]
barandilla = _T["barandilla"]
escalones = _T["escalones"]

SALIDA = r"E:\naves mmo\client\assets\pueblo_exotico"
SERVIDOR = r"E:\naves mmo\server\pueblo_exotico_kit.json"
os.makedirs(SALIDA, exist_ok=True)
_D["SALIDA"] = SALIDA

MT.update({
    # --- los modulos: blanco roto, gris de juntas, naranja de los remates
    "casco_e": material("pe_casco_e", (0.84, 0.82, 0.78), 0.5),
    "casco_e_gris": material("pe_casco_e_gris", (0.55, 0.56, 0.57), 0.55),
    "casco_e_osc": material("pe_casco_e_osc", (0.20, 0.21, 0.23), 0.6),
    "naranja_e": material("pe_naranja_e", (0.95, 0.40, 0.08), 0.5),
    "naranja_e_osc": material("pe_naranja_e_osc", (0.62, 0.24, 0.06), 0.55),
    "oxido_e": material("pe_oxido_e", (0.48, 0.30, 0.20), 0.95, 0.2),
    "oxido_e_claro": material("pe_oxido_e_claro", (0.62, 0.50, 0.40), 0.9, 0.2),
    "chapa_e": material("pe_chapa_e", (0.47, 0.47, 0.46), 0.6, 0.4),
    "pata_e": material("pe_pata_e", (0.24, 0.25, 0.27), 0.6, 0.4),
    # --- madera de pasarelas y pilotes (vieja y humeda)
    "tabla_e": material("pe_tabla_e", (0.36, 0.24, 0.15), 0.9),
    "tabla_e_osc": material("pe_tabla_e_osc", (0.22, 0.15, 0.10), 0.95),
    "tabla_e_clara": material("pe_tabla_e_clara", (0.48, 0.34, 0.22), 0.9),
    # --- la pista
    "pad_e": material("pe_pad_e", (0.17, 0.16, 0.17), 0.8),
    "pad_e_borde": material("pe_pad_e_borde", (0.40, 0.38, 0.37), 0.8),
    "pad_e_linea": material("pe_pad_e_linea", (0.72, 0.62, 0.42), 0.7),
    # --- naturaleza: tierra, hierba, troncos, copas, setas (lo que no brilla)
    "tierra_e": material("pe_tierra_e", (0.30, 0.22, 0.15), 1.0),
    "hierba_e": material("pe_hierba_e", (0.16, 0.36, 0.18), 0.95),
    "hierba_e_clara": material("pe_hierba_e_clara", (0.25, 0.48, 0.22), 0.95),
    "tronco_e": material("pe_tronco_e", (0.30, 0.20, 0.14), 0.95),
    "tronco_e_osc": material("pe_tronco_e_osc", (0.19, 0.13, 0.10), 0.95),
    "copa_e": material("pe_copa_e", (0.20, 0.30, 0.16), 0.9),
    "copa_e_osc": material("pe_copa_e_osc", (0.12, 0.20, 0.12), 0.9),
    "copa_e_clara": material("pe_copa_e_clara", (0.30, 0.40, 0.20), 0.9),
    "musgo_e": material("pe_musgo_e", (0.22, 0.42, 0.14), 0.95),
    "morado": material("pe_morado", (0.30, 0.16, 0.42), 0.9),
    "morado_osc": material("pe_morado_osc", (0.18, 0.09, 0.28), 0.9),
    "morado_claro": material("pe_morado_claro", (0.44, 0.26, 0.58), 0.9),
    "pie_seta": material("pe_pie_seta", (0.80, 0.84, 0.82), 0.7),
    "pie_seta_osc": material("pe_pie_seta_osc", (0.55, 0.62, 0.62), 0.75),
    "seta_cian": material("pe_seta_cian", (0.10, 0.36, 0.52), 0.6),
    "seta_verde": material("pe_seta_verde", (0.14, 0.42, 0.30), 0.6),
    "seta_morada": material("pe_seta_morada", (0.36, 0.20, 0.55), 0.6),
    "seta_roja": material("pe_seta_roja", (0.62, 0.10, 0.10), 0.6),
    "seta_naranja": material("pe_seta_naranja", (0.85, 0.42, 0.12), 0.6),
    "planta_roja": material("pe_planta_roja", (0.55, 0.08, 0.14), 0.85),
    "planta_turquesa": material("pe_planta_turquesa", (0.10, 0.48, 0.46), 0.85),
    "planta_azul": material("pe_planta_azul", (0.22, 0.26, 0.60), 0.85),
    "nenufar": material("pe_nenufar", (0.20, 0.34, 0.18), 0.8),
    "roca_e": material("pe_roca_e", (0.34, 0.33, 0.36), 0.95),
    "roca_e_osc": material("pe_roca_e_osc", (0.22, 0.22, 0.25), 0.95),
    "barro_e": material("pe_barro_e", (0.17, 0.13, 0.10), 0.9),
    "fondo_e": material("pe_fondo_e", (0.02, 0.04, 0.05), 0.9),
    # el agua de las charcas: oscura y brillante (su propio material, para que refleje)
    "agua_e": material("pe_agua_e", (0.03, 0.09, 0.14), 0.04, 0.2),
    # --- lo que brilla (su propio material: no pasa al color de vertice)
    "ventana_e": material("pe_ventana_e", (1.0, 0.72, 0.38), 0.4, 0.0, (1.0, 0.62, 0.28), 1.8),
    "luz_ambar_e": material("pe_luz_ambar_e", (1.0, 0.72, 0.36), 0.4, 0.0, (1.0, 0.60, 0.22), 5.0),
    "anillo_e": material("pe_anillo_e", (1.0, 0.66, 0.30), 0.4, 0.0, (1.0, 0.52, 0.16), 3.5),
    "luz_cian_e": material("pe_luz_cian_e", (0.40, 1.0, 0.95), 0.4, 0.0, (0.25, 0.95, 0.90), 4.0),
    "luz_verde_e": material("pe_luz_verde_e", (0.40, 1.0, 0.45), 0.4, 0.0, (0.30, 1.0, 0.35), 4.0),
    "brillo_cian": material("pe_brillo_cian", (0.45, 0.95, 1.0), 0.5, 0.0, (0.25, 0.85, 1.0), 2.2),
    "brillo_verde": material("pe_brillo_verde", (0.55, 1.0, 0.55), 0.5, 0.0, (0.35, 1.0, 0.40), 2.0),
    "brillo_morado": material("pe_brillo_morado", (0.80, 0.55, 1.0), 0.5, 0.0, (0.70, 0.35, 1.0), 2.2),
    "brillo_rosa": material("pe_brillo_rosa", (1.0, 0.60, 0.80), 0.5, 0.0, (1.0, 0.40, 0.70), 2.0),
    "brillo_naranja": material("pe_brillo_naranja", (1.0, 0.70, 0.35), 0.5, 0.0, (1.0, 0.55, 0.18), 2.2),
    "brillo_blanco": material("pe_brillo_blanco", (0.95, 1.0, 0.95), 0.5, 0.0, (0.85, 1.0, 0.90), 1.8),
    "musgo_luz": material("pe_musgo_luz", (0.55, 0.95, 0.35), 0.6, 0.0, (0.45, 1.0, 0.25), 1.4),
    "cristal_e_cian": material("pe_cristal_e_cian", (0.50, 0.95, 0.95), 0.15, 0.0, (0.30, 0.90, 0.85), 1.2, 0.8),
    "cristal_e_blanco": material("pe_cristal_e_blanco", (0.85, 0.92, 1.0), 0.15, 0.0, (0.60, 0.75, 0.95), 0.9, 0.8),
    "cristal_e_verde": material("pe_cristal_e_verde", (0.75, 1.0, 0.55), 0.15, 0.0, (0.60, 1.0, 0.40), 1.2, 0.8),
    "cristal_mod": material("pe_cristal_mod", (0.55, 0.75, 0.80), 0.05, 0.0, (0.80, 0.62, 0.40), 0.5, 0.55),
})

# Al color de vertice (factor de albedo, suciedad: aqui es el BARRO del pantano que se pega abajo).
UNIDOS.update({
    "casco_e": (0.74, 0.3), "casco_e_gris": (0.8, 0.3), "casco_e_osc": (1.0, 0.2), "naranja_e": (0.8, 0.25),
    "naranja_e_osc": (0.85, 0.25), "oxido_e": (0.9, 0.35), "oxido_e_claro": (0.85, 0.35), "chapa_e": (0.85, 0.3),
    "pata_e": (1.0, 0.4), "tabla_e": (0.95, 0.35), "tabla_e_osc": (1.0, 0.35), "tabla_e_clara": (0.9, 0.35),
    "pad_e": (1.0, 0.1), "pad_e_borde": (0.85, 0.2), "pad_e_linea": (0.8, 0.2),
    "tierra_e": (0.9, 0.3), "hierba_e": (0.95, 0.05), "hierba_e_clara": (0.9, 0.05),
    "tronco_e": (0.95, 0.2), "tronco_e_osc": (1.0, 0.2), "copa_e": (1.0, 0.0), "copa_e_osc": (1.0, 0.0),
    "copa_e_clara": (0.95, 0.0), "musgo_e": (0.95, 0.05), "morado": (0.95, 0.0), "morado_osc": (1.0, 0.0),
    "morado_claro": (0.9, 0.0), "pie_seta": (0.74, 0.1), "pie_seta_osc": (0.8, 0.15), "seta_cian": (0.9, 0.0),
    "seta_verde": (0.9, 0.0), "seta_morada": (0.9, 0.0), "seta_roja": (0.85, 0.0), "seta_naranja": (0.8, 0.0),
    "planta_roja": (0.9, 0.0), "planta_turquesa": (0.9, 0.0), "planta_azul": (0.9, 0.0), "nenufar": (0.95, 0.0),
    "roca_e": (0.9, 0.3), "roca_e_osc": (1.0, 0.3), "barro_e": (1.0, 0.1), "fondo_e": (1.0, 0.0),
})
# Aristas blandas: los cascos blancos y naranjas de los modulos (las laminas los pintan muy redondos).
_D["ADOBE"] = {"casco_e", "casco_e_gris", "naranja_e"}
_D["MAT_UNIDO"] = material("pe_unido", (1.0, 1.0, 1.0), 0.8)
MAT_EXTERIOR = _D["MAT_UNIDO"]

COLISIONES = _D["COLISIONES"]
ANCLAS = _D["ANCLAS"]
HUELLAS = _D["HUELLAS"]
ALTURAS = _D["ALTURAS"]
for _t in (COLISIONES, ANCLAS, HUELLAS, ALTURAS):
    _t.clear()

PI = math.pi
BRILLOS = ("brillo_cian", "brillo_verde", "brillo_morado", "brillo_rosa")


def rq(x, z, lado):
    for _ in range(lado % 4):
        x, z = -z, x
    return x, z


# ============================================================ primitivas

def perfil_chaflan(w, h, ch, base=0.0, chb=0.25):
    """Seccion de los modulos de las laminas: rectangulo de w x (h-base) con las esquinas de ARRIBA
    achaflanadas a 45 grados (ch) y un chaflan corto abajo (chb). Puntos (x, y) antihorarios."""
    return [(-w / 2 + chb, base), (w / 2 - chb, base), (w / 2, base + chb), (w / 2, h - ch),
            (w / 2 - ch, h), (-w / 2 + ch, h), (-w / 2, h - ch), (-w / 2, base + chb)]


def faceta(g, cx, cy, cz, sx, sy, sz, semilla, k, k2=None, k3=None, sub=1, techo=0.35):
    """Bola facetada (copas, sombreros de seta, rocas): el peñasco de la nieve con tres colores."""
    peñasco(g, cx, cy, cz, sx, sy, sz, semilla, k_lado=k, k_techo=(k2 or k), k_bajo=(k3 or k), sub=sub,
            techo_desde=techo)


def disco(g, cx, cy, cz, r, grosor, k, lados=10, k_bajo=None, giro=0.0):
    """Disco facetado horizontal (las copas planas de los cipreses y de los arboles paraguas): prisma de
    `lados` lados con el canto biselado y la cara de abajo de otro color."""
    p = g.p
    b = len(p.v)
    a = random.Random(int(cx * 97 + cz * 31 + r * 7) & 0xffff)
    rs = [r * a.uniform(0.86, 1.08) for _ in range(lados)]
    ys = [a.uniform(-0.08, 0.08) * r for _ in range(lados)]
    capas = ((0.0, 0.92), (grosor * 0.35, 1.0), (grosor, 0.78))
    for (dy, f) in capas:
        for j in range(lados):
            t = giro + 2 * PI * j / lados
            p.v.append(g._v(cx + math.cos(t) * rs[j] * f, cy + dy + ys[j] * (0.5 if dy == 0 else 1.0), cz + math.sin(t) * rs[j] * f))
    kb = g.i(k_bajo or k)
    kk = g.i(k)
    p.f.append(([b + j for j in range(lados - 1, -1, -1)], kb))
    p.f.append(([b + 2 * lados + j for j in range(lados)], kk))
    for c in range(2):
        for j in range(lados):
            j2 = (j + 1) % lados
            i0, i1 = b + c * lados, b + (c + 1) * lados
            p.f.append(([i0 + j, i0 + j2, i1 + j2, i1 + j], kb if c == 0 else kk))


def cinta(g, pts, ancho, k):
    """Tira plana de quads que sigue una polilinea casi vertical (musgo colgante): cada tramo, de cara
    al exterior del arbol; por las dos caras (dos quads)."""
    p = g.p
    for i in range(len(pts) - 1):
        A, B = Vector(pts[i]), Vector(pts[i + 1])
        d = B - A
        lado = Vector((d.z, 0.0, -d.x)) if abs(d.x) + abs(d.z) > 1e-4 else Vector((1.0, 0.0, 0.0))
        lado.normalize()
        wa = ancho * (1.0 - i / len(pts) * 0.7)
        wb = ancho * (1.0 - (i + 1) / len(pts) * 0.7)
        q = [A - lado * wa, A + lado * wa, B + lado * wb, B - lado * wb]
        b = len(p.v)
        for v in q:
            p.v.append(g._v(v.x, v.y, v.z))
        p.f.append(([b, b + 1, b + 2, b + 3], g.i(k)))
        p.f.append(([b + 3, b + 2, b + 1, b], g.i(k)))


def hoja_plana(g, base, dirx, dirz, largo, ancho, alza, k, curva=0.35):
    """Hoja lanceolada en 3 tramos que sale de `base` hacia (dirx, dirz), sube `alza` y se dobla."""
    p = g.p
    d = Vector((dirx, 0.0, dirz)).normalized()
    n = Vector((-d.z, 0.0, d.x))
    pts = []
    for i, (t, w) in enumerate(((0.0, 0.15), (0.35, 1.0), (0.7, 0.75), (1.0, 0.0))):
        c = Vector(base) + d * largo * t + Vector((0.0, alza * math.sin(t * PI * (1.0 - curva * 0.5)) + alza * t * 0.3, 0.0))
        pts.append((c - n * ancho * w * 0.5, c + n * ancho * w * 0.5))
    for i in range(3):
        a0, a1 = pts[i]
        b0, b1 = pts[i + 1]
        b = len(p.v)
        for v in (a0, a1, b1, b0):
            p.v.append(g._v(v.x, v.y, v.z))
        p.f.append(([b, b + 1, b + 2, b + 3], g.i(k)))
        p.f.append(([b + 3, b + 2, b + 1, b], g.i(k)))


def ventana_e(g, x, y, zw, w=1.0, h=0.75, k="ventana_e", marco="casco_e_osc", luz=True):
    """Ventana de modulo: marco oscuro de esquinas redondas, cristal calido hundido y un pelo de
    alfeizar naranja. Fachada en z = zw mirando a -Z."""
    g.placa(rect_redondo(x, y, w + 0.18, h + 0.18, 0.14), zw + 0.02, zw - 0.06, marco)
    g.placa(rect_redondo(x, y, w, h, 0.1), zw - 0.055, zw - 0.07, k)
    g.caja(x - 0.012, x + 0.012, y - h / 2, y + h / 2, zw - 0.085, zw - 0.065, marco)
    g.caja(x - w / 2 - 0.08, x + w / 2 + 0.08, y - h / 2 - 0.15, y - h / 2 - 0.09, zw - 0.12, zw, "naranja_e")


def puerta_e(g, x, y0, zw, w=1.05, h=2.1):
    """Puerta de modulo: marco naranja, hoja gris con ventanuco calido, tirador, y la luz encima."""
    g.placa(rect_redondo(x, y0 + h / 2, w + 0.3, h + 0.25, 0.16), zw + 0.02, zw - 0.07, "naranja_e")
    g.placa(rect_redondo(x, y0 + h / 2 - 0.02, w, h - 0.06, 0.1), zw - 0.03, zw - 0.085, "casco_e_gris")
    g.placa(rect_redondo(x, y0 + h - 0.5, w * 0.5, 0.4, 0.08), zw - 0.085, zw - 0.095, "ventana_e")
    g.caja(x + w / 2 - 0.18, x + w / 2 - 0.1, y0 + 0.95, y0 + 1.15, zw - 0.13, zw - 0.08, "chapa_e")
    g.caja(x - 0.4, x + 0.4, y0 + h + 0.25, y0 + h + 0.36, zw - 0.25, zw, "casco_e_osc")
    g.caja(x - 0.34, x + 0.34, y0 + h + 0.235, y0 + h + 0.25, zw - 0.23, zw - 0.02, "luz_ambar_e")


def escalerilla(g, x, zw, y0, ancho=1.1, k="pata_e"):
    """Escalerilla de rejilla de 2-3 peldaños que baja del suelo del modulo (y0) hacia -Z."""
    n = max(1, int(y0 / 0.22))
    for i in range(n):
        y = y0 - (i + 1) * y0 / (n + 1)
        za, zb = zw - 0.3 * (i + 1), zw - 0.3 * i
        g.caja(x - ancho / 2, x + ancho / 2, y - 0.05, y, za, zb, k)
    for s in (-1, 1):
        g.hexa([(x + s * ancho / 2 - 0.04, 0.0, zw - 0.3 * (n + 0.2)), (x + s * ancho / 2 + 0.04, 0.0, zw - 0.3 * (n + 0.2)),
                (x + s * ancho / 2 + 0.04, 0.0, zw - 0.25 * (n + 0.2)), (x + s * ancho / 2 - 0.04, 0.0, zw - 0.25 * (n + 0.2)),
                (x + s * ancho / 2 - 0.04, y0, zw), (x + s * ancho / 2 + 0.04, y0, zw),
                (x + s * ancho / 2 + 0.04, y0, zw + 0.05), (x + s * ancho / 2 - 0.04, y0, zw + 0.05)], k)
        g.tubo((x + s * ancho / 2, y0 + 0.9, zw), (x + s * ancho / 2, 0.85, zw - 0.3 * n), 0.03, "naranja_e", lados=5)


# ============================================================ modulos (laminas 6, 8, 11, 12)

MOD_W = 4.4     # fondo (z)
MOD_H = 3.1     # alto del casco
MOD_Y0 = 0.55   # el suelo del modulo, sobre patas


def modulo_casco_e(g, x0, x1, semilla, puertas=(), ventanas=True, remate=True, banda=True, W=MOD_W, H=MOD_H, y0=MOD_Y0, saltar=()):
    """El casco de un modulo a lo largo de x (de x0 a x1): seccion achaflanada extruida, testas
    naranjas hundidas con una rejilla, FRANJA naranja baja y costura gris alta, ventanas calidas en las
    dos caras largas (dejando sitio a las puertas), patas con zapata. El frente es -Z."""
    a = random.Random(semilla)
    L = x1 - x0
    yt = y0 + H
    per = perfil_chaflan(W, yt, 0.75, base=y0)
    # el casco: el perfil (z, y) extruido en x; placa() extruye en z, asi que se gira un cuarto
    g.push((x0 + x1) / 2, 0, 0, 1)
    g.placa([(-pz, py) for (pz, py) in per], -L / 2 + 0.16, L / 2 - 0.16, "casco_e")
    # testas: tapa naranja hundida, marco blanco y rejilla
    tapa = perfil_chaflan(W - 0.34, yt - 0.17, 0.6, base=y0 + 0.17, chb=0.18)
    g.placa([(-pz, py) for (pz, py) in per], -L / 2, -L / 2 + 0.16, "casco_e")
    g.placa([(-pz, py) for (pz, py) in per], L / 2 - 0.16, L / 2, "casco_e")
    if remate:
        g.placa([(-pz, py) for (pz, py) in tapa], -L / 2 - 0.05, -L / 2 + 0.02, "naranja_e")
        g.placa([(-pz, py) for (pz, py) in tapa], L / 2 - 0.02, L / 2 + 0.05, "naranja_e")
    # aros de union (cada ~3 m un anillo un pelo mas gordo, gris)
    nseg = max(1, int(round(L / 3.2)))
    for k in range(1, nseg):
        zz = -L / 2 + k * L / nseg
        g.placa([(-pz * 1.012, y0 + (py - y0) * 1.012) for (pz, py) in per], zz - 0.07, zz + 0.07, "casco_e_gris")
    g.pop()
    g.solido(x0, x1, 0.0, yt, -W / 2, W / 2)
    # rejillas en las testas
    for (xx, lado) in ((x0 - 0.05, 3), (x1 + 0.05, 1)):
        g.push(xx, 0, 0, lado)
        for k in range(5):
            y = y0 + 1.5 + k * 0.16
            g.caja(-0.55, 0.55, y, y + 0.07, -0.02, 0.02, "casco_e_osc")
        g.pop()
    # franja naranja baja y costura gris alta, en las dos caras largas
    for s in (-1, 1):
        z = s * W / 2
        if banda:
            g.caja(x0 + 0.2, x1 - 0.2, y0 + 0.22, y0 + 0.5, z - 0.035, z + 0.035, "naranja_e")
        g.caja(x0 + 0.2, x1 - 0.2, yt - 0.86, yt - 0.8, z - 0.03, z + 0.03, "casco_e_gris")
        g.caja(x0 + 0.2, x1 - 0.2, y0 + 0.02, y0 + 0.16, z - 0.04, z + 0.04, "casco_e_osc")
    # patas: perfiles oscuros con zapata, y un faldon
    xs = [x0 + 0.5 + i * (L - 1.0) / max(1, int(L / 2.6)) for i in range(int(L / 2.6) + 1)]
    for xx in xs:
        for s in (-1, 1):
            z = s * (W / 2 - 0.55)
            g.caja(xx - 0.09, xx + 0.09, -0.4, y0, z - 0.09, z + 0.09, "pata_e")
            g.caja(xx - 0.24, xx + 0.24, -0.05, 0.05, z - 0.24, z + 0.24, "pata_e")
    g.caja(x0 + 0.3, x1 - 0.3, y0 - 0.12, y0, -W / 2 + 0.4, W / 2 - 0.4, "pata_e")
    # ventanas
    if ventanas:
        yv = y0 + 1.5
        for (lado, zw) in ((0, -W / 2), (2, -W / 2)):
            g.push(0, 0, 0, lado)
            x = (x0 if lado == 0 else -x1) + 1.15
            xf = (x1 if lado == 0 else -x0) - 1.0
            while x < xf:
                xr = x if lado == 0 else -x
                if lado == 2 or all(abs(xr - px) > 1.35 for px in tuple(puertas) + tuple(saltar)):
                    if a.random() < 0.92:
                        ventana_e(g, x, yv, zw, w=a.choice((1.0, 1.15, 0.8)), h=0.72)
                x += a.uniform(1.75, 2.1)
            g.pop()
    # puertas con escalerilla
    for px in puertas:
        puerta_e(g, px, y0, -W / 2)
        escalerilla(g, px, -W / 2, y0)
        g.ancla("luz", px, y0 + 2.2, -W / 2 - 0.7, 1.0, 0.68, 0.38, 6.5)
        g.ancla("puerta", px, 0.0, -W / 2 - 1.1, 0)
    return yt


def techo_e(g, x0, x1, yt, a, que=("respiradero", "equipo", "antena", "baliza"), W=MOD_W):
    """Lo de encima de un modulo (laminas 8 y 12): respiradero con vaho, caja de aire acondicionado con
    ventilador, antena, baliza ambar, una placa solar y cables."""
    L = x1 - x0
    ytt = yt
    if "respiradero" in que:
        x = a.uniform(x0 + 1.0, x0 + L * 0.4)
        g.cil(x, ytt - 0.1, 0.4, 0.3, 0.28, 0.45, "casco_e_gris", lados=10)
        g.cil(x, ytt + 0.35, 0.4, 0.36, 0.36, 0.07, "casco_e_osc", lados=10)
        g.ancla("humo", x, ytt + 0.5, 0.4)
    if "equipo" in que:
        x = a.uniform(x0 + L * 0.5, x1 - 1.1)
        g.caja(x - 0.6, x + 0.6, ytt - 0.05, ytt + 0.62, -0.75, 0.25, "casco_e_gris")
        g.cil(x, ytt + 0.62, -0.25, 0.38, 0.38, 0.03, "casco_e_osc", lados=12)
        for k in range(3):
            t = k * 2 * PI / 3
            g.caja(x - 0.04, x + 0.04, ytt + 0.65, ytt + 0.67, -0.25 - 0.3, -0.25 + 0.3, "chapa_e")
        g.caja(x - 0.62, x + 0.62, ytt + 0.6, ytt + 0.64, -0.77, 0.27, "naranja_e")
    if "antena" in que:
        x = a.uniform(x0 + 0.6, x1 - 0.6)
        g.cil(x, ytt - 0.1, 1.0, 0.05, 0.025, 2.2, "pata_e", lados=5)
        g.cil(x, ytt + 2.05, 1.0, 0.06, 0.06, 0.08, "luz_roja", lados=6)
    if "parabolica" in que:
        x = a.uniform(x0 + 0.8, x1 - 0.8)
        g.cil(x, ytt - 0.05, 1.1, 0.06, 0.06, 0.6, "pata_e", lados=6)
        plato(g, (x, ytt + 0.85, 1.0), (0.3, 0.6, -0.7), 0.55, 0.16, "casco_e", lados=14, anillos=3)
    if "solar" in que:
        placa_solar(g, (x0 + x1) / 2 + a.uniform(-0.5, 0.5), ytt - 0.1, 0.2, min(L - 2.0, 3.2), 1.4, 0.38)
    if "baliza" in que:
        x = x0 + 0.6
        g.cil(x, ytt - 0.1, -1.2, 0.14, 0.14, 0.12, "casco_e_osc", lados=8)
        g.cil(x, ytt + 0.02, -1.2, 0.1, 0.08, 0.14, "luz_ambar_e", lados=8)


def modulo(nombre, L, semilla, puertas=(0.0,), que=("respiradero", "equipo", "antena", "baliza"), deposito=True):
    """Modulo prefabricado de las laminas: casco blanco achaflanado con remates naranjas, ventanas
    calidas, puerta con escalerilla y trastos encima; a veces un deposito o unos bidones al costado."""
    g = G(semilla)
    a = g.azar
    yt = modulo_casco_e(g, -L / 2, L / 2, semilla, puertas=puertas)
    techo_e(g, -L / 2, L / 2, yt, a, que)
    if deposito and a.random() < 0.7:
        s = a.choice((-1, 1))
        x = s * (L / 2 + 0.6)
        g.cil(x, 0.0, 0.6, 0.4, 0.4, 1.3, a.choice(("casco_e", "naranja_e")), lados=10, solido=True)
        g.cil(x, 1.3, 0.6, 0.42, 0.2, 0.12, "casco_e_gris", lados=10)
        g.cil(x, 0.35, 0.6, 0.42, 0.42, 0.06, "casco_e_osc", lados=10)
        g.tubo((x, 1.0, 0.6), (s * (L / 2 + 0.02), 1.6, 0.6), 0.05, "naranja_e", lados=5)
    # caja electrica con luz verde junto a la puerta y numero del modulo
    px = puertas[0] if puertas else 0.0
    xs = px + (1.0 if px < L / 2 - 1.6 else -1.0)
    g.caja(xs - 0.22, xs + 0.22, MOD_Y0 + 0.9, MOD_Y0 + 1.5, -MOD_W / 2 - 0.12, -MOD_W / 2, "casco_e_gris")
    g.caja(xs - 0.06, xs + 0.06, MOD_Y0 + 1.32, MOD_Y0 + 1.4, -MOD_W / 2 - 0.13, -MOD_W / 2 - 0.12, "luz_verde_e")
    g.ancla("cable", -L / 2 + 0.4, yt - 0.3, -MOD_W / 2)
    g.ancla("cable", L / 2 - 0.4, yt - 0.3, -MOD_W / 2)
    return g.objeto(nombre, (L + 1.6, MOD_W + 2.2), yt + 2.2, bisel=0.1)


def modulo_doble(nombre, semilla):
    """Dos modulos unidos por un TUBO CORTO de esclusa (laminas 6 y 11): el de la izquierda con la
    puerta, el de la derecha mas largo con trastos; el tubo con su ventanuco redondo."""
    g = G(semilla)
    a = g.azar
    yt = modulo_casco_e(g, -6.4, -1.4, semilla, puertas=(-3.9,))
    modulo_casco_e(g, 1.4, 7.4, semilla + 1, puertas=())
    techo_e(g, -6.4, -1.4, yt, a, ("respiradero", "baliza"))
    techo_e(g, 1.4, 7.4, yt, a, ("equipo", "antena", "solar"))
    # esclusa: octogono achaflanado mas bajo, gris claro con aros naranjas
    per = perfil_chaflan(2.8, MOD_Y0 + 2.5, 0.55, base=MOD_Y0 + 0.1)
    g.push(0.0, 0, 0, 1)
    g.placa([(-pz, py) for (pz, py) in per], -1.55, 1.55, "casco_e_gris")
    for zz in (-1.1, 1.1):
        g.placa([(-pz * 1.04, MOD_Y0 + 0.1 + (py - MOD_Y0 - 0.1) * 1.04) for (pz, py) in per], zz - 0.09, zz + 0.09, "naranja_e")
    g.pop()
    g.solido(-1.5, 1.5, 0.0, MOD_Y0 + 2.5, -1.4, 1.4)
    for s in (-1, 1):
        g.push(0, 0, 0, 0 if s < 0 else 2)
        g.cil(0.0, MOD_Y0 + 1.25, -1.43, 0.36, 0.36, 0.06, "casco_e_osc", lados=12)
        g.p  # (el ventanuco redondo se hace con una placa)
        pts = [(math.cos(2 * PI * j / 12) * 0.28, MOD_Y0 + 1.45 + math.sin(2 * PI * j / 12) * 0.28) for j in range(12)]
        g.placa(pts, -1.4, -1.45, "ventana_e")
        g.pop()
    g.ancla("cable", -6.0, yt - 0.3, -MOD_W / 2)
    g.ancla("cable", 7.0, yt - 0.3, -MOD_W / 2)
    return g.objeto(nombre, (15.4, MOD_W + 2.2), yt + 2.2, bisel=0.1)


def modulo_cristal(nombre, semilla):
    """Modulo de estar con la fachada de CRISTAL (lamina 9): marco naranja en arco achaflanado, paños
    de cristal calido con montantes, por dentro un banco y una mesa que se ven, y la puerta en la testa."""
    g = G(semilla)
    a = g.azar
    L = 8.0
    W, y0 = MOD_W, MOD_Y0
    yt = modulo_casco_e(g, -L / 2, L / 2, semilla, puertas=(), ventanas=False)
    # el frente: se vacia con un cristal grande (por fuera del casco, un pelo)
    zw = -W / 2 - 0.02
    g.caja(-L / 2 + 0.6, L / 2 - 0.6, y0 + 0.55, yt - 0.95, zw - 0.02, zw + 0.02, "cristal_mod")
    for k in range(5):
        x = -L / 2 + 0.6 + k * (L - 1.2) / 4
        g.caja(x - 0.07, x + 0.07, y0 + 0.5, yt - 0.9, zw - 0.1, zw + 0.02, "naranja_e")
    for y in (y0 + 0.5, yt - 0.95, y0 + 1.45):
        g.caja(-L / 2 + 0.55, L / 2 - 0.55, y - 0.06, y + 0.06, zw - 0.1, zw + 0.02, "naranja_e")
    # dentro: banco corrido, mesa y lampara (se ven por el cristal)
    g.caja(-L / 2 + 0.8, L / 2 - 0.8, y0, y0 + 0.45, W / 2 - 1.1, W / 2 - 0.3, "naranja_e_osc")
    g.caja(-L / 2 + 0.8, L / 2 - 0.8, y0 + 0.45, y0 + 1.0, W / 2 - 0.5, W / 2 - 0.3, "naranja_e_osc")
    g.caja(-1.2, 1.2, y0 + 0.7, y0 + 0.78, -0.3, 0.6, "tabla_e_clara")
    g.cil(0.0, y0, 0.15, 0.08, 0.08, 0.7, "pata_e", lados=6)
    g.cil(0.0, yt - 0.9, 0.0, 0.3, 0.12, 0.25, "ventana_e", lados=8)
    g.caja(-L / 2 + 0.3, L / 2 - 0.3, yt - 0.85, yt - 0.8, -W / 2 + 0.3, W / 2 - 0.3, "casco_e_gris")
    g.ancla("luz", 0.0, yt - 1.2, 0.0, 1.0, 0.70, 0.40, 7.0)
    # puerta en la testa de +X, con escalerilla
    g.push(L / 2 + 0.05, 0, 0, 1)
    puerta_e(g, 0.0, y0, 0.0)
    escalerilla(g, 0.0, 0.0, y0)
    g.pop()
    g.ancla("puerta", L / 2 + 1.1, 0.0, 0.0, 1)
    techo_e(g, -L / 2, L / 2, yt, a, ("respiradero", "parabolica", "baliza"))
    g.ancla("cable", -L / 2 + 0.4, yt - 0.3, -W / 2)
    g.ancla("cable", L / 2 - 0.4, yt - 0.3, -W / 2)
    return g.objeto(nombre, (L + 2.4, W + 1.4), yt + 2.0, bisel=0.1)


def pilotes(g, x0, x1, z0, z1, y, semilla, paso=2.4):
    """Plataforma de tablas sobre pilotes de madera (los que se hunden en el agua): pilotes redondos,
    vigas, tablas con juntas y un canto oscuro."""
    a = random.Random(semilla)
    nx, nz = max(1, int((x1 - x0) / paso)), max(1, int((z1 - z0) / paso))
    for i in range(nx + 1):
        for j in range(nz + 1):
            x = x0 + 0.25 + i * (x1 - x0 - 0.5) / nx
            z = z0 + 0.25 + j * (z1 - z0 - 0.5) / nz
            g.cil(x, -1.6, z, 0.17, 0.15, y + 1.5, "tabla_e_osc", lados=7, solido=True)
    for j in range(nz + 1):
        z = z0 + 0.25 + j * (z1 - z0 - 0.5) / nz
        g.caja(x0, x1, y - 0.42, y - 0.2, z - 0.1, z + 0.1, "tabla_e_osc")
    x = x0
    while x < x1 - 0.05:
        xb = min(x + a.uniform(0.24, 0.3), x1)
        g.caja(x + 0.015, xb - 0.015, y - 0.2, y - 0.02 - a.uniform(0.0, 0.03), z0, z1, a.choice(("tabla_e", "tabla_e", "tabla_e_clara")))
        x = xb
    g.solido(x0, x1, 0.0, y, z0, z1)


def palafito(nombre, L, semilla, con_cristal=False):
    """Modulo sobre una plataforma de pilotes (laminas 8 y 12): la tarima sale por delante con barandilla
    y escalera de tablas que baja hacia -Z (donde engancha la pasarela)."""
    g = G(semilla)
    a = g.azar
    Y = 1.5
    W = MOD_W
    pilotes(g, -L / 2 - 0.6, L / 2 + 0.6, -W / 2 - 2.0, W / 2 + 0.6, Y, semilla)
    g.push(0, Y - 0.05, 0, 0)
    yt = modulo_casco_e(g, -L / 2, L / 2, semilla, puertas=(), ventanas=True, saltar=(-0.8,))
    techo_e(g, -L / 2, L / 2, yt, a, ("respiradero", "antena", "parabolica") if a.random() < 0.5 else ("equipo", "baliza", "solar"))
    puerta_e(g, -0.8, MOD_Y0, -W / 2)
    g.caja(-1.5, 0.0, 0.0, MOD_Y0, -W / 2 - 0.5, -W / 2, "pata_e")
    g.ancla("luz", -0.8, MOD_Y0 + 2.2, -W / 2 - 0.7, 1.0, 0.68, 0.38, 6.5)
    g.pop()
    # barandilla de la tarima (deja el hueco de la escalera)
    barandilla(g, -L / 2 - 0.55, -1.0, Y, -W / 2 - 1.95, k="tabla_e")
    barandilla(g, 1.0, L / 2 + 0.55, Y, -W / 2 - 1.95, k="tabla_e")
    for s in (-1, 1):
        barandilla(g, -W / 2 - 1.95, W / 2 + 0.55, Y, s * (L / 2 + 0.55), k="tabla_e", eje="z")
    # escalera de tablas que baja a -Z
    n = 6
    for i in range(n):
        y = Y - (i + 1) * Y / (n + 1)
        za = -W / 2 - 2.0 - 0.3 * (i + 1)
        g.caja(-0.8, 0.8, y - 0.06, y, za, za + 0.3, "tabla_e")
    for s in (-1, 1):
        g.tubo((s * 0.82, Y, -W / 2 - 2.0), (s * 0.82, 0.0, -W / 2 - 2.0 - 0.3 * (n + 0.5)), 0.06, "tabla_e_osc", lados=5)
    g.ancla("puerta", 0.0, 0.0, -W / 2 - 2.0 - 0.3 * n - 0.6, 0)
    # farolillos y bidones en la tarima
    g.cil(L / 2 - 0.1, Y, -W / 2 - 1.3, 0.3, 0.3, 0.9, "naranja_e", lados=10)
    caja_madera(g, -L / 2 + 0.3, -W / 2 - 1.2, y=Y, l=0.8, giro=0, k="tabla_e_clara")
    g.ancla("cable", -L / 2, Y + MOD_Y0 + MOD_H - 0.3, -W / 2)
    g.ancla("cable", L / 2, Y + MOD_Y0 + MOD_H - 0.3, -W / 2)
    return g.objeto(nombre, (L + 1.4, W + 4.6), Y + MOD_Y0 + MOD_H + 2.0, bisel=0.1)


# ============================================================ casetas de chapa (laminas 10 y 12)

def caseta(nombre, semilla, L=4.6, W=4.2, H=3.4, pilote=False, parab=False):
    """Caseta de chapa vieja de las laminas 10 y 12: caja de esquinas romas con paneles remachados de
    oxido y chapa clara, ventanas calidas apaisadas, puerta con marco, TUBERIAS NARANJAS que recorren la
    fachada y bajan al suelo, trastos en el tejado (parabolica, antena, chimenea)."""
    g = G(semilla)
    a = g.azar
    y0 = 1.2 if pilote else 0.3
    if pilote:
        pilotes(g, -L / 2 - 0.4, L / 2 + 0.4, -W / 2 - 1.4, W / 2 + 0.4, y0, semilla, paso=2.2)
        barandilla(g, -L / 2 - 0.35, -0.9, y0, -W / 2 - 1.35, k="tabla_e")
        barandilla(g, 0.9, L / 2 + 0.35, y0, -W / 2 - 1.35, k="tabla_e")
        for i in range(4):
            y = y0 - (i + 1) * y0 / 5
            g.caja(-0.7, 0.7, y - 0.06, y, -W / 2 - 1.4 - 0.3 * (i + 1), -W / 2 - 1.4 - 0.3 * i, "tabla_e")
        g.ancla("puerta", 0.0, 0.0, -W / 2 - 2.9, 0)
    else:
        g.caja(-L / 2 - 0.1, L / 2 + 0.1, 0.0, y0, -W / 2 - 0.1, W / 2 + 0.1, "casco_e_osc")
        g.ancla("puerta", 0.0, 0.0, -W / 2 - 0.9, 0)
    yt = y0 + H
    per = perfil_chaflan(W, yt, 0.45, base=y0, chb=0.12)
    g.push(0, 0, 0, 1)
    g.placa([(-pz, py) for (pz, py) in per], -L / 2, L / 2, "oxido_e")
    g.pop()
    g.solido(-L / 2, L / 2, 0.0, yt, -W / 2, W / 2)
    # paneles remachados de dos tonos en las caras (cada uno un pelo saliente)
    for lado, (ancho, zf) in enumerate(((L, -W / 2), (W, -L / 2), (L, -W / 2), (W, -L / 2))):
        g.push(0, 0, 0, lado)
        n = max(2, int(ancho / 1.15))
        for k in range(n):
            xa = -ancho / 2 + 0.2 + k * (ancho - 0.4) / n
            xb = xa + (ancho - 0.4) / n - 0.06
            for (ya, yb) in ((y0 + 0.15, y0 + H * 0.5 - 0.03), (y0 + H * 0.5 + 0.03, yt - 0.35)):
                kk = "oxido_e_claro" if a.random() < 0.45 else "oxido_e"
                g.caja(xa, xb, ya, yb, zf - 0.04, zf, kk)
                for (rx, ry) in ((xa + 0.08, ya + 0.08), (xb - 0.08, ya + 0.08), (xa + 0.08, yb - 0.08), (xb - 0.08, yb - 0.08)):
                    g.caja(rx - 0.025, rx + 0.025, ry - 0.025, ry + 0.025, zf - 0.06, zf - 0.04, "chapa_e")
        g.pop()
    # puerta y ventanas
    puerta_e(g, 0.0, y0, -W / 2 - 0.05, w=0.95, h=2.0)
    for x in (-L / 2 + 0.85, L / 2 - 0.85):
        g.placa(rect_redondo(x, y0 + 1.75, 0.95, 0.55, 0.08), -W / 2 - 0.04, -W / 2 - 0.1, "casco_e_osc")
        g.placa(rect_redondo(x, y0 + 1.75, 0.8, 0.42, 0.06), -W / 2 - 0.1, -W / 2 - 0.11, "ventana_e")
    g.push(0, 0, 0, 1)
    g.placa(rect_redondo(0.0, y0 + 1.8, 1.4, 0.5, 0.08), -L / 2 - 0.04, -L / 2 - 0.1, "casco_e_osc")
    g.placa(rect_redondo(0.0, y0 + 1.8, 1.25, 0.38, 0.06), -L / 2 - 0.1, -L / 2 - 0.11, "ventana_e")
    g.pop()
    g.ancla("luz", 0.0, y0 + 2.2, -W / 2 - 0.7, 1.0, 0.68, 0.38, 6.0)
    # tuberias naranjas: por la fachada lateral +X, codo y bajada al suelo
    xp = L / 2 + 0.12
    g.tubo((xp, yt - 0.6, -W / 2 + 0.5), (xp, yt - 0.6, W / 2 - 0.4), 0.09, "naranja_e", lados=6)
    g.tubo((xp, yt - 0.6, W / 2 - 0.4), (xp, -0.1, W / 2 - 0.4), 0.09, "naranja_e", lados=6)
    g.tubo((xp, y0 + 0.8, -W / 2 + 0.9), (xp + 0.6, y0 + 0.8, -W / 2 + 0.9), 0.07, "naranja_e", lados=6)
    g.tubo((xp + 0.6, y0 + 0.8, -W / 2 + 0.9), (xp + 0.6, -0.1, -W / 2 + 0.9), 0.07, "naranja_e", lados=6)
    for zz in (-W / 2 + 0.5, 0.0, W / 2 - 0.4):
        g.caja(xp - 0.14, xp, yt - 0.72, yt - 0.48, zz - 0.06, zz + 0.06, "pata_e")
    g.cil(xp + 0.6, y0 + 0.5, -W / 2 + 0.9, 0.13, 0.13, 0.12, "chapa_e", lados=8)
    # tejado: borde, chimenea, parabolica o antena
    g.caja(-L / 2 + 0.3, L / 2 - 0.3, yt, yt + 0.12, -W / 2 + 0.3, W / 2 - 0.3, "chapa_e")
    g.cil(-L / 2 + 0.9, yt, W / 2 - 0.9, 0.2, 0.2, 0.9, "chapa_e", lados=8)
    g.cil(-L / 2 + 0.9, yt + 0.9, W / 2 - 0.9, 0.28, 0.1, 0.2, "pata_e", lados=8)
    g.ancla("humo", -L / 2 + 0.9, yt + 1.2, W / 2 - 0.9)
    if parab:
        g.cil(L / 2 - 1.0, yt, 0.6, 0.06, 0.06, 0.7, "pata_e", lados=6)
        plato(g, (L / 2 - 1.0, yt + 1.0, 0.5), (0.5, 0.6, -0.6), 0.65, 0.18, "casco_e", lados=14, anillos=3)
    else:
        g.cil(L / 2 - 0.8, yt, 0.8, 0.04, 0.02, 2.0, "pata_e", lados=5)
        g.cil(L / 2 - 0.8, yt + 1.95, 0.8, 0.05, 0.05, 0.07, "luz_roja", lados=6)
    g.cil(0.6, yt + 0.12, -0.3, 0.22, 0.22, 0.12, "luz_ambar_e", lados=8)
    g.ancla("cable", -L / 2, yt - 0.2, -W / 2)
    g.ancla("cable", L / 2, yt - 0.2, -W / 2)
    hz = W + (3.0 if pilote else 1.0)
    return g.objeto(nombre, (L + 1.6, hz), yt + 2.2, bisel=0.06)


# ============================================================ pasarelas (laminas 10 y 12)

def pasarela(nombre, L=4.0, barandas=True, semilla=1):
    """Tramo de pasarela de tablas sobre pilotes (a lo largo de z, 1,8 de ancho): tablas sueltas, un pelo
    torcidas y de tonos distintos, dos largueros, pilotes que se hunden y, si toca, barandilla de postes
    con cuerda. La cara de arriba a 0,5 m."""
    g = G(semilla)
    a = g.azar
    W, y = 1.8, 0.5
    for s in (-1, 1):
        g.caja(s * (W / 2 - 0.1) - 0.08, s * (W / 2 - 0.1) + 0.08, y - 0.3, y - 0.1, -L / 2, L / 2, "tabla_e_osc")
    z = -L / 2
    while z < L / 2 - 0.05:
        zb = min(z + a.uniform(0.22, 0.28), L / 2)
        dy = a.uniform(-0.015, 0.015)
        dx = a.uniform(-0.06, 0.06)
        g.caja(-W / 2 - 0.05 + dx, W / 2 + 0.05 + dx, y - 0.1 + dy, y + dy, z + 0.02, zb - 0.02,
               a.choice(("tabla_e", "tabla_e", "tabla_e_clara", "tabla_e_osc")))
        z = zb
    g.solido(-W / 2, W / 2, 0.0, y, -L / 2, L / 2)
    for zz in (-L / 2 + 0.2, L / 2 - 0.2):
        for s in (-1, 1):
            g.cil(s * (W / 2 - 0.1), -1.6, zz, 0.12, 0.1, y + 1.5, "tabla_e_osc", lados=6)
    if barandas:
        for s in (-1, 1):
            x = s * (W / 2 + 0.02)
            for zz in (-L / 2 + 0.2, 0.0, L / 2 - 0.2):
                g.caja(x - 0.05, x + 0.05, y, y + 0.95, zz - 0.05, zz + 0.05, "tabla_e_osc")
            g.caja(x - 0.04, x + 0.04, y + 0.88, y + 0.96, -L / 2 + 0.15, L / 2 - 0.15, "tabla_e")
            for k in range(2):
                za, zb = (-L / 2 + 0.2, 0.0) if k == 0 else (0.0, L / 2 - 0.2)
                pts = [(x, y + 0.5 - math.sin(t / 6 * PI) * 0.1, za + (zb - za) * t / 6) for t in range(7)]
                for i in range(6):
                    g.tubo(pts[i], pts[i + 1], 0.02, "tabla_e_clara", lados=4)
            g.solido(x - 0.05, x + 0.05, y, y + 0.95, -L / 2, L / 2)
    return g.objeto(nombre, (W + 0.2, L), y + 1.0, bisel=0.0)


# ============================================================ la plataforma (laminas 6, 11, 12)

PAD_R = 18.0
PAD_BORDE = 1.6


def pista():
    """Plataforma redonda: losa de planchas oscuras con juntas en anillo y en radio, el ANILLO AMBAR de
    toma encendido, una corona clara de borde, quemaduras, el escalon de hormigon claro con chaflan
    hacia la hierba y un corro de FOCOS calidos empotrados (anclas `baliza`). Cara de arriba a 0,12 m."""
    g = G(1907)
    a = g.azar
    R = PAD_R
    n = 56
    circ = lambda r: [(math.cos(2 * PI * j / n) * r, math.sin(2 * PI * j / n) * r) for j in range(n)]
    g.poligono(circ(R + 0.05), -0.3, 0.12, "pad_e")
    for j in range(n):
        t0, t1 = 2 * PI * j / n, 2 * PI * (j + 1) / n
        c0, s0, c1, s1 = math.cos(t0), math.sin(t0), math.cos(t1), math.sin(t1)
        r0, r1, r2 = R + 0.05, R + PAD_BORDE, R + PAD_BORDE + 0.9
        g.hexa([(c0 * r0, -0.3, s0 * r0), (c1 * r0, -0.3, s1 * r0), (c1 * r1, -0.3, s1 * r1), (c0 * r1, -0.3, s0 * r1),
                (c0 * r0, 0.24, s0 * r0), (c1 * r0, 0.24, s1 * r0), (c1 * r1, 0.24, s1 * r1), (c0 * r1, 0.24, s0 * r1)], "pad_e_borde")
        g.hexa([(c0 * r1, -0.3, s0 * r1), (c1 * r1, -0.3, s1 * r1), (c1 * r2, -0.3, s1 * r2), (c0 * r2, -0.3, s0 * r2),
                (c0 * r1, 0.24, s0 * r1), (c1 * r1, 0.24, s1 * r1), (c1 * r2, -0.05, s1 * r2), (c0 * r2, -0.05, s0 * r2)], "casco_e_osc")

    def corona(R0, R1, y, k, n=56, paso=1.0, desde=0.0):
        for j in range(n):
            t0 = 2 * PI * (j + desde) / n
            t1 = t0 + 2 * PI / n * paso
            g.poligono([(math.cos(t0) * R0, math.sin(t0) * R0), (math.cos(t1) * R0, math.sin(t1) * R0),
                        (math.cos(t1) * R1, math.sin(t1) * R1), (math.cos(t0) * R1, math.sin(t0) * R1)], y, y + 0.012, k)

    # juntas de las planchas: anillos y radios
    for r in (5.0, 9.0, 13.0):
        corona(r - 0.03, r + 0.03, 0.12, "casco_e_osc", n=48)
    for j in range(16):
        t = 2 * PI * j / 16
        r0 = 5.0 if j % 2 else 9.0
        g.poligono([(math.cos(t) * r0 - math.sin(t) * 0.03, math.sin(t) * r0 + math.cos(t) * 0.03),
                    (math.cos(t) * R - math.sin(t) * 0.03, math.sin(t) * R + math.cos(t) * 0.03),
                    (math.cos(t) * R + math.sin(t) * 0.03, math.sin(t) * R - math.cos(t) * 0.03),
                    (math.cos(t) * r0 + math.sin(t) * 0.03, math.sin(t) * r0 - math.cos(t) * 0.03)], 0.12, 0.13, "casco_e_osc")
    # el anillo ambar de toma, con su canal oscuro, y la corona clara pintada
    corona(10.4, 11.1, 0.12, "casco_e_osc", n=64)
    corona(10.55, 10.95, 0.126, "anillo_e", n=64)
    corona(15.7, 16.2, 0.12, "pad_e_linea", n=56)
    corona(16.7, 16.9, 0.12, "pad_e_linea", n=48, paso=0.55)
    # centro: H de toma clara dentro de un circulo
    corona(3.4, 3.65, 0.12, "pad_e_linea", n=40)
    g.poligono([(-1.6, -1.5), (-1.0, -1.5), (-1.0, 1.5), (-1.6, 1.5)], 0.12, 0.134, "pad_e_linea")
    g.poligono([(1.0, -1.5), (1.6, -1.5), (1.6, 1.5), (1.0, 1.5)], 0.12, 0.134, "pad_e_linea")
    g.poligono([(-1.0, -0.25), (1.0, -0.25), (1.0, 0.25), (-1.0, 0.25)], 0.12, 0.134, "pad_e_linea")
    # quemaduras de toberas
    for _ in range(8):
        t, rr = a.uniform(0, 2 * PI), a.uniform(4.0, 12.0)
        cx, cz = math.cos(t) * rr, math.sin(t) * rr
        m = a.randint(8, 11)
        pts = [(cx + math.cos(2 * PI * j / m) * a.uniform(0.9, 1.9), cz + math.sin(2 * PI * j / m) * a.uniform(0.9, 1.9)) for j in range(m)]
        g.poligono(pts, 0.12, 0.124, "casco_e_osc")
    # focos calidos empotrados en el escalon (balizas en corro) y focos fijos en el anillo
    for j in range(24):
        t = 2 * PI * (j + 0.5) / 24
        x, z = math.cos(t) * (R + 0.8), math.sin(t) * (R + 0.8)
        g.cil(x, 0.2, z, 0.24, 0.22, 0.1, "casco_e_osc", lados=8)
        g.cil(x, 0.28, z, 0.15, 0.12, 0.06, "luz_ambar_e", lados=8)
        if j % 2 == 0:
            g.ancla("baliza", x, 0.45, z)
    for j in range(8):
        t = 2 * PI * j / 8
        g.cil(math.cos(t) * 10.75, 0.12, math.sin(t) * 10.75, 0.3, 0.3, 0.04, "casco_e_osc", lados=8)
    return g.objeto("pe_pista", (2 * (R + PAD_BORDE + 1.0), 2 * (R + PAD_BORDE + 1.0)), 0.25, bisel=0.0)


# ============================================================ muelle de ranuras, bahias, numeros

def ranura():
    """Hueco del muelle: placa de chapa con el cuadro pintado y un pale de tablas (arriba a 0,14)."""
    g = G(1913)
    g.caja(-1.0, 1.0, 0.0, 0.03, -1.0, 1.0, "chapa_e")
    for (x0, x1, z0, z1) in ((-1.0, 1.0, -1.0, -0.88), (-1.0, 1.0, 0.88, 1.0), (-1.0, -0.88, -0.88, 0.88), (0.88, 1.0, -0.88, 0.88)):
        g.caja(x0, x1, 0.03, 0.04, z0, z1, "naranja_e")
    for x in (-0.55, 0.0, 0.55):
        g.caja(x - 0.06, x + 0.06, 0.03, 0.1, -0.6, 0.6, "tabla_e_osc")
    for k in range(5):
        z = -0.6 + 0.12 + k * 0.24
        g.caja(-0.6, 0.6, 0.1, 0.14, z - 0.1, z + 0.1, "tabla_e_clara")
    return g.objeto("pe_ranura", (2.0, 2.0), 0.14, bisel=0.0)


def bahia():
    """Bahia de entrega: rectangulo pintado con franja de peligro, flecha y el poste blanco con la luz
    de estado (ancla `luzbahia`) y una pantalla."""
    g = G(1914)
    W, D = 4.0, 4.6
    t = 0.14
    for (x0, x1, z0, z1) in ((-W / 2, W / 2, D / 2 - t, D / 2), (-W / 2, -W / 2 + t, -D / 2, D / 2), (W / 2 - t, W / 2, -D / 2, D / 2)):
        g.caja(x0, x1, 0.0, 0.012, z0, z1, "naranja_e")
    for k in range(8):
        x = -W / 2 + 0.2 + k * 0.45
        g.poligono([(x, -D / 2), (x + 0.22, -D / 2), (x + 0.5, -D / 2 + 0.35), (x + 0.28, -D / 2 + 0.35)], 0.0, 0.012, "naranja_e")
    g.poligono([(-0.25, -0.8), (-0.25, 0.3), (-0.6, 0.3), (0.0, 1.1), (0.6, 0.3), (0.25, 0.3), (0.25, -0.8)], 0.0, 0.013, "pad_e_linea")
    x, z = W / 2 + 0.25, -D / 2 + 0.3
    g.caja(x - 0.2, x + 0.2, 0.0, 0.15, z - 0.2, z + 0.2, "casco_e_osc")
    g.caja(x - 0.09, x + 0.09, 0.15, 2.4, z - 0.09, z + 0.09, "casco_e", solido=True)
    g.caja(x - 0.18, x + 0.18, 2.3, 2.75, z - 0.18, z + 0.18, "casco_e_gris")
    g.caja(x - 0.22, x + 0.22, 2.75, 2.85, z - 0.22, z + 0.22, "naranja_e")
    g.ancla("luzbahia", x, 2.52, z)
    g.caja(x - 0.13, x + 0.13, 1.1, 1.45, z - 0.21, z - 0.08, "casco_e_osc")
    g.caja(x - 0.1, x + 0.1, 1.15, 1.4, z - 0.22, z - 0.21, "pantalla")
    return g.objeto("pe_bahia", (W + 0.8, D), 2.85, bisel=0.0)


def pieza_digito(d):
    g = G(d)
    digito(g, d, 0.0, 0.0, 1.0, "pad_e_linea", 0.01)
    return g.objeto("pe_dig_%d" % d, (0.6, 1.0), 0.03, bisel=0.0)


# ============================================================ terminal y almacen

def terminal():
    """Terminal de contratos: pupitre blanco achaflanado con remates naranjas, consola inclinada con la
    pantalla (mira a -Z), visera, foco, y un mastil con el cartel holografico cian por las dos caras."""
    g = G(1921)
    g.caja(-1.3, 1.3, 0.0, 0.12, -0.8, 0.7, "chapa_e")
    per = perfil_chaflan(0.9, 1.05, 0.2, base=0.12, chb=0.08)
    g.push(0, 0, 0, 1)
    g.placa([(-pz, py) for (pz, py) in per], -1.0, 1.0, "casco_e")
    g.pop()
    g.solido(-1.0, 1.0, 0.0, 1.05, -0.45, 0.45)
    g.caja(-1.02, 1.02, 0.3, 0.5, -0.47, 0.47, "naranja_e")
    g.hexa([(-0.7, 1.05, -0.32), (0.7, 1.05, -0.32), (0.7, 1.05, 0.32), (-0.7, 1.05, 0.32),
            (-0.7, 1.4, 0.0), (0.7, 1.4, 0.0), (0.7, 1.62, 0.32), (-0.7, 1.62, 0.32)], "casco_e_gris")
    g.hexa([(-0.6, 1.1, -0.28), (0.6, 1.1, -0.28), (0.6, 1.1, -0.255), (-0.6, 1.1, -0.255),
            (-0.6, 1.39, -0.03), (0.6, 1.39, -0.03), (0.6, 1.39, -0.005), (-0.6, 1.39, -0.005)], "pantalla")
    g.caja(0.3, 0.6, 1.05, 1.12, -0.52, -0.36, "luz_verde_e")
    # visera sobre dos postes
    for s in (-1, 1):
        g.caja(s * 1.05 - 0.07, s * 1.05 + 0.07, 1.05, 2.75, 0.3, 0.44, "casco_e_gris")
    g.hexa([(-1.4, 2.72, 0.6), (1.4, 2.72, 0.6), (1.4, 2.5, -1.05), (-1.4, 2.5, -1.05),
            (-1.4, 2.84, 0.6), (1.4, 2.84, 0.6), (1.4, 2.62, -1.05), (-1.4, 2.62, -1.05)], "casco_e")
    g.caja(-1.4, 1.4, 2.38, 2.52, -1.08, -1.0, "naranja_e")
    g.caja(-0.6, 0.6, 2.36, 2.38, -0.95, -0.5, "luz_ambar_e")
    # mastil y cartel holografico cian, por las dos caras
    g.cil(0.0, 0.0, 0.8, 0.09, 0.07, 4.7, "casco_e_gris", lados=8, solido=True)
    g.push(0.0, 4.1, 0.68, 0)
    for zz in ((-0.05, 0.05), (0.1, 0.16)):
        for (x0, x1, y0, y1) in ((-0.55, 0.55, 0.45, 0.55), (-0.55, 0.55, -0.55, -0.45), (-0.55, -0.45, -0.45, 0.45), (0.45, 0.55, -0.45, 0.45)):
            g.caja(x0, x1, y0, y1, zz[0], zz[1], "luz_cian_e")
        g.caja(-0.2, 0.2, -0.2, 0.2, zz[0] + 0.02, zz[1] - 0.02, "luz_cian_e")
    g.caja(-0.62, 0.62, -0.62, 0.62, 0.06, 0.1, "casco_e_osc")
    g.pop()
    g.cil(0.0, 4.7, 0.8, 0.12, 0.1, 0.08, "luz_roja", lados=6)
    g.ancla("luz", 0.0, 2.2, -0.9, 0.5, 1.0, 0.95, 6.0)
    g.ancla("terminal", 0.0, 0.0, -1.0)
    g.ancla("mira", 0.0, 1.35, -0.1)
    return g.objeto("pe_terminal", (2.8, 1.9), 4.8, bisel=0.05)


def almacen():
    """Almacen de recepcion: nave blanca achaflanada, grande, con los remates naranjas, cuatro portones
    numerados delante (las bahias) con su luz, marquesina, tuberias y trastos en el tejado."""
    g = G(1931)
    a = g.azar
    W, D, H = 22.0, 10.0, 5.6
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    g.caja(x0 - 0.1, x1 + 0.1, 0.0, 0.35, z0 - 0.1, z1 + 0.1, "casco_e_osc")
    per = perfil_chaflan(D, H, 1.4, base=0.35, chb=0.2)
    g.push(0, 0, 0, 1)
    g.placa([(-pz, py) for (pz, py) in per], -W / 2, W / 2, "casco_e")
    tapa = perfil_chaflan(D - 0.4, H - 0.2, 1.2, base=0.55, chb=0.15)
    g.placa([(-pz, py) for (pz, py) in tapa], -W / 2 - 0.06, -W / 2 + 0.02, "naranja_e")
    g.placa([(-pz, py) for (pz, py) in tapa], W / 2 - 0.02, W / 2 + 0.06, "naranja_e")
    for k in range(1, 6):
        zz = -W / 2 + k * W / 6
        g.placa([(-pz * 1.01, 0.35 + (py - 0.35) * 1.01) for (pz, py) in per], zz - 0.08, zz + 0.08, "casco_e_gris")
    g.pop()
    g.solido(x0, x1, 0.0, H, z0, z1)
    zw = z0
    for k in range(4):
        x = (k - 1.5) * 4.6
        for (xa, xb, ya, yb) in ((x - 1.85, x - 1.65, 0.0, 3.6), (x + 1.65, x + 1.85, 0.0, 3.6), (x - 1.85, x + 1.85, 3.45, 3.65)):
            g.caja(xa, xb, ya, yb, zw - 0.14, zw + 0.2, "naranja_e")
        g.caja(x - 1.65, x + 1.65, 0.0, 3.45, zw - 0.08, zw - 0.05, "casco_e_osc")
        for j in range(15):
            y = 0.15 + j * 0.22
            g.caja(x - 1.65, x + 1.65, y, y + 0.06, zw - 0.11, zw - 0.08, "casco_e_gris")
        digito_pared(g, k + 1, x, 4.15, zw + 0.02, 0.45)
        g.caja(x - 0.35, x + 0.35, 3.85, 3.95, zw - 0.45, zw, "casco_e_osc")
        g.caja(x - 0.3, x + 0.3, 3.83, 3.85, zw - 0.42, zw - 0.03, "luz_ambar_e")
        g.ancla("luz", x, 3.6, zw - 0.8, 1.0, 0.70, 0.40, 7.0)
    g.hexa([(x0 + 0.6, 4.55, zw), (x1 - 0.6, 4.55, zw), (x1 - 0.6, 4.3, zw - 2.0), (x0 + 0.6, 4.3, zw - 2.0),
            (x0 + 0.6, 4.68, zw), (x1 - 0.6, 4.68, zw), (x1 - 0.6, 4.43, zw - 2.0), (x0 + 0.6, 4.43, zw - 2.0)], "casco_e_gris")
    g.caja(x0 + 0.6, x1 - 0.6, 4.2, 4.33, zw - 2.05, zw - 1.95, "naranja_e")
    for k in range(6):
        xx = x0 + 1.0 + k * (W - 2.0) / 5
        g.tubo((xx, 4.5, zw), (xx, 5.3, zw + 0.5), 0.05, "pata_e", lados=5)
    # franja naranja corrida en los costados y ventanas altas detras
    g.push(0, 0, 0, 2)
    for k in range(6):
        ventana_e(g, -W / 2 + 2.0 + k * 3.6, 3.6, -D / 2, 1.4, 0.7)
    g.pop()
    # puerta de personal en la testa de -X
    g.push(x0, 0, 0, 3)
    puerta_e(g, 0.0, 0.35, -0.08)
    g.pop()
    g.ancla("puerta", x0 - 0.9, 0.0, 0.0, 3)
    # tejado: tuberias naranjas, equipos y respiraderos
    for xx in (-7.0, 0.0, 7.0):
        g.caja(xx - 1.0, xx + 1.0, H - 0.05, H + 0.8, -1.0, 1.0, "casco_e_gris")
        g.cil(xx, H + 0.8, 0.0, 0.6, 0.6, 0.04, "casco_e_osc", lados=12)
    g.tubo((x0 + 1.0, H + 0.3, 2.0), (x1 - 1.0, H + 0.3, 2.0), 0.14, "naranja_e", lados=8)
    g.ancla("humo", -7.0, H + 1.0, 0.0)
    for (xx, zz) in ((x1 + 0.6, z0 + 1.0), (x1 + 0.6, z0 + 1.8)):
        g.cil(xx, 0.0, zz, 0.32, 0.32, 0.95, a.choice(("naranja_e", "casco_e")), lados=10)
    return g.objeto("pe_almacen", (W + 1.2, D + 1.2), H + 1.2, bisel=0.1)


# ============================================================ setas gigantes y pequeñas (todas las laminas)

def sombrero(g, cx, cy, cz, r, alto, k_top, k_bajo, k_lunar, semilla, lunares=9, lados=14, plano=False):
    """Sombrero de seta: cupula facetada achatada (anillos de `lados` lados), la cara de ABAJO ENCENDIDA
    con laminas radiales y LUNARES encendidos pegados encima."""
    a = random.Random(semilla)
    p = g.p
    anillos = [(1.0, 0.0), (0.985, 0.1), (0.94, 0.26), (0.86, 0.5), (0.66, 0.75), (0.38, 0.93), (0.0, 1.0)] if not plano else \
              [(1.0, 0.0), (0.99, 0.12), (0.93, 0.38), (0.7, 0.75), (0.0, 1.0)]
    rs = [a.uniform(0.95, 1.05) for _ in range(lados)]
    giro = a.uniform(0, 2 * PI)
    b = len(p.v)
    for (fr, fy) in anillos:
        for j in range(lados):
            t = giro + 2 * PI * j / lados
            p.v.append(g._v(cx + math.cos(t) * r * fr * rs[j], cy + fy * alto, cz + math.sin(t) * r * fr * rs[j]))
    kt = g.i(k_top)
    na = len(anillos)
    for i in range(na - 1):
        for j in range(lados):
            j2 = (j + 1) % lados
            i0, i1 = b + i * lados, b + (i + 1) * lados
            kk = g.i(k_lunar) if i == 0 else kt
            if i == na - 2:
                p.f.append(([i0 + j, i0 + j2, i1 + j], kk))
            else:
                p.f.append(([i0 + j, i0 + j2, i1 + j2, i1 + j], kk))
    # la cara de abajo: un cono poco profundo hacia el pie, encendido
    bb = len(p.v)
    p.v.append(g._v(cx, cy + alto * 0.25, cz))
    for j in range(lados):
        t = giro + 2 * PI * j / lados
        p.v.append(g._v(cx + math.cos(t) * r * rs[j] * 0.99, cy - 0.01, cz + math.sin(t) * r * rs[j] * 0.99))
    kb = g.i(k_bajo)
    for j in range(lados):
        j2 = (j + 1) % lados
        p.f.append(([bb + 1 + j2, bb + 1 + j, bb], kb))
    # laminas: costillas radiales algo mas claras
    for j in range(0, lados * 2):
        t = giro + PI * j / lados
        g.tubo((cx + math.cos(t) * r * 0.18, cy + alto * 0.2, cz + math.sin(t) * r * 0.18),
               (cx + math.cos(t) * r * 0.93, cy + 0.0, cz + math.sin(t) * r * 0.93), r * 0.012, k_lunar, lados=3)
    # lunares: placas pequeñas pegadas a la cupula
    for _ in range(lunares):
        t = a.uniform(0, 2 * PI)
        u = a.uniform(0.15, 0.85)
        # punto de la cupula en el anillo u (interpolado)
        fi = u * (na - 1)
        i = min(int(fi), na - 2)
        f = fi - i
        fr = anillos[i][0] * (1 - f) + anillos[i + 1][0] * f
        fy = anillos[i][1] * (1 - f) + anillos[i + 1][1] * f
        px, py, pz = cx + math.cos(t) * r * fr * 1.01, cy + fy * alto * 1.01, cz + math.sin(t) * r * fr * 1.01
        rl = r * a.uniform(0.06, 0.11)
        g.esfera(px, py, pz, rl, k_lunar, lados=6, anillos=3, achat=0.35)


def pie(g, base, cima, r0, r1, k, k_anillo=None, curva=0.0, lados=8):
    """Pie de seta: tubo en 4 tramos (con curva lateral si se pide), con el anillo (velo) a 2/3."""
    B, C = Vector(base), Vector(cima)
    lado = Vector((curva, 0.0, curva * 0.4))
    pts = []
    for i in range(5):
        t = i / 4
        q = B.lerp(C, t) + lado * math.sin(t * PI)
        pts.append(q)
    for i in range(4):
        ra = r0 + (r1 - r0) * (i / 4)
        rb = r0 + (r1 - r0) * ((i + 1) / 4)
        g.tubo(tuple(pts[i]), tuple(pts[i + 1]), ra, k, lados=lados, r1=rb)
    if k_anillo:
        q = pts[3]
        g.cil(q.x, q.y - 0.1, q.z, r1 * 1.9, r1 * 1.1, 0.25, k_anillo, lados=lados)
    # pie ensanchado abajo (bulbo)
    g.cil(B.x, B.y - 0.2, B.z, r0 * 1.45, r0, r0 * 1.2, k, lados=lados)
    return pts[-1]


def seta_gigante(nombre, semilla, alto, r, k_top, k_bajo, k_lunar, curva=0.0, plano=False, alta_luz=True):
    """Seta gigante luminosa: pie blanco algo curvo con velo, sombrero facetado de color con la cara de
    abajo encendida y lunares que brillan; a sus pies, un corro de setitas. Ancla `luz` debajo del
    sombrero con el color del brillo (el cliente la enciende de noche)."""
    g = G(semilla)
    a = g.azar
    cima = pie(g, (0.0, 0.0, 0.0), (0.0, alto - r * 0.25, 0.0), r * 0.2, r * 0.13, "pie_seta", "pie_seta_osc", curva=curva)
    g.solido(-r * 0.15, r * 0.15, 0.0, alto * 0.8, -r * 0.15, r * 0.15)
    sombrero(g, cima.x, cima.y, cima.z, r, r * (0.32 if plano else 0.45), k_top, k_bajo, k_lunar, semilla, lunares=int(r * 4), plano=plano)
    # setitas al pie
    for k in range(a.randint(3, 6)):
        t = a.uniform(0, 2 * PI)
        d = a.uniform(r * 0.25, r * 0.5)
        h = a.uniform(0.35, 0.9)
        x, z = math.cos(t) * d, math.sin(t) * d
        g.cil(x, 0.0, z, 0.05, 0.04, h, "pie_seta", lados=5)
        sombrero(g, x, h, z, a.uniform(0.15, 0.3), 0.14, k_top, k_bajo, k_lunar, semilla + k, lunares=2, lados=7)
    col = {"brillo_cian": (0.3, 0.9, 1.0), "brillo_verde": (0.4, 1.0, 0.45), "brillo_morado": (0.75, 0.4, 1.0),
           "brillo_rosa": (1.0, 0.45, 0.7), "brillo_naranja": (1.0, 0.6, 0.25), "brillo_blanco": (0.85, 1.0, 0.9)}[k_bajo]
    if alta_luz:
        g.ancla("luz", cima.x, cima.y - 0.6, cima.z, col[0], col[1], col[2], r * 2.6)
    return g.objeto(nombre, (r * 2.0, r * 2.0), alto + r * 0.45, bisel=0.0)


def setas(nombre, semilla, n, k_tops, k_bajos, radio=1.4, alto=(0.3, 1.2)):
    """Corro de setas pequeñas encendidas (laminas 9, 10 y 11): varias alturas y colores mezclados."""
    g = G(semilla)
    a = g.azar
    for k in range(n):
        t = a.uniform(0, 2 * PI)
        d = radio * math.sqrt(a.uniform(0.0, 1.0))
        x, z = math.cos(t) * d, math.sin(t) * d
        h = a.uniform(*alto)
        rr = h * a.uniform(0.32, 0.55)
        j = a.randrange(len(k_tops))
        g.tubo((x, -0.05, z), (x + a.uniform(-0.08, 0.08), h, z + a.uniform(-0.08, 0.08)), rr * 0.18, "pie_seta", lados=5, r1=rr * 0.13)
        sombrero(g, x, h - 0.02, z, rr, rr * 0.55, k_tops[j], k_bajos[j], k_bajos[j], semilla * 7 + k, lunares=3, lados=8)
    # matas de hierba entre medias
    for k in range(n // 2):
        t = a.uniform(0, 2 * PI)
        d = radio * a.uniform(0.3, 1.1)
        x, z = math.cos(t) * d, math.sin(t) * d
        for m in range(3):
            tt = a.uniform(0, 2 * PI)
            hoja_plana(g, (x, 0.0, z), math.cos(tt), math.sin(tt), 0.35, 0.07, 0.3, "hierba_e_clara")
    return g.objeto(nombre, (radio * 2 + 0.5, radio * 2 + 0.5), alto[1] + 0.3, bisel=0.0)


# ============================================================ arboles del pantano

def cipres(nombre, semilla, alto, ancho=1.0, hongos=True):
    """Cipres de pantano (laminas 6, 9, 10, 12): RAICES en contrafuerte que se abren al pie, tronco grueso
    que se estrecha, dos o tres ramas, copas en DISCOS facetados planos y MUSGO COLGANTE en cintas que
    brilla en verde; hongos de repisa encendidos en el tronco (lamina 11)."""
    g = G(semilla)
    a = g.azar
    R0 = 0.9 * ancho
    # contrafuertes
    nr = a.randint(5, 7)
    for k in range(nr):
        t = 2 * PI * k / nr + a.uniform(-0.25, 0.25)
        d = a.uniform(1.6, 2.4) * ancho
        g.tubo((math.cos(t) * R0 * 0.4, 2.0 * ancho, math.sin(t) * R0 * 0.4),
               (math.cos(t) * d * 0.6, 0.6, math.sin(t) * d * 0.6), 0.32 * ancho, "tronco_e", lados=5, r1=0.22 * ancho)
        g.tubo((math.cos(t) * d * 0.6, 0.6, math.sin(t) * d * 0.6),
               (math.cos(t) * d, -0.3, math.sin(t) * d), 0.22 * ancho, "tronco_e_osc", lados=5, r1=0.12 * ancho)
    # tronco
    tramos = 4
    prev = (0.0, -0.2, 0.0)
    for i in range(tramos):
        t = (i + 1) / tramos
        q = (a.uniform(-0.25, 0.25) * t, alto * 0.72 * t, a.uniform(-0.25, 0.25) * t)
        g.tubo(prev, q, R0 * (1.0 - 0.55 * i / tramos), "tronco_e", lados=7, r1=R0 * (1.0 - 0.55 * (i + 1) / tramos))
        prev = q
    g.solido(-R0 * 0.8, R0 * 0.8, 0.0, alto * 0.7, -R0 * 0.8, R0 * 0.8)
    copas = [(prev[0], alto * 0.86, prev[2], alto * 0.2)]
    for k in range(a.randint(3, 4)):
        t = 2 * PI * k / 4 + a.uniform(-0.4, 0.4)
        y0 = alto * a.uniform(0.45, 0.65)
        d = alto * a.uniform(0.16, 0.24)
        fin = (math.cos(t) * d, y0 + alto * a.uniform(0.08, 0.16), math.sin(t) * d)
        g.tubo((0.0, y0, 0.0), fin, R0 * 0.32, "tronco_e", lados=5, r1=R0 * 0.18)
        copas.append((fin[0], fin[1] + 0.2, fin[2], alto * a.uniform(0.11, 0.16)))
    for (x, y, z, r) in copas:
        disco(g, x, y, z, r, r * 0.34, "copa_e", lados=a.randint(8, 10), k_bajo="copa_e_osc", giro=a.uniform(0, 1))
        disco(g, x + a.uniform(-0.3, 0.3) * r, y + r * 0.3, z + a.uniform(-0.3, 0.3) * r, r * 0.68, r * 0.3, "copa_e_clara",
              lados=8, k_bajo="copa_e", giro=a.uniform(0, 1))
        # musgo colgante del borde del disco
        for m in range(int(r * 3.2)):
            t = a.uniform(0, 2 * PI)
            rr = r * a.uniform(0.55, 0.95)
            px, pz = x + math.cos(t) * rr, z + math.sin(t) * rr
            largo = a.uniform(1.2, 3.2) * min(1.0, r / 2.5 + 0.3)
            pts = [(px, y + 0.05, pz)]
            for s in range(1, 4):
                pts.append((px + a.uniform(-0.08, 0.08), y - largo * s / 3, pz + a.uniform(-0.08, 0.08)))
            cinta(g, pts, a.uniform(0.07, 0.13), "musgo_luz" if a.random() < 0.6 else "musgo_e")
    # hongos de repisa encendidos en el tronco
    if hongos:
        for k in range(a.randint(3, 6)):
            t = a.uniform(0, 2 * PI)
            y = a.uniform(1.2, alto * 0.45)
            rt = R0 * (1.0 - 0.55 * y / (alto * 0.72)) * 0.95
            cx, cz = math.cos(t) * rt, math.sin(t) * rt
            for j in range(a.randint(2, 3)):
                yy = y + j * 0.22
                rr = a.uniform(0.18, 0.32)
                g.p  # semi-disco que sale del tronco
                pts = [(cx + math.cos(t + u) * rr * (1.0 if abs(u) < 1.4 else 0.4), cz + math.sin(t + u) * rr * (1.0 if abs(u) < 1.4 else 0.4))
                       for u in (-1.57, -1.0, -0.4, 0.2, 0.8, 1.4, 1.57)]
                pts = [(cx + (px - cx), cz + (pz - cz)) for (px, pz) in pts]
                g.poligono([(cx, cz)] + pts, yy, yy + 0.05, "brillo_naranja")
    return g.objeto(nombre, (alto * 0.55 * ancho, alto * 0.55 * ancho), alto * 1.05, bisel=0.0)


def pino_morado(nombre, semilla, alto, capas, ancho=1.0):
    """Pino morado facetado (laminas 7 y 8): tronco oscuro y conos de 7 lados apilados, el de arriba mas
    claro, con un faldon dentado en cada capa."""
    g = G(semilla)
    a = g.azar
    g.cil(0.0, -0.3, 0.0, 0.3 * ancho, 0.16 * ancho, alto * 0.35, "tronco_e_osc", lados=6, solido=True)
    y = alto * 0.16
    paso = (alto - y) / (capas + 0.6)
    for k in range(capas):
        r = (1.0 - k / (capas + 0.5)) * alto * 0.23 * ancho * a.uniform(0.92, 1.08)
        h = paso * 1.9
        g.push(a.uniform(-0.06, 0.06), 0, a.uniform(-0.06, 0.06), a.randint(0, 3))
        g.cil(0.0, y, 0.0, r, r * 0.08, h, "morado" if k < capas - 1 else "morado_claro", lados=7)
        g.cil(0.0, y - 0.05, 0.0, r * 1.03, r * 0.72, h * 0.3, "morado_osc" if k % 2 else "morado", lados=7)
        g.pop()
        y += paso
    return g.objeto(nombre, (alto * 0.48 * ancho, alto * 0.48 * ancho), alto, bisel=0.0)


def paraguas(nombre, semilla, alto):
    """Arbol paraguas morado (lamina 7): tronco fino algo torcido con ramas que acaban en DISCOS planos
    facetados apilados a distintas alturas."""
    g = G(semilla)
    a = g.azar
    prev = (0.0, -0.2, 0.0)
    for i in range(3):
        t = (i + 1) / 3
        q = (a.uniform(-0.4, 0.4) * t, alto * 0.8 * t, a.uniform(-0.4, 0.4) * t)
        g.tubo(prev, q, 0.32 * (1 - 0.4 * i / 3), "tronco_e_osc", lados=6, r1=0.32 * (1 - 0.4 * (i + 1) / 3))
        prev = q
    g.solido(-0.3, 0.3, 0.0, alto * 0.7, -0.3, 0.3)
    discos = [(prev[0], alto * 0.84, prev[2], alto * 0.24)]
    for k in range(a.randint(3, 5)):
        t = a.uniform(0, 2 * PI)
        y0 = alto * a.uniform(0.35, 0.7)
        d = alto * a.uniform(0.15, 0.26)
        fin = (math.cos(t) * d, y0 + alto * 0.12, math.sin(t) * d)
        g.tubo((0.0, y0, 0.0), fin, 0.12, "tronco_e_osc", lados=5, r1=0.07)
        discos.append((fin[0], fin[1], fin[2], alto * a.uniform(0.12, 0.18)))
    for (x, y, z, r) in discos:
        disco(g, x, y, z, r, r * 0.4, a.choice(("morado", "morado_claro")), lados=a.randint(7, 9), k_bajo="morado_osc", giro=a.uniform(0, 1))
    return g.objeto(nombre, (alto * 0.6, alto * 0.6), alto * 1.0, bisel=0.0)


# ============================================================ cristales, plantas, agua y rocas

def cristales(nombre, semilla, n, alto, k="cristal_e_cian"):
    """Racimo de CRISTALES enormes (laminas 7 y 8): prismas de 6 lados con punta, inclinados hacia
    fuera, encendidos, sobre una base de roca oscura. Ancla `luz` de su color."""
    g = G(semilla)
    a = g.azar
    for j in range(n):
        h = alto * (1.0 if j == 0 else a.uniform(0.3, 0.8))
        r = h * a.uniform(0.1, 0.15)
        t = a.uniform(0, 2 * PI)
        d = 0.0 if j == 0 else a.uniform(0.2, alto * 0.22)
        base = Vector((math.cos(t) * d, -0.4, math.sin(t) * d))
        inc = Vector((math.cos(t) * (0.08 if j == 0 else a.uniform(0.2, 0.6)), 1.0,
                      math.sin(t) * (0.08 if j == 0 else a.uniform(0.2, 0.6)))).normalized()
        cuerpo = base + inc * h * 0.78
        punta = base + inc * h
        g.tubo(tuple(base), tuple(cuerpo), r, k, lados=6, r1=r * 0.92)
        g.tubo(tuple(cuerpo), tuple(punta), r * 0.92, k, lados=6, r1=0.01)
    g.solido(-alto * 0.1, alto * 0.1, 0.0, alto * 0.8, -alto * 0.1, alto * 0.1)
    for j in range(4):
        t = a.uniform(0, 2 * PI)
        faceta(g, math.cos(t) * alto * 0.15, 0.0, math.sin(t) * alto * 0.15, alto * 0.12, alto * 0.08, alto * 0.12,
               semilla + j, "roca_e", "roca_e", "roca_e_osc", sub=0)
    col = {"cristal_e_cian": (0.4, 1.0, 0.95), "cristal_e_blanco": (0.75, 0.85, 1.0), "cristal_e_verde": (0.7, 1.0, 0.45)}[k]
    g.ancla("luz", 0.0, alto * 0.45, 0.0, col[0], col[1], col[2], alto * 1.4)
    return g.objeto(nombre, (alto * 0.6, alto * 0.6), alto, bisel=0.0)


def planta(nombre, semilla, k, n=9, largo=1.2, ancho=0.22, alza=0.9):
    """Mata de hojas lanceoladas (las plantas rojas y turquesas de las laminas 7 y 8)."""
    g = G(semilla)
    a = g.azar
    for j in range(n):
        t = 2 * PI * j / n + a.uniform(-0.3, 0.3)
        hoja_plana(g, (0.0, 0.0, 0.0), math.cos(t), math.sin(t), largo * a.uniform(0.7, 1.1), ancho, alza * a.uniform(0.7, 1.2), k)
    for j in range(n // 2):
        t = a.uniform(0, 2 * PI)
        hoja_plana(g, (0.0, 0.0, 0.0), math.cos(t) * 0.3, math.sin(t) * 0.3, largo * 0.6, ancho * 0.8, alza * 1.4, k)
    return g.objeto(nombre, (largo * 2, largo * 2), alza * 1.4, bisel=0.0)


def hoja_grande(nombre, semilla):
    """Planta de hojas grandes moradas y azules (lamina 8), con dos tallos con capullo encendido."""
    g = G(semilla)
    a = g.azar
    for j in range(6):
        t = 2 * PI * j / 6 + a.uniform(-0.2, 0.2)
        hoja_plana(g, (0.0, 0.0, 0.0), math.cos(t), math.sin(t), a.uniform(1.0, 1.4), 0.65, 0.5, a.choice(("planta_azul", "morado_claro")))
    for j in range(2):
        t = a.uniform(0, 2 * PI)
        x, z = math.cos(t) * 0.3, math.sin(t) * 0.3
        h = a.uniform(1.0, 1.5)
        g.tubo((0.0, 0.0, 0.0), (x, h, z), 0.025, "planta_turquesa", lados=4)
        g.esfera(x, h, z, 0.09, "brillo_rosa", lados=6, anillos=3)
    return g.objeto(nombre, (2.6, 2.6), 1.6, bisel=0.0)


def juncos(nombre, semilla):
    """Mata de juncos de orilla con espigas oscuras."""
    g = G(semilla)
    a = g.azar
    for j in range(16):
        t = a.uniform(0, 2 * PI)
        d = a.uniform(0.0, 0.6)
        x, z = math.cos(t) * d, math.sin(t) * d
        h = a.uniform(0.9, 1.8)
        top = (x + a.uniform(-0.2, 0.2), h, z + a.uniform(-0.2, 0.2))
        g.tubo((x, -0.3, z), top, 0.025, a.choice(("hierba_e", "hierba_e_clara")), lados=3, r1=0.008)
        if a.random() < 0.4:
            g.tubo((top[0] * 0.92 + x * 0.08, h * 0.8, top[2] * 0.92 + z * 0.08), top, 0.05, "tronco_e_osc", lados=4)
    return g.objeto(nombre, (1.6, 1.6), 1.8, bisel=0.0)


def nenufares(nombre, semilla):
    """Nenufares (laminas 8 y 11): hojas redondas con su muesca, flotando (el cliente las pone a ras del
    agua), alguna flor rosa encendida."""
    g = G(semilla)
    a = g.azar
    for j in range(9):
        t = a.uniform(0, 2 * PI)
        d = a.uniform(0.0, 2.2)
        x, z = math.cos(t) * d, math.sin(t) * d
        r = a.uniform(0.3, 0.6)
        tt = a.uniform(0, 2 * PI)
        pts = [(x, z)] + [(x + math.cos(tt + u) * r, z + math.sin(tt + u) * r) for u in [0.35 + i * (2 * PI - 0.7) / 9 for i in range(10)]]
        g.poligono(pts, 0.0, 0.025, "nenufar")
        if a.random() < 0.25:
            g.esfera(x, 0.06, z, 0.1, "brillo_rosa", lados=6, anillos=3, achat=0.6)
    return g.objeto(nombre, (5.0, 5.0), 0.1, bisel=0.0)


def charca(nombre, semilla, L, W, setas=True):
    """Charca del pantano (laminas 6, 9, 10 y 11): contorno irregular de agua oscura y brillante a ras
    del suelo, orilla de barro un pelo alzada con matas de hierba, nenufares (alguno con flor
    encendida), juncos y un par de setitas encendidas en la orilla. Se pisa: no es solida."""
    g = G(semilla)
    a = g.azar
    n = 18
    f = [a.uniform(0, 6.28) for _ in range(3)]
    def borde(t, e=0.0):
        r = 1.0 + 0.12 * math.sin(2 * t + f[0]) + 0.08 * math.sin(3 * t + f[1]) + 0.05 * math.sin(5 * t + f[2])
        return (math.cos(t) * (L / 2 * r + e), math.sin(t) * (W / 2 * r + e))
    ts = [2 * PI * j / n for j in range(n)]
    # fondo oscuro y la lamina del agua
    g.poligono([borde(t, 0.1) for t in ts], -0.02, 0.0, "fondo_e")
    g.poligono([borde(t) for t in ts], 0.0, 0.035, "agua_e")
    # la orilla: un anillo de barro que baja hacia fuera
    for j in range(n):
        t0, t1 = ts[j], ts[(j + 1) % n]
        a0, a1 = borde(t0, -0.05), borde(t1, -0.05)
        b0, b1 = borde(t0, 0.75), borde(t1, 0.75)
        g.hexa([(a0[0], -0.02, a0[1]), (a1[0], -0.02, a1[1]), (b1[0], -0.02, b1[1]), (b0[0], -0.02, b0[1]),
                (a0[0], 0.07, a0[1]), (a1[0], 0.07, a1[1]), (b1[0], 0.01, b1[1]), (b0[0], 0.01, b0[1])],
               "barro_e" if j % 3 else "tierra_e")
    # nenufares sobre el agua
    for _ in range(int(L * W / 8) + 2):
        t = a.uniform(0, 2 * PI)
        d = math.sqrt(a.uniform(0.0, 0.7))
        x, z = math.cos(t) * L / 2 * d * 0.85, math.sin(t) * W / 2 * d * 0.85
        r = a.uniform(0.25, 0.55)
        tt = a.uniform(0, 2 * PI)
        pts = [(x, z)] + [(x + math.cos(tt + u) * r, z + math.sin(tt + u) * r) for u in [0.35 + i * (2 * PI - 0.7) / 9 for i in range(10)]]
        g.poligono(pts, 0.035, 0.05, "nenufar")
        if a.random() < 0.2:
            g.esfera(x, 0.09, z, 0.09, "brillo_rosa", lados=6, anillos=3, achat=0.6)
    # juncos y hierba en la orilla
    for _ in range(int((L + W) * 0.9)):
        t = a.uniform(0, 2 * PI)
        bx, bz = borde(t, a.uniform(-0.1, 0.5))
        for m in range(a.randint(3, 6)):
            h = a.uniform(0.5, 1.4)
            top = (bx + a.uniform(-0.25, 0.25), h, bz + a.uniform(-0.25, 0.25))
            g.tubo((bx, -0.1, bz), top, 0.022, a.choice(("hierba_e", "hierba_e_clara")), lados=3, r1=0.006)
            if a.random() < 0.15:
                g.tubo((top[0] * 0.9 + bx * 0.1, h * 0.8, top[2] * 0.9 + bz * 0.1), top, 0.045, "tronco_e_osc", lados=4)
    if setas:
        for _ in range(a.randint(2, 4)):
            t = a.uniform(0, 2 * PI)
            bx, bz = borde(t, a.uniform(0.3, 0.7))
            for m in range(a.randint(2, 4)):
                x, z = bx + a.uniform(-0.3, 0.3), bz + a.uniform(-0.3, 0.3)
                h = a.uniform(0.2, 0.55)
                k = a.choice((("seta_cian", "brillo_cian"), ("seta_morada", "brillo_morado"), ("seta_verde", "brillo_verde")))
                g.tubo((x, 0.0, z), (x, h, z), 0.04, "pie_seta", lados=5)
                sombrero(g, x, h, z, h * 0.5, h * 0.28, k[0], k[1], k[1], semilla + m, lunares=2, lados=7)
    return g.objeto(nombre, (L * 1.15 + 1.4, W * 1.15 + 1.4), 1.4, bisel=0.0)


def roca(nombre, semilla, sx, sy, sz):
    """Roca oscura facetada con musgo encima."""
    g = G(semilla)
    peñasco(g, 0.0, 0.0, 0.0, sx / 2, sy, sz / 2, semilla, k_lado="roca_e", k_techo="musgo_e", k_bajo="roca_e_osc",
            sub=1, techo_desde=0.6)
    g.solido(-sx * 0.4, sx * 0.4, 0.0, sy * 0.9, -sz * 0.4, sz * 0.4)
    return g.objeto(nombre, (sx, sz), sy, bisel=0.0)


# ============================================================ atrezzo propio

def farola():
    """Farola de poste blanco con brazo y farol calido (ancla luz)."""
    g = G(1964)
    g.caja(-0.18, 0.18, 0.0, 0.25, -0.18, 0.18, "casco_e_osc")
    g.cil(0.0, 0.25, 0.0, 0.09, 0.07, 3.6, "casco_e", lados=8, solido=True)
    g.caja(-0.05, 0.05, 1.0, 1.3, -0.1, 0.1, "naranja_e")
    g.caja(-0.04, 0.04, 3.55, 3.62, -0.7, 0.05, "casco_e_gris")
    g.caja(-0.2, 0.2, 3.3, 3.5, -0.9, -0.5, "casco_e_osc")
    g.caja(-0.16, 0.16, 3.26, 3.3, -0.86, -0.54, "luz_ambar_e")
    g.ancla("luz", 0.0, 3.0, -0.7, 1.0, 0.72, 0.42, 9.0)
    return g.objeto("pe_farola", (0.5, 1.2), 3.75, bisel=0.0)


def baliza():
    """Bolardo de camino con un anillo encendido cian (ancla luz)."""
    g = G(1965)
    g.cil(0.0, 0.0, 0.0, 0.14, 0.12, 0.55, "casco_e", lados=8, solido=True)
    g.cil(0.0, 0.4, 0.0, 0.13, 0.13, 0.08, "luz_cian_e", lados=8)
    g.cil(0.0, 0.55, 0.0, 0.16, 0.05, 0.08, "naranja_e", lados=8)
    return g.objeto("pe_baliza", (0.35, 0.35), 0.65, bisel=0.0)


def farolillo():
    """Farolillo de pasarela: poste de madera con un farol calido colgado (lamina 12)."""
    g = G(1966)
    g.cil(0.0, -0.8, 0.0, 0.08, 0.07, 2.9, "tabla_e_osc", lados=6, solido=True)
    g.caja(-0.03, 0.03, 2.0, 2.06, -0.5, 0.03, "tabla_e_osc")
    g.tubo((0.0, 2.0, -0.45), (0.0, 1.8, -0.45), 0.01, "pata_e", lados=3)
    g.caja(-0.12, 0.12, 1.5, 1.8, -0.57, -0.33, "pata_e")
    g.caja(-0.1, 0.1, 1.53, 1.77, -0.55, -0.35, "luz_ambar_e")
    g.ancla("luz", 0.0, 1.6, -0.45, 1.0, 0.7, 0.4, 6.0)
    return g.objeto("pe_farolillo", (0.3, 0.8), 2.2, bisel=0.0)


def cultivo():
    """Bancales de cultivo con plantas alienigenas encendidas (la colonia)."""
    g = G(1967)
    a = g.azar
    for zz in (-1.3, 0.0, 1.3):
        g.caja(-2.4, 2.4, 0.0, 0.4, zz - 0.45, zz + 0.45, "casco_e")
        g.caja(-2.42, 2.42, 0.2, 0.3, zz - 0.47, zz + 0.47, "naranja_e")
        g.caja(-2.32, 2.32, 0.4, 0.43, zz - 0.38, zz + 0.38, "tierra_e")
        x = -2.1
        kk = a.choice(("planta_turquesa", "planta_azul", "planta_roja"))
        while x < 2.15:
            for m in range(4):
                t = a.uniform(0, 2 * PI)
                hoja_plana(g, (x, 0.43, zz), math.cos(t), math.sin(t), 0.3, 0.12, 0.25, kk)
            if a.random() < 0.3:
                g.esfera(x, 0.75, zz, 0.06, a.choice(BRILLOS), lados=5, anillos=3)
            x += a.uniform(0.38, 0.5)
    g.caja(-2.6, -2.5, 0.0, 2.0, -1.9, -1.8, "pata_e")
    g.caja(2.5, 2.6, 0.0, 2.0, -1.9, -1.8, "pata_e")
    g.caja(-2.6, 2.6, 1.95, 2.05, -1.95, -1.75, "pata_e")
    g.caja(-2.3, 2.3, 1.9, 1.95, -1.9, -1.8, "brillo_morado")
    g.solido(-2.4, 2.4, 0.0, 0.5, -1.75, 1.75)
    return g.objeto("pe_cultivo", (5.4, 4.0), 2.1, bisel=0.0)


def adapta(fn, nuevo):
    """Una pieza de otro kit (pt_/pb_/pn_) con nombre pe_."""
    ob = fn()
    viejo = ob.name
    ob.name = nuevo
    ob.data.name = nuevo
    for t in (COLISIONES, ANCLAS, HUELLAS, ALTURAS):
        if viejo in t:
            t[nuevo] = t.pop(viejo)
    return ob


def carro(nombre, carga):
    """Carro de carga flotante blanco y naranja, con faldon de luz cian y la carga atada."""
    g = G(1981 if carga else 1982)
    g.caja(-0.9, 0.9, 0.35, 0.5, -1.5, 1.5, "casco_e")
    g.caja(-0.95, 0.95, 0.5, 0.56, -1.55, 1.55, "chapa_e")
    g.caja(-0.6, 0.6, 0.3, 0.35, -1.2, 1.2, "luz_cian_e")
    for s in (-1, 1):
        g.caja(s * 0.9 - 0.04, s * 0.9 + 0.04, 0.56, 0.95, -1.5, 1.5, "naranja_e")
    g.caja(-0.7, 0.7, 0.56, 1.1, -1.55, -1.35, "casco_e_gris")
    g.caja(-0.4, 0.4, 0.8, 1.0, -1.56, -1.55, "ventana_e")
    if carga:
        caja_madera(g, 0.0, -0.4, y=0.56, l=1.0, giro=0, k="tabla_e_clara")
        caja_madera(g, -0.15, 0.75, y=0.56, l=0.8, giro=1, k="tabla_e_clara")
        barril(g, 0.4, 0.8, y=0.56, h=0.8, r=0.3, k="naranja_e")
    return g.objeto(nombre, (1.9, 3.4), 1.8, bisel=0.0)


# ============================================================ cantina y tienda (se visitan por dentro)
# Modulos grandes huecos: muros blancos con grueso, remates naranjas en las testas, huecos abiertos de
# verdad en la fachada (-Z). Mismas medidas que las del templado (14 x 9 y 9 x 7) y mismas anclas: el
# interior sale de server/interiores.js (de momento, el de madera del templado).

def cascara_modulo(g, L, W, Hw, e, huecos, semilla):
    """Casco hueco de un local: muros blancos (fachada con huecos), costura gris y franja naranja,
    tapas naranjas en las testas, techo plano con alero y trastos, falso techo y zocalo. Anclas sala y
    abertura. Devuelve (X0, X1, Z0, Z1, H) de la sala."""
    x0, x1, z0, z1 = -L / 2, L / 2, -W / 2, W / 2
    muro_huecos(g, x0, x1, z0, z0 + e, 0.0, Hw, huecos, "casco_e")
    g.caja(x0, x1, 0.0, Hw, z1 - e, z1, "casco_e", solido=True)
    g.caja(x0, x0 + e, 0.0, Hw, z0, z1, "casco_e", solido=True)
    g.caja(x1 - e, x1, 0.0, Hw, z0, z1, "casco_e", solido=True)
    # franja naranja baja y costura gris (por tramos, sin tapar los huecos)
    for (ya, yb, k) in ((0.35, 0.6, "naranja_e"), (Hw - 0.75, Hw - 0.69, "casco_e_gris")):
        cortes = [x0 + 0.1]
        for (xa, xb, ha, hb) in sorted(huecos):
            if ha < yb and hb > ya:
                cortes += [xa - 0.02, xb + 0.02]
        cortes.append(x1 - 0.1)
        for j in range(0, len(cortes) - 1, 2):
            if cortes[j + 1] - cortes[j] > 0.05:
                g.caja(cortes[j], cortes[j + 1], ya, yb, z0 - 0.04, z0, k)
        g.caja(x0 + 0.1, x1 - 0.1, ya, yb, z1, z1 + 0.04, k)
    # testas: tapa naranja con marco blanco achaflanado
    per = perfil_chaflan(W + 0.3, Hw + 0.35, 0.8, base=0.0, chb=0.12)
    tapa = perfil_chaflan(W - 0.4, Hw - 0.2, 0.6, base=0.25, chb=0.1)
    g.push(0, 0, 0, 1)
    for (za, zb) in ((-L / 2 - 0.2, -L / 2 + 0.25), (L / 2 - 0.25, L / 2 + 0.2)):
        g.placa([(-pz, py) for (pz, py) in per], za, zb, "casco_e")
    g.placa([(-pz, py) for (pz, py) in tapa], -L / 2 - 0.26, -L / 2 - 0.19, "naranja_e")
    g.placa([(-pz, py) for (pz, py) in tapa], L / 2 + 0.19, L / 2 + 0.26, "naranja_e")
    g.pop()
    # techo con alero y trastos
    g.caja(x0 + 0.25, x1 - 0.25, Hw, Hw + 0.3, z0 - 0.15, z1 + 0.05, "casco_e", solido=True)
    g.caja(x0 + 0.25, x1 - 0.25, Hw + 0.3, Hw + 0.36, z0 - 0.19, z0 - 0.05, "naranja_e")
    X0, X1, Z0, Z1 = x0 + e, x1 - e, z0 + e, z1 - e
    H = Hw - 0.05
    g.caja(X0, X1, H - 0.05, H, Z0, Z1, "casco_e_gris")
    g.caja(x0 - 0.05, x1 + 0.05, 0.0, 0.3, z0 - 0.08, z0 + 0.05, "casco_e_osc")
    g.ancla("sala", X0, 0.0, Z0)
    g.ancla("sala", X1, H - 0.05, Z1)
    for (xa, xb, ya, yb) in huecos:
        g.ancla("abertura", xa, ya, Z0, xb, yb)
    return X0, X1, Z0, Z1, H


def ventana_local(g, x, y0, y1, zw, w, e):
    cy, h = (y0 + y1) / 2, y1 - y0
    ventana_e(g, x, cy, zw, w, h)
    g.ancla("vdentro", x, y0, zw + e, w, y1)
    g.ancla("luz", x, cy, zw - 0.9, 1.0, 0.70, 0.40, 6.0)


CANT = dict(L=14.0, W=9.0, Hw=3.6, e=0.3)
TIEN = dict(L=9.0, W=7.0, Hw=3.3, e=0.3)


def cantina():
    """«La cantina»: modulo grande con la puerta doble abierta, marquesina blanca con guirnalda de
    bombillas, cartel con una jarra encendida, ventanas calidas, bidones, bancos y una pizarra."""
    g = G(1801)
    a = g.azar
    c = CANT
    L, W, Hw, e = c["L"], c["W"], c["Hw"], c["e"]
    huecos = [(-1.2, 1.2, 0.0, 2.6)]
    X0, X1, Z0, Z1, H = cascara_modulo(g, L, W, Hw, e, huecos, 1801)
    zw = -W / 2
    g.caja(-1.45, 1.45, 2.6, 2.9, zw - 0.12, zw + 0.02, "naranja_e")
    for s in (-1, 1):
        g.caja(min(s * 1.2, s * 1.45), max(s * 1.2, s * 1.45), 0.0, 2.9, zw - 0.12, zw + 0.02, "naranja_e")
    g.caja(-1.3, 1.3, 0.0, 0.08, zw - 0.6, zw + e, "chapa_e")
    g.ancla("puerta", 0.0, 0.0, zw - 0.6, 0)
    # tarima de tablas y marquesina sobre postes blancos
    g.caja(-5.5, 5.5, 0.0, 0.12, zw - 3.0, zw, "tabla_e")
    for xx in (-5.3, -1.8, 1.8, 5.3):
        g.caja(xx - 0.1, xx + 0.1, 0.12, 3.1, zw - 2.9, zw - 2.7, "casco_e", solido=True)
    g.hexa([(-5.7, 3.1, zw - 3.1), (5.7, 3.1, zw - 3.1), (5.7, 3.35, zw), (-5.7, 3.35, zw),
            (-5.7, 3.22, zw - 3.1), (5.7, 3.22, zw - 3.1), (5.7, 3.47, zw), (-5.7, 3.47, zw)], "casco_e")
    g.caja(-5.7, 5.7, 3.0, 3.12, zw - 3.15, zw - 3.05, "naranja_e")
    for k in range(18):
        t = k / 17
        xx = -5.3 + 10.6 * t
        yy = 2.9 - math.sin(t * PI) * 0.35
        g.esfera(xx, yy, zw - 2.75, 0.07, "ventana_e", lados=5, anillos=3)
    g.ancla("luz", 0.0, 2.6, zw - 1.6, 1.0, 0.72, 0.4, 10.0)
    # cartel con una jarra
    g.push(0.0, 0.0, zw - 0.05, 0)
    g.caja(-1.8, 1.8, 3.65, 4.6, -0.15, 0.05, "casco_e_osc")
    g.caja(-0.3, 0.2, 3.85, 4.4, -0.19, -0.15, "ventana_e")
    g.caja(-0.25, 0.15, 4.3, 4.45, -0.2, -0.19, "casco_e")
    g.caja(0.2, 0.42, 3.95, 4.03, -0.19, -0.15, "ventana_e")
    g.caja(0.2, 0.42, 4.22, 4.3, -0.19, -0.15, "ventana_e")
    g.caja(0.36, 0.44, 3.95, 4.3, -0.19, -0.15, "ventana_e")
    g.pop()
    for x in (-4.6, 4.6):
        ventana_local(g, x, 1.1, 2.4, zw, 1.6, e)
    for (x, z) in ((-6.3, zw - 0.6), (-6.4, zw - 1.4), (6.3, zw - 0.8)):
        barril(g, x, z, h=1.0, r=0.36, k="naranja_e")
    for xx in (-3.6, 3.0):
        g.caja(xx, xx + 1.5, 0.52, 0.6, zw - 2.2, zw - 1.8, "tabla_e")
        for x2 in (xx + 0.1, xx + 1.4):
            g.caja(x2 - 0.05, x2 + 0.05, 0.12, 0.52, zw - 2.15, zw - 1.85, "tabla_e_osc")
    g.caja(2.0, 2.9, 0.12, 1.55, zw - 1.0, zw - 0.9, "tabla_e_osc")
    g.caja(2.08, 2.82, 0.75, 1.48, zw - 1.02, zw - 1.0, "casco_e_osc")
    techo_e(g, -L / 2 + 1.0, L / 2 - 1.0, Hw + 0.3, a, ("respiradero", "equipo", "antena"), W=W)
    g.ancla("cable", -5.5, 3.3, zw - 2.8)
    g.ancla("cable", 5.5, 3.3, zw - 2.8)
    return g.objeto("pe_cantina", (L + 0.6, W + 3.4), Hw + 1.6, bisel=0.08)


def tienda():
    """Tienda del chatarrero: modulo con el mostrador abierto bajo una visera naranja, la puerta al
    costado, genero sobre el mostrador, cajas y bidones, y un cartel holografico cian."""
    g = G(1811)
    a = g.azar
    c = TIEN
    L, W, Hw, e = c["L"], c["W"], c["Hw"], c["e"]
    huecos = [(-2.8, 1.2, 1.05, 2.5), (2.1, 3.1, 0.0, 2.2)]
    cascara_modulo(g, L, W, Hw, e, huecos, 1811)
    zw = -W / 2
    g.caja(-2.9, 1.3, 0.9, 1.05, zw - 0.45, zw + 0.8, "naranja_e")
    g.caja(-2.8, 1.2, 0.0, 0.9, zw - 0.25, zw + 0.7, "casco_e_gris")
    g.solido(-2.9, 1.3, 0.0, 1.05, -W / 2 - 0.45, -W / 2 + 0.8)
    for (x0, x1, y0, y1) in ((-3.0, 1.4, 2.5, 2.7), (-3.0, -2.8, 1.05, 2.5), (1.2, 1.4, 1.05, 2.5)):
        g.caja(x0, x1, y0, y1, zw - 0.12, zw + 0.02, "naranja_e")
    g.caja(-2.5, -1.9, 1.05, 1.4, zw - 0.35, zw - 0.05, "casco_e_gris")
    g.caja(-2.45, -1.95, 1.4, 1.43, zw - 0.3, zw - 0.1, "holo_azul")
    g.cil(-1.3, 1.05, zw - 0.2, 0.14, 0.14, 0.4, "chapa_e", lados=10)
    g.caja(-0.8, 0.0, 1.05, 1.25, zw - 0.4, zw - 0.1, "verde_mil")
    g.esfera(0.6, 1.2, zw - 0.25, 0.14, "brillo_morado", lados=6, anillos=3)
    # visera naranja
    g.hexa([(-3.3, 2.75, zw - 1.6), (1.7, 2.75, zw - 1.6), (1.7, 3.1, zw), (-3.3, 3.1, zw),
            (-3.3, 2.85, zw - 1.6), (1.7, 2.85, zw - 1.6), (1.7, 3.2, zw), (-3.3, 3.2, zw)], "naranja_e")
    g.caja(-3.0, 1.4, 2.72, 2.75, zw - 1.4, zw - 0.2, "luz_ambar_e")
    g.ancla("puestero", -0.8, 0.0, zw + 1.15)
    g.ancla("luz", -0.8, 2.3, zw - 1.2, 1.0, 0.75, 0.45, 6.0)
    # puerta lateral
    g.caja(1.95, 3.25, 2.2, 2.45, zw - 0.1, zw + 0.02, "naranja_e")
    for x in (1.95, 3.1):
        g.caja(x, x + 0.15, 0.0, 2.45, zw - 0.1, zw + 0.02, "naranja_e")
    g.caja(2.0, 3.2, 0.0, 0.08, zw - 0.5, zw + e, "chapa_e")
    g.ancla("puerta", 2.6, 0.0, zw - 0.6, 0)
    # cartel holo cian sobre el tejado
    g.push(2.6, Hw + 0.3, 0.0, 0)
    g.cil(0.0, 0.0, 0.0, 0.05, 0.05, 1.0, "pata_e", lados=5)
    for (x0, x1, y0, y1) in ((-0.55, 0.55, 1.6, 1.68), (-0.55, 0.55, 1.0, 1.08), (-0.55, -0.47, 1.08, 1.6), (0.47, 0.55, 1.08, 1.6)):
        g.caja(x0, x1, y0, y1, -0.04, 0.04, "luz_cian_e")
    g.caja(-0.2, 0.2, 1.2, 1.45, -0.03, 0.03, "luz_cian_e")
    g.pop()
    for (x, z) in ((3.8, zw - 0.6), (3.9, zw - 1.3)):
        caja_madera(g, x, z, l=0.8, giro=0, k="tabla_e_clara")
    g.cil(-3.9, 0.0, zw - 0.8, 0.3, 0.3, 0.9, "naranja_e", lados=10)
    techo_e(g, -L / 2 + 1.0, 1.5, Hw + 0.3, a, ("respiradero", "baliza"), W=W)
    return g.objeto("pe_tienda", (L + 0.6, W + 2.0), Hw + 1.8, bisel=0.08)


# ============================================================ lista de piezas

def _piezas():
    T = _T
    out = [
        ("pe_modulo_a", lambda: modulo("pe_modulo_a", 7.0, 2501, puertas=(-1.2,))),
        ("pe_modulo_b", lambda: modulo("pe_modulo_b", 9.6, 2502, puertas=(1.6,), que=("respiradero", "equipo", "solar", "baliza"))),
        ("pe_modulo_c", lambda: modulo_doble("pe_modulo_c", 2503)),
        ("pe_modulo_cristal", lambda: modulo_cristal("pe_modulo_cristal", 2504)),
        ("pe_palafito_a", lambda: palafito("pe_palafito_a", 7.0, 2511)),
        ("pe_palafito_b", lambda: palafito("pe_palafito_b", 9.0, 2512)),
        ("pe_caseta_a", lambda: caseta("pe_caseta_a", 2521, parab=True)),
        ("pe_caseta_b", lambda: caseta("pe_caseta_b", 2522, L=5.6, W=4.4, H=3.6)),
        ("pe_caseta_pilote", lambda: caseta("pe_caseta_pilote", 2523, pilote=True, parab=True)),
        ("pe_pasarela", lambda: pasarela("pe_pasarela", 4.0, True, 2531)),
        ("pe_pasarela_baja", lambda: pasarela("pe_pasarela_baja", 4.0, False, 2532)),
        ("pe_pista", pista), ("pe_ranura", ranura), ("pe_bahia", bahia),
        ("pe_terminal", terminal), ("pe_almacen", almacen),
        ("pe_cantina", cantina), ("pe_tienda", tienda),
        # setas
        ("pe_seta_cian", lambda: seta_gigante("pe_seta_cian", 2601, 11.0, 5.0, "seta_cian", "brillo_cian", "brillo_cian", curva=0.4)),
        ("pe_seta_verde", lambda: seta_gigante("pe_seta_verde", 2602, 8.0, 3.6, "seta_verde", "brillo_verde", "brillo_verde", curva=-0.6)),
        ("pe_seta_morada", lambda: seta_gigante("pe_seta_morada", 2603, 9.5, 3.0, "seta_morada", "brillo_morado", "brillo_morado", curva=1.2, plano=True)),
        ("pe_seta_roja", lambda: seta_gigante("pe_seta_roja", 2604, 7.0, 4.2, "seta_roja", "brillo_blanco", "brillo_blanco", curva=0.5)),
        ("pe_seta_naranja", lambda: seta_gigante("pe_seta_naranja", 2605, 5.5, 2.4, "seta_naranja", "brillo_naranja", "brillo_naranja", curva=-0.3, plano=True)),
        ("pe_seta_azul", lambda: seta_gigante("pe_seta_azul", 2606, 6.0, 2.0, "seta_cian", "brillo_cian", "brillo_cian", curva=0.9, plano=True)),
        ("pe_setas_a", lambda: setas("pe_setas_a", 2611, 9, ("seta_cian", "seta_morada"), ("brillo_cian", "brillo_morado"))),
        ("pe_setas_b", lambda: setas("pe_setas_b", 2612, 8, ("seta_verde", "seta_cian"), ("brillo_verde", "brillo_cian"), radio=1.2)),
        ("pe_setas_c", lambda: setas("pe_setas_c", 2613, 7, ("seta_morada", "seta_roja"), ("brillo_morado", "brillo_rosa"), radio=1.0, alto=(0.25, 0.8))),
        # arboles
        ("pe_cipres_a", lambda: cipres("pe_cipres_a", 2621, 16.0)),
        ("pe_cipres_b", lambda: cipres("pe_cipres_b", 2622, 21.0, 1.15)),
        ("pe_cipres_c", lambda: cipres("pe_cipres_c", 2623, 12.0, 0.85)),
        ("pe_pino_morado_a", lambda: pino_morado("pe_pino_morado_a", 2631, 10.0, 4)),
        ("pe_pino_morado_b", lambda: pino_morado("pe_pino_morado_b", 2632, 14.0, 5, 0.9)),
        ("pe_paraguas", lambda: paraguas("pe_paraguas", 2641, 10.0)),
        # cristales, plantas, agua, rocas
        ("pe_cristal_cian", lambda: cristales("pe_cristal_cian", 2651, 6, 9.0, "cristal_e_cian")),
        ("pe_cristal_blanco", lambda: cristales("pe_cristal_blanco", 2652, 5, 13.0, "cristal_e_blanco")),
        ("pe_cristal_verde", lambda: cristales("pe_cristal_verde", 2653, 7, 5.0, "cristal_e_verde")),
        ("pe_planta_roja", lambda: planta("pe_planta_roja", 2661, "planta_roja")),
        ("pe_planta_turquesa", lambda: planta("pe_planta_turquesa", 2662, "planta_turquesa", n=12, largo=0.9, ancho=0.14, alza=0.7)),
        ("pe_hoja_grande", lambda: hoja_grande("pe_hoja_grande", 2663)),
        ("pe_juncos", lambda: juncos("pe_juncos", 2664)),
        ("pe_nenufares", lambda: nenufares("pe_nenufares", 2665)),
        ("pe_charca_a", lambda: charca("pe_charca_a", 2681, 7.0, 5.0)),
        ("pe_charca_b", lambda: charca("pe_charca_b", 2682, 11.0, 7.0)),
        ("pe_charca_c", lambda: charca("pe_charca_c", 2683, 16.0, 11.0)),
        ("pe_roca_a", lambda: roca("pe_roca_a", 2671, 3.0, 1.6, 2.4)), ("pe_roca_b", lambda: roca("pe_roca_b", 2672, 5.0, 2.4, 4.0)),
        ("pe_roca_c", lambda: roca("pe_roca_c", 2673, 1.6, 0.9, 1.3)),
        # atrezzo
        ("pe_farola", farola), ("pe_baliza", baliza), ("pe_farolillo", farolillo), ("pe_cultivo", cultivo),
        ("pe_carro_cajas", lambda: carro("pe_carro_cajas", True)), ("pe_carro_vacio", lambda: carro("pe_carro_vacio", False)),
        ("pe_cajas_a", lambda: adapta(lambda: _D["p_cajas"]("pe_cajas_a", 2751, 2), "pe_cajas_a")),
        ("pe_cajas_b", lambda: adapta(lambda: _D["p_cajas"]("pe_cajas_b", 2752, 4), "pe_cajas_b")),
        ("pe_barriles", lambda: adapta(lambda: _D["p_barriles"]("pe_barriles", 2753, 4), "pe_barriles")),
        ("pe_banco", lambda: adapta(T["banco"], "pe_banco")),
        ("pe_paneles", lambda: adapta(T["paneles"], "pe_paneles")),
        ("pe_generador", lambda: adapta(T["generador"], "pe_generador")),
        ("pe_contenedor_a", lambda: adapta(lambda: T["contenedor"]("pt_contenedor_a", 2761, "naranja_e"), "pe_contenedor_a")),
        ("pe_contenedor_b", lambda: adapta(lambda: T["contenedor"]("pt_contenedor_b", 2762, "casco_e"), "pe_contenedor_b")),
        ("pe_grua", lambda: adapta(T["grua"], "pe_grua")),
        ("pe_parabolica", lambda: adapta(T["parabolica"], "pe_parabolica")),
        ("pe_torre_radio", lambda: adapta(T["torre_radio"], "pe_torre_radio")),
        ("pe_tanques", lambda: adapta(T["tanques"], "pe_tanques")),
        ("pe_mastil", lambda: adapta(T["mastil"], "pe_mastil")),
        ("pe_rover", lambda: adapta(T["vehiculo_rover"], "pe_rover")),
    ]
    for d in range(10):
        out.append(("pe_dig_%d" % d, (lambda d=d: pieza_digito(d))))
    return out


def construye_todo(solo=None):
    for o in list(bpy.data.objects):
        if o.name.startswith("pe_") or (o.name.startswith("pt_") and solo is None):
            bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.name.startswith("pe_") and me.users == 0:
            bpy.data.meshes.remove(me)
    obs = []
    for nombre, fn in _piezas():
        if solo and nombre not in solo:
            continue
        obs.append(fn())
    return obs


def _escribe(datos):
    for ruta in (os.path.join(SALIDA, "kit.json"), SERVIDOR):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(datos, f, indent=0)


def genera_todo():
    obs = construye_todo()
    res = [(ob.name, exporta(ob, ob.name), len(ob.data.polygons)) for ob in obs]
    datos = {"piezas": COLISIONES, "anclas": ANCLAS, "huellas": HUELLAS, "alturas": ALTURAS}
    try:
        with open(SERVIDOR, encoding="utf-8") as f:
            viejo = json.load(f)
        for clave in ("piezas", "anclas", "huellas", "alturas"):
            datos[clave].update({k: v for k, v in viejo.get(clave, {}).items() if k.startswith("pei_")})
        if "interior" in viejo:
            datos["interior"] = viejo["interior"]
    except Exception:
        pass
    _escribe(datos)
    return res


def genera_solo(nombres):
    """Regenera solo esas piezas y las mezcla en el kit.json que ya hay."""
    obs = construye_todo(nombres)
    res = [(ob.name, exporta(ob, ob.name), len(ob.data.polygons)) for ob in obs]
    try:
        with open(SERVIDOR, encoding="utf-8") as f:
            viejo = json.load(f)
    except Exception:
        viejo = {}
    for clave, nueva in (("piezas", COLISIONES), ("anclas", ANCLAS), ("huellas", HUELLAS), ("alturas", ALTURAS)):
        viejo.setdefault(clave, {}).update({k: v for k, v in nueva.items() if k in nombres})
    _escribe(viejo)
    return res


if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    for nombre, kb, caras in genera_todo():
        print("[EXOTICO] %-26s %4d KB  %5d caras" % (nombre, kb, caras))
