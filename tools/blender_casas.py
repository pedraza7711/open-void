# Estilos de casa (fachada, tejado e interior) para las viviendas, exportados a GLB.
#
# Se ejecuta DENTRO de Blender (MCP: execute_blender_code con
# exec(open(RUTA, encoding="utf-8").read())). Reutiliza Pieza y material() de
# blender_decoracion.py: se ejecuta solo la parte de definiciones de ese archivo
# (hasta la lista del catalogo), sin generar ni exportar ninguna decoracion.
#
# Cada estilo es una CASCARA: paredes con sus huecos de puerta y ventanas, techo,
# fachada y adornos, todo en las MEDIDAS de la casa del juego. Las cajas de
# colision y las reglas de decoracion del servidor no cambian: la casa de dentro
# mide lo mismo en todos los estilos (9 x 7 x 3 m, puerta de 1,8 x 2,3 en la
# pared delantera). Lo que cambia es lo que se ve por fuera y por dentro.
#
# Inspirados en las casas de jugador de Star Wars Galaxies -Adobe, Marmol,
# Cristal, generica y un bunker-, pero con diseno propio.
#
# CONVENCION: origen en el centro de la casa a nivel de cubierta. En Blender la
# PUERTA esta en y = -3,5 (el exportador pasa (x, y, z) a (x, z, -y): en Godot
# queda en z = +3,5, que es donde el juego pone la puerta).

import bpy
import bmesh
import json
import math
import os
from mathutils import Vector

# --- El marco comun: material() y Pieza, sin ejecutar el catalogo ---
_ruta_base = r"E:\naves mmo\tools\blender_decoracion.py"
_texto = open(_ruta_base, encoding="utf-8").read()
_corte = _texto.index("# id, funcion, nombre, categoria")
_espacio = {}
exec(_texto[:_corte], _espacio)
material = _espacio["material"]
Pieza = _espacio["Pieza"]

SALIDA_CASAS = r"E:\naves mmo\client\assets\casas"
os.makedirs(SALIDA_CASAS, exist_ok=True)

# Medidas de la casa (espejo de PlanetHousing.gd).
ANCHO, FONDO, ALTO, GROSOR = 9.0, 7.0, 3.0, 0.35
IX, IY = ANCHO / 2 - GROSOR / 2, FONDO / 2 - GROSOR / 2      # cara interior: 4,325 x 3,325
MX, MY = ANCHO / 2, FONDO / 2                                  # plano medio: 4,5 x 3,5
PUERTA_A, PUERTA_H = 1.8, 2.3
TECHO_G, VUELO = 0.4, 0.6


# ------------------------------------------------------------
#  Ayudantes de geometria
# ------------------------------------------------------------

def ab(p, x0, x1, y0, y1, z0, z1, mi):
    """Caja por limites (x0..x1, y0..y1, z0..z1)."""
    if x1 - x0 < 1e-6 or y1 - y0 < 1e-6 or z1 - z0 < 1e-6:
        return
    p.hexa([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
            (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], mi)


def recorta(u0, u1, z0, z1, huecos):
    """Rectangulos que cubren [u0,u1]x[z0,z1] menos los huecos (u0,u1,z0,z1)."""
    cortes = sorted(set([u0, u1] + [c for h in huecos for c in (max(h[0], u0), min(h[1], u1))]))
    out = []
    for a, b in zip(cortes, cortes[1:]):
        if b - a < 1e-6:
            continue
        en = [h for h in huecos if h[0] <= a + 1e-9 and h[1] >= b - 1e-9]
        zc = z0
        for h in sorted(en, key=lambda h: h[2]):
            if h[2] > zc:
                out.append((a, b, zc, h[2]))
            zc = max(zc, h[3])
        if z1 > zc:
            out.append((a, b, zc, z1))
    return out


def capa(p, lado, d0, d1, huecos, mi, z0=0.0, z1=ALTO, u_ext=None):
    """Una capa de pared entre dos profundidades d0<d1 medidas desde el eje del
    edificio hacia fuera (para F/B es |y|, para L/R es |x|), con huecos."""
    if lado in ("F", "B"):
        u0, u1 = (-(MX + GROSOR / 2), MX + GROSOR / 2) if u_ext is None else u_ext
    else:
        u0, u1 = (-MY, MY) if u_ext is None else u_ext
    for (a, b, c, d) in recorta(u0, u1, z0, z1, huecos):
        if lado == "F":
            ab(p, a, b, -d1, -d0, c, d, mi)
        elif lado == "B":
            ab(p, a, b, d0, d1, c, d, mi)
        elif lado == "L":
            ab(p, -d1, -d0, a, b, c, d, mi)
        else:
            ab(p, d0, d1, a, b, c, d, mi)


def pared(p, lado, huecos, mi_int, mi_ext, extra=0.0, z1=ALTO):
    """Pared completa: capa interior (hasta el plano medio) y capa exterior."""
    if lado in ("F", "B"):
        capa(p, lado, IY, MY, huecos, mi_int, z1=z1, u_ext=(-MX, MX))
        capa(p, lado, MY, MY + GROSOR / 2 + extra, huecos, mi_ext, z1=z1,
             u_ext=(-(MX + GROSOR / 2 + extra), MX + GROSOR / 2 + extra))
    else:
        capa(p, lado, IX, MX, huecos, mi_int, z1=z1, u_ext=(-IY, IY))
        capa(p, lado, MX, MX + GROSOR / 2 + extra, huecos, mi_ext, z1=z1, u_ext=(-MY, MY))


def vidrio(p, lado, hueco, mi, prof=None):
    """Cristal en el plano medio de la pared, tapando el hueco."""
    a, b, c, d = hueco
    m = MY if lado in ("F", "B") else MX
    e = 0.012
    if lado == "F":
        ab(p, a, b, -m - e, -m + e, c, d, mi)
    elif lado == "B":
        ab(p, a, b, m - e, m + e, c, d, mi)
    elif lado == "L":
        ab(p, -m - e, -m + e, a, b, c, d, mi)
    else:
        ab(p, m - e, m + e, a, b, c, d, mi)


def marco(p, lado, hueco, mi, ancho=0.07, fuera=0.09, dentro=0.0, extra=0.0):
    """Marco alrededor de un hueco, en la cara exterior (y opcionalmente interior)."""
    a, b, c, d = hueco
    w = ancho

    def caja_lado(u0, u1, z0, z1, exterior):
        if lado in ("F", "B"):
            base = (MY + GROSOR / 2 + extra) if exterior else IY
            sg = -1 if lado == "F" else 1
            p0, p1 = (base, base + fuera) if exterior else (base - dentro, base)
            y0, y1 = sorted((sg * p0, sg * p1))
            ab(p, u0, u1, y0, y1, z0, z1, mi)
        else:
            base = (MX + GROSOR / 2 + extra) if exterior else IX
            sg = -1 if lado == "L" else 1
            p0, p1 = (base, base + fuera) if exterior else (base - dentro, base)
            x0, x1 = sorted((sg * p0, sg * p1))
            ab(p, x0, x1, u0, u1, z0, z1, mi)
    # se usan z0/z1 de la caja, no las del hueco
    for exterior in ([True] + ([False] if dentro > 0 else [])):
        z0 = c - w
        z1 = c
        caja_lado(a - w, b + w, z0, z1, exterior)          # alfeizar
        z0 = d
        z1 = d + w
        caja_lado(a - w, b + w, z0, z1, exterior)          # dintel
        caja_lado(a - w, a, c, d, exterior)                # jambas
        caja_lado(b, b + w, c, d, exterior)


def sector_xz(p, cx, cy, cz, r0, r1, a1, a2, espesor, mi):
    """Trozo de corona circular en un plano vertical XZ, con `espesor` en Y."""
    def pt(r, a, sy):
        return (cx + math.cos(a) * r, cy + sy * espesor / 2, cz + math.sin(a) * r)
    p.hexa([pt(r0, a1, -1), pt(r1, a1, -1), pt(r1, a2, -1), pt(r0, a2, -1),
            pt(r0, a1, 1), pt(r1, a1, 1), pt(r1, a2, 1), pt(r0, a2, 1)], mi)


def arco_xz(p, cx, cy, cz, r0, r1, espesor, mi, n=10, a0=0.0, a1=math.pi):
    for k in range(n):
        u = a0 + (a1 - a0) * k / n
        v = a0 + (a1 - a0) * (k + 1) / n
        sector_xz(p, cx, cy, cz, r0, r1, u, v, espesor, mi)


def prisma_techo(p, x0, x1, y0, y1, z0, xr0, xr1, yr0, yr1, z1, mi):
    """Tronco de piramide: base (x0..x1, y0..y1) a z0, arriba (xr0..xr1, yr0..yr1) a z1."""
    p.hexa([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
            (xr0, yr0, z1), (xr1, yr0, z1), (xr1, yr1, z1), (xr0, yr1, z1)], mi)


def techo_plano(p, mi_int, mi_ext, z_ext=TECHO_G, vuelo=VUELO, extra=0.0):
    """Cielo raso (cara de dentro) y losa de arriba, con vuelo."""
    ab(p, -MX, MX, -MY, MY, ALTO, ALTO + 0.05, mi_int)
    v = vuelo + extra
    ab(p, -(MX + GROSOR / 2 + v), MX + GROSOR / 2 + v, -(MY + GROSOR / 2 + v), MY + GROSOR / 2 + v,
       ALTO + 0.05, ALTO + z_ext, mi_ext)


def cerrar(p, nombre):
    """Convierte la pieza en objeto y le pone el nombre."""
    return p.objeto(nombre)


# ------------------------------------------------------------
#  Materiales comunes
# ------------------------------------------------------------
VIDRIO_C = material("casa_vidrio", (0.55, 0.75, 0.88), 0.05, 0.0, (0.35, 0.55, 0.75), 0.9, 0.35)
VIDRIO_AZUL = material("casa_vidrio_azul", (0.30, 0.55, 0.85), 0.05, 0.0, (0.15, 0.40, 0.75), 1.2, 0.40)
def cielo(nombre, color, fuerza=0.55):
    """Cielo raso: con luz propia suave, porque la bombilla queda casi a su altura y lo
    ilumina de refilon."""
    return material(nombre, color, 0.9, 0.0, color, fuerza)


VIDRIO_LAVA = material("casa_vidrio_lava", (0.95, 0.40, 0.08), 0.05, 0.0, (1.0, 0.38, 0.05), 3.0, 0.60)



# ------------------------------------------------------------
#  Ayudantes de composicion (comunes a todos los estilos)
# ------------------------------------------------------------

class Lote:
    """Los materiales de una casa, con nombre: L.add('adobe', color, ...) devuelve su indice."""
    def __init__(self, prefijo):
        self.pre = prefijo
        self.ms = []

    def add(self, k, color, rug=0.8, metal=0.0, emis=None, fuerza=0.0, alfa=1.0):
        self.ms.append(material(self.pre + "_" + k, color, rug, metal, emis, fuerza, alfa))
        return len(self.ms) - 1

    def usa(self, mat):
        self.ms.append(mat)
        return len(self.ms) - 1

    def pieza(self):
        return Pieza(self.ms)


def W(f, b, l, r=None):
    """Huecos de ventana por lado: F(rente), B(ack), L, R."""
    return {"F": f, "B": b, "L": l, "R": l if r is None else r}


def dist_ext(lado, extra):
    """Distancia del eje a la cara exterior de la pared."""
    return (MY if lado in ("F", "B") else MX) + GROSOR / 2 + extra


def pos_ext(lado, u, o, extra):
    """(x, y) de un punto a `o` metros de la cara exterior, en la coordenada u del lado."""
    m = dist_ext(lado, extra) + o
    return {"F": (u, -m), "B": (u, m), "L": (-m, u), "R": (m, u)}[lado]


def ext(p, lado, u0, u1, z0, z1, o0, o1, extra, mi):
    """Caja pegada por fuera de una pared: de o0 a o1 metros de su cara exterior."""
    a, b = dist_ext(lado, extra) + o0, dist_ext(lado, extra) + o1
    if lado == "F":
        ab(p, u0, u1, -b, -a, z0, z1, mi)
    elif lado == "B":
        ab(p, u0, u1, a, b, z0, z1, mi)
    elif lado == "L":
        ab(p, -b, -a, u0, u1, z0, z1, mi)
    else:
        ab(p, a, b, u0, u1, z0, z1, mi)


def banda(p, extra, z0, z1, o0, o1, mi, puerta=True):
    """Anillo alrededor del edificio (zocalo, franja, cornisa). Deja libre la puerta."""
    ex, ey = MX + GROSOR / 2 + extra, MY + GROSOR / 2 + extra
    ab(p, -(ex + o1), ex + o1, ey + o0, ey + o1, z0, z1, mi)
    ab(p, -(ex + o1), -(ex + o0), -(ey + o0), ey + o0, z0, z1, mi)
    ab(p, ex + o0, ex + o1, -(ey + o0), ey + o0, z0, z1, mi)
    if puerta and z0 < PUERTA_H:
        g = PUERTA_A / 2 + 0.25
        ab(p, -(ex + o1), -g, -(ey + o1), -(ey + o0), z0, z1, mi)
        ab(p, g, ex + o1, -(ey + o1), -(ey + o0), z0, z1, mi)
    else:
        ab(p, -(ex + o1), ex + o1, -(ey + o1), -(ey + o0), z0, z1, mi)


def muros(p, cfg, INT, EXT, VD, MARCO=None, ancho=0.07, fuera=0.09, dentro=0.0):
    """Las cuatro paredes con la puerta delantera y las ventanas de cfg['ven'], con cristal y marco."""
    extra = cfg["extra"]
    puerta = (-PUERTA_A / 2, PUERTA_A / 2, 0.0, PUERTA_H)
    v = cfg["ven"]
    for lado in ("F", "B", "L", "R"):
        pared(p, lado, ([puerta] if lado == "F" else []) + v[lado], INT, EXT, extra=extra)
    for lado in ("F", "B", "L", "R"):
        for h in v[lado]:
            vidrio(p, lado, h, VD)
            if MARCO is not None:
                marco(p, lado, h, MARCO, ancho=ancho, fuera=fuera, dentro=dentro, extra=extra)


def marco_puerta(p, extra, mi, w=0.14, fondo=0.12, alto=PUERTA_H):
    """Jambas y dintel de la puerta por fuera."""
    a = PUERTA_A / 2
    ext(p, "F", -a - w, -a, 0.0, alto + w, 0.0, fondo, extra, mi)
    ext(p, "F", a, a + w, 0.0, alto + w, 0.0, fondo, extra, mi)
    ext(p, "F", -a - w, a + w, alto, alto + w, 0.0, fondo, extra, mi)


def escalon(p, extra, mi, ancho=1.5, fondo=0.7, alto=0.10):
    """Escalon de entrada (visual: el suelo de verdad lo pone el juego)."""
    ext(p, "F", -ancho, ancho, 0.0, alto, 0.0, fondo, extra, mi)


def farol(p, lado, u, z, extra, sop, luz, r=0.09):
    """Farol de pared: ménsula y bombilla encendida."""
    ext(p, lado, u - 0.03, u + 0.03, z - 0.12, z + 0.06, 0.0, 0.08, extra, sop)
    x, y = pos_ext(lado, u, 0.14, extra)
    p.esfera(x, y, z, r, luz, lados=8, anillos=5)


def maceta(p, x, y, pot, planta, r=0.24, h=0.34):
    p.cil(x, y, 0.0, r * 0.75, r, h, pot, lados=10)
    p.esfera(x, y, h + r * 0.45, r * 0.95, planta, lados=8, anillos=5, achat=0.85)


def cupula(p, cx, cy, z0, r, h, mi, lados=20, anillos=8):
    """Media esfera achatada (solo la parte de arriba: no cuelga dentro de la casa)."""
    b = len(p.v)
    p.v.append((cx, cy, z0 + h))
    for i in range(1, anillos + 1):
        fi = (math.pi / 2) * i / anillos
        for k in range(lados):
            a = 2 * math.pi * k / lados
            p.v.append((cx + math.sin(fi) * math.cos(a) * r, cy + math.sin(fi) * math.sin(a) * r, z0 + math.cos(fi) * h))
    for k in range(lados):
        p.f.append(([b, b + 1 + (k + 1) % lados, b + 1 + k], mi))
    for i in range(anillos - 1):
        r0 = b + 1 + i * lados
        r1 = r0 + lados
        for k in range(lados):
            k2 = (k + 1) % lados
            p.f.append(([r0 + k, r0 + k2, r1 + k2, r1 + k], mi))
    ult = b + 1 + (anillos - 1) * lados
    p.f.append((list(range(ult + lados - 1, ult - 1, -1)), mi))


def domo(p, x, y, zt, r, mi_t, mi_d, tambor=0.35, h=None):
    """Tambor y cupula encima de la losa."""
    p.cil(x, y, zt, r + 0.05, r + 0.05, tambor, mi_t, lados=20)
    cupula(p, x, y, zt + tambor, r, h if h is not None else r * 0.85, mi_d)


def cono(p, x, y, z0, r, h, mi, lados=12):
    p.cil(x, y, z0, r, 0.02, h, mi, lados=lados)


def losa(p, CI, EXT, extra, vuelo, grosor=TECHO_G):
    """Cielo raso (cara de dentro) y losa de arriba con vuelo. Devuelve (e, f, zt)."""
    ab(p, -MX, MX, -MY, MY, ALTO, ALTO + 0.05, CI)
    e = MX + GROSOR / 2 + extra + vuelo
    f = MY + GROSOR / 2 + extra + vuelo
    ab(p, -e, e, -f, f, ALTO + 0.05, ALTO + grosor, EXT)
    return e, f, ALTO + grosor


def pretil(p, e, f, zt, h, t, mi):
    ab(p, -e, e, -f, -f + t, zt, zt + h, mi)
    ab(p, -e, e, f - t, f, zt, zt + h, mi)
    ab(p, -e, -e + t, -f + t, f - t, zt, zt + h, mi)
    ab(p, e - t, e, -f + t, f - t, zt, zt + h, mi)


def almenas(p, e, f, zt, mi, h=0.42, w=0.42, paso=0.84, t=0.24):
    x = -e + 0.05
    while x + w <= e:
        ab(p, x, x + w, -f, -f + t, zt, zt + h, mi)
        ab(p, x, x + w, f - t, f, zt, zt + h, mi)
        x += paso
    y = -f + t + 0.3
    while y + w <= f - t - 0.2:
        ab(p, -e, -e + t, y, y + w, zt, zt + h, mi)
        ab(p, e - t, e, y, y + w, zt, zt + h, mi)
        y += paso


def balaustrada(p, e, f, zt, mi, h=0.7, paso=0.55, r=0.055):
    x = -e + 0.15
    while x <= e - 0.1:
        for y in (-f + 0.1, f - 0.1):
            p.cil(x, y, zt, r, r, h, mi, lados=6)
        x += paso
    y = -f + 0.15 + paso
    while y <= f - 0.2:
        for x in (-e + 0.1, e - 0.1):
            p.cil(x, y, zt, r, r, h, mi, lados=6)
        y += paso
    ab(p, -e, e, -f + 0.03, -f + 0.17, zt + h, zt + h + 0.07, mi)
    ab(p, -e, e, f - 0.17, f - 0.03, zt + h, zt + h + 0.07, mi)
    ab(p, -e + 0.03, -e + 0.17, -f + 0.17, f - 0.17, zt + h, zt + h + 0.07, mi)
    ab(p, e - 0.17, e - 0.03, -f + 0.17, f - 0.17, zt + h, zt + h + 0.07, mi)


def pergola(p, x0, x1, y0, y1, z0, alto, poste, viga, tela=None):
    """Cenador: cuatro postes, vigas cruzadas y, si se quiere, una tela encima."""
    for x in (x0, x1):
        for y in (y0, y1):
            ab(p, x - 0.07, x + 0.07, y - 0.07, y + 0.07, z0, z0 + alto, poste)
    n = max(3, int((x1 - x0) / 0.45))
    for k in range(n + 1):
        x = x0 + (x1 - x0) * k / n
        ab(p, x - 0.04, x + 0.04, y0 - 0.15, y1 + 0.15, z0 + alto, z0 + alto + 0.08, viga)
    ab(p, x0 - 0.1, x0 + 0.02, y0 - 0.08, y1 + 0.08, z0 + alto - 0.12, z0 + alto, viga)
    ab(p, x1 - 0.02, x1 + 0.1, y0 - 0.08, y1 + 0.08, z0 + alto - 0.12, z0 + alto, viga)
    if tela is not None:
        ab(p, x0 - 0.1, x1 + 0.1, y0 - 0.1, y1 + 0.1, z0 + alto + 0.08, z0 + alto + 0.11, tela)


def chimenea(p, x, y, zt, h, mi, tapa, ancho=0.5):
    ab(p, x - ancho / 2, x + ancho / 2, y - ancho / 2, y + ancho / 2, zt, zt + h, mi)
    ab(p, x - ancho / 2 - 0.06, x + ancho / 2 + 0.06, y - ancho / 2 - 0.06, y + ancho / 2 + 0.06, zt + h, zt + h + 0.08, tapa)


def antena(p, x, y, zt, h, mi, punta):
    p.tubo((x, y, zt), (x, y, zt + h), 0.04, 0.02, mi, lados=6)
    p.tubo((x - 0.3, y, zt + h * 0.75), (x + 0.3, y, zt + h * 0.75), 0.02, 0.02, mi, lados=5)
    p.esfera(x, y, zt + h + 0.02, 0.06, punta, lados=6, anillos=4)


def tanque(p, x, y, zt, r, h, mi, pata, lados=14):
    for a_ in (0.4, 2.0, 3.6, 5.2):
        p.tubo((x + math.cos(a_) * r * 0.7, y + math.sin(a_) * r * 0.7, zt), (x + math.cos(a_) * r * 0.7, y + math.sin(a_) * r * 0.7, zt + 0.5), 0.04, 0.04, pata, lados=5)
    p.cil(x, y, zt + 0.5, r, r, h, mi, lados=lados)
    cono(p, x, y, zt + 0.5 + h, r, r * 0.45, mi, lados=lados)


def escalera_lateral(p, lado, y0, zt, extra, mi, pasos=8, ancho=0.9, largo=3.4):
    """Escalera exterior de obra pegada a una pared lateral, hasta la azotea."""
    m = dist_ext(lado, extra) + 0.02
    sg = 1 if lado == "R" else -1
    dy = largo / pasos
    for k in range(pasos):
        a, b = m, m + ancho
        ab(p, min(sg * a, sg * b), max(sg * a, sg * b), y0 + k * dy, y0 + (k + 1) * dy, 0.0, zt * (k + 1) / pasos - 0.02, mi)


def toldo_rayado(p, u0, u1, z, extra, prof, mi_a, mi_b, n=6, sube=0.32):
    """Toldo a rayas sobre una ventana de la fachada."""
    yw = -dist_ext("F", extra)
    for k in range(n):
        a = u0 + (u1 - u0) * k / n
        b = u0 + (u1 - u0) * (k + 1) / n
        mi = mi_a if k % 2 == 0 else mi_b
        p.hexa([(a, yw, z + sube), (b, yw, z + sube), (b, yw - prof, z), (a, yw - prof, z),
                (a, yw, z + sube + 0.03), (b, yw, z + sube + 0.03), (b, yw - prof, z + 0.03), (a, yw - prof, z + 0.03)], mi)


def rodapie(p, mi, alto=0.10, moldura=None, z_moldura=0.09):
    """Rodapie (y, si se pide, moldura de techo) pegado a las cuatro paredes de dentro."""
    for (x0, x1, y0, y1) in ((-IX, IX, -IY, -IY + 0.02), (-IX, IX, IY - 0.02, IY),
                              (-IX, -IX + 0.02, -IY, IY), (IX - 0.02, IX, -IY, IY)):
        ab(p, x0, x1, y0, y1, 0.0, alto, mi)
        if moldura is not None:
            ab(p, x0, x1, y0, y1, ALTO - z_moldura, ALTO, moldura)


def cartel_puerta(p, extra, mi, luz):
    """Placa con el numero de la casa junto a la puerta."""
    ext(p, "F", 1.15, 1.45, 1.55, 1.75, 0.0, 0.03, extra, mi)
    ext(p, "F", 1.20, 1.40, 1.60, 1.70, 0.03, 0.045, extra, luz)


def puerta_comun(p, cfg, mi_marco, mi_sop, mi_luz, mi_escalon, marco_ancho=0.14, lamparas=True, z_lampara=1.95):
    """Marco de puerta, escalon y dos faroles: lo que llevan todas las casas."""
    extra = cfg["extra"]
    marco_puerta(p, extra, mi_marco, marco_ancho)
    escalon(p, extra, mi_escalon)
    if lamparas:
        farol(p, "F", -1.45, z_lampara, extra, mi_sop, mi_luz)
        farol(p, "F", 1.45, z_lampara, extra, mi_sop, mi_luz)


# ============================================================
#  ADOBE: adobe de arenisca, cupulas y vigas de madera
# ============================================================

ADO_VEN = {
    "base": W([(-3.4, -2.3, 1.3, 2.2), (2.3, 3.4, 1.3, 2.2)], [(-2.6, -1.4, 1.3, 2.2), (1.4, 2.6, 1.3, 2.2)],
             [(-2.0, -0.9, 1.3, 2.2), (0.9, 2.0, 1.3, 2.2)]),
    "rendijas": W([(-3.6, -3.4, 1.4, 2.5), (-2.6, -2.4, 1.4, 2.5), (2.4, 2.6, 1.4, 2.5), (3.4, 3.6, 1.4, 2.5)],
                  [(-0.2, 0.2, 1.4, 2.5)], [(-1.6, -1.3, 1.4, 2.5), (1.3, 1.6, 1.4, 2.5)]),
    "anchas": W([(-3.9, -2.0, 1.0, 2.1), (2.0, 3.9, 1.0, 2.1)], [(-3.0, -1.0, 1.0, 2.1), (1.0, 3.0, 1.0, 2.1)],
                [(-2.4, -0.6, 1.0, 2.1), (0.6, 2.4, 1.0, 2.1)]),
    "pocas": W([(-3.4, -2.3, 1.3, 2.2), (2.3, 3.4, 1.3, 2.2)], [(-1.0, 1.0, 1.3, 2.2)], [(-1.0, 1.0, 1.3, 2.2)]),
}

ADO_VARIANTES = [
    dict(id="adobe", nombre="Adobe de Adobe", extra_precio=300,
         desc="Arenisca y vigas de madera, con dos cúpulas y toldo de lona. Fresca en el desierto.",
         ven="base", feats=["postigos", "toldo", "vigas", "depurador", "zocalo"],
         dom=[(-1.6, 0.6, 2.0), (2.7, -1.3, 1.25)]),
    dict(id="adobe_granja", nombre="Granja de humedad", extra_precio=350,
         desc="Casa de colono con cúpula grande, vaporizadores de humedad en el patio y escalera a la azotea.",
         ven="base", feats=["postigos", "vigas", "vaporizadores", "escalera", "barriles", "zocalo", "depurador"],
         dom=[(0.0, 0.4, 2.3)], vap=[(-6.3, 1.2), (6.5, 2.6), (-6.3, -2.2)],
         pal=dict(adobe=(0.78, 0.55, 0.36), claro=(0.88, 0.70, 0.52), cupula=(0.84, 0.62, 0.42))),
    dict(id="adobe_cantina", nombre="Cantina de Mos Eisley", extra_precio=450,
         desc="Arco en la puerta, toldos a rayas, azulejos azules y una terraza con cenador en la azotea.",
         ven="anchas", feats=["arco_puerta", "toldos_ventana", "azulejos", "pergola", "farolillos", "barriles", "zocalo"],
         dom=[(3.2, 1.8, 0.9)], pal=dict(adobe=(0.80, 0.64, 0.44), claro=(0.90, 0.78, 0.58), franja=(0.20, 0.36, 0.58))),
    dict(id="adobe_fortin", nombre="Fortín del desierto", extra_precio=550,
         desc="Muros gruesos con almenas, torreón en la esquina y ventanas estrechas: para quien no quiere visitas.",
         ven="rendijas", feats=["almenas", "torre", "escalera", "arco_puerta", "zocalo"], extra=0.30,
         pal=dict(adobe=(0.62, 0.48, 0.32), claro=(0.72, 0.58, 0.40), cupula=(0.66, 0.52, 0.34))),
    dict(id="adobe_mercader", nombre="Casa de mercader", extra_precio=500,
         desc="Tres cúpulas pequeñas, toldos a rayas rojas, barriles y un cenador con lona para vender a la sombra.",
         ven="base", feats=["postigos", "toldos_ventana", "pergola", "barriles", "arco_puerta", "farolillos", "zocalo", "vigas"],
         dom=[(-3.0, 1.6, 1.0), (0.0, 2.0, 1.2), (3.0, 1.6, 1.0)],
         pal=dict(adobe=(0.72, 0.52, 0.34), franja=(0.70, 0.22, 0.14))),
    dict(id="adobe_oasis", nombre="Casa del oasis", extra_precio=650,
         desc="Cúpula de azulejo azul, franja de mosaico, palmeras junto a la entrada y postigos verdes.",
         ven="pocas", feats=["postigos", "azulejos", "palmeras", "toldo", "zocalo", "depurador"],
         dom=[(-1.2, 0.0, 2.3), (3.0, 1.9, 1.0)], cupula_azul=True,
         pal=dict(adobe=(0.86, 0.76, 0.58), claro=(0.93, 0.85, 0.68), cupula=(0.16, 0.42, 0.62), franja=(0.14, 0.42, 0.55))),
]


def _adobe(cfg):
    pal = cfg.get("pal", {})
    c = lambda k, d: pal.get(k, d)
    n = cfg["id"]
    L = Lote(n)
    A = L.add("adobe", c("adobe", (0.74, 0.58, 0.37)), 1.0)
    AL = L.add("claro", c("claro", (0.84, 0.72, 0.52)), 1.0)
    ZO = L.add("zocalo", (0.55, 0.42, 0.27), 1.0)
    YE = L.add("yeso", (0.88, 0.78, 0.60), 1.0)
    VG = L.add("viga", (0.30, 0.20, 0.12), 0.9)
    TB = L.add("tabla", (0.42, 0.30, 0.18), 0.9)
    LN = L.add("lona", (0.78, 0.68, 0.50), 1.0)
    CU = L.add("cupula", c("cupula", (0.80, 0.65, 0.42)), 0.9 if cfg.get("cupula_azul") else 1.0)
    FR = L.add("franja", c("franja", (0.62, 0.30, 0.16)), 0.9)
    MT = L.add("metal", (0.32, 0.30, 0.28), 0.6, 0.6)
    VD = L.usa(VIDRIO_C)
    CI = L.add("cielo", (0.52, 0.38, 0.24), 0.9, 0.0, (0.52, 0.38, 0.24), 0.55)
    LZ = L.add("luz", (1.0, 0.85, 0.55), 0.4, 0.0, (1.0, 0.75, 0.35), 3.0)
    RJ = L.add("tela_roja", (0.72, 0.20, 0.14), 1.0)
    CR = L.add("tela_crema", (0.86, 0.80, 0.66), 1.0)
    HJ = L.add("hoja", (0.20, 0.42, 0.18), 0.9)
    TR = L.add("tronco", (0.40, 0.30, 0.20), 1.0)
    p = L.pieza()
    ex = cfg.get("extra", 0.22)
    cfg = dict(cfg, extra=ex, ven=ADO_VEN[cfg["ven"]])
    feats = cfg["feats"]
    muros(p, cfg, YE, A, VD, VG, ancho=0.08, fuera=0.10)

    if "postigos" in feats:
        for lado in ("F", "B", "L", "R"):
            for (a, b, c_, d) in cfg["ven"][lado]:
                for u in (a - 0.55, b + 0.05):
                    ext(p, lado, u, u + 0.5, c_, d, 0.02, 0.08, ex, TB)
    if "zocalo" in feats:
        banda(p, ex, 0.0, 0.50, 0.0, 0.07, ZO)
    banda(p, ex, 2.45, 2.52, 0.0, 0.05, FR)
    # esquinas redondeadas a base de pilastras
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.cil(sx * (MX + 0.175 + ex), sy * (MY + 0.175 + ex), 0.0, 0.16, 0.13, ALTO, AL, lados=8)

    # Puerta
    puerta_comun(p, cfg, VG, MT, LZ, ZO, marco_ancho=0.15)
    cartel_puerta(p, ex, TB, LZ)
    yf = -dist_ext("F", ex)
    if "toldo" in feats:
        ext(p, "F", -1.55, 1.55, 2.30, 2.38, 0.0, 0.05, ex, VG)
        p.hexa([(-1.55, yf - 0.05, 2.95), (1.55, yf - 0.05, 2.95), (1.55, yf - 0.05, 2.95), (-1.55, yf - 0.05, 2.95),
                (-1.55, yf - 1.35, 2.30), (1.55, yf - 1.35, 2.30), (1.55, yf - 1.31, 2.30), (-1.55, yf - 1.31, 2.30)], LN)
        for x in (-1.5, 1.5):
            p.tubo((x, yf - 1.30, 0.0), (x, yf - 1.30, 2.32), 0.06, 0.06, VG, lados=8)
    if "arco_puerta" in feats:
        for s in (-1, 1):
            ext(p, "F", s * 1.05 - 0.17, s * 1.05 + 0.17, 0.0, 2.75, 0.10, 0.26, ex, AL)
        ext(p, "F", -1.22, 1.22, PUERTA_H + 0.12, 2.85, 0.10, 0.26, ex, AL)
        arco_xz(p, 0.0, yf - 0.18, 2.85, 0.35, 0.55, 0.16, AL, n=8)
        ext(p, "F", -0.9, 0.9, PUERTA_H + 0.12, 2.35, 0.24, 0.27, ex, VG)
    if "vigas" in feats:
        for k in range(9):
            x = -4.0 + k * 1.0
            p.tubo((x, -(MY + 0.6 + ex), 2.72), (x, -(MY + 0.05 + ex), 2.72), 0.075, 0.075, VG, lados=8)
            p.tubo((x, MY + 0.05 + ex, 2.72), (x, MY + 0.6 + ex, 2.72), 0.075, 0.075, VG, lados=8)
        for k in range(6):
            y = -2.5 + k * 1.0
            p.tubo((-(MX + 0.6 + ex), y, 2.72), (-(MX + 0.05 + ex), y, 2.72), 0.075, 0.075, VG, lados=8)
            p.tubo((MX + 0.05 + ex, y, 2.72), (MX + 0.6 + ex, y, 2.72), 0.075, 0.075, VG, lados=8)
    if "azulejos" in feats:
        banda(p, ex, 0.95, 1.08, 0.0, 0.03, FR)
        banda(p, ex, 2.05, 2.15, 0.0, 0.03, FR)
    if "toldos_ventana" in feats:
        for (a, b, c_, d) in cfg["ven"]["F"]:
            toldo_rayado(p, a - 0.1, b + 0.1, d + 0.05, ex, 0.75, RJ, CR)
    if "farolillos" in feats:
        for x in (-3.5, 3.5):
            farol(p, "F", x, 2.55, ex, VG, LZ)
    if "barriles" in feats:
        for (x, y) in ((2.2, -(MY + 0.175 + ex + 0.55)), (2.75, -(MY + 0.175 + ex + 0.5)), (-2.2, -(MY + 0.175 + ex + 0.5))):
            p.cil(x, y, 0.0, 0.26, 0.26, 0.72, TB, lados=10)
            p.cil(x, y, 0.16, 0.275, 0.275, 0.04, MT, lados=10)
            p.cil(x, y, 0.52, 0.275, 0.275, 0.04, MT, lados=10)
        p.esfera(-2.85, -(MY + 0.175 + ex + 0.5), 0.3, 0.28, ZO, lados=10, anillos=6)
        p.cil(-2.85, -(MY + 0.175 + ex + 0.5), 0.52, 0.10, 0.12, 0.10, ZO, lados=8)
    if "palmeras" in feats:
        for (x, y) in ((-3.4, -(MY + 0.175 + ex + 0.7)), (3.6, -(MY + 0.175 + ex + 0.7))):
            p.tubo((x, y, 0.0), (x + 0.2, y, 2.7), 0.13, 0.08, TR, lados=8)
            for k in range(8):
                a_ = 2 * math.pi * k / 8
                p.lamina((x + 0.2, y, 2.7), (math.cos(a_), math.sin(a_), -0.4), 0.38, 1.15, 0.03, HJ, punta=0.15)
    if "vaporizadores" in feats:
        for (x, y) in cfg["vap"]:
            p.cil(x, y, 0.0, 0.34, 0.30, 0.45, MT, lados=10)
            p.tubo((x, y, 0.4), (x, y, 3.6), 0.11, 0.09, MT, lados=8)
            for z in (1.0, 1.7, 2.4, 3.1):
                p.cil(x, y, z, 0.42, 0.42, 0.035, MT, lados=12)
            cono(p, x, y, 3.6, 0.20, 0.35, MT, lados=8)
    if "escalera" in feats:
        escalera_lateral(p, "R", -3.3, ALTO + TECHO_G, ex, A)

    # Techo: cielo raso de tablas con vigas, losa de adobe con pretil, cupulas.
    e, f, zt = losa(p, CI, A, ex, VUELO + 0.15)
    for y in (-2.2, 0.0, 2.2):
        ab(p, -IX, IX, y - 0.10, y + 0.10, ALTO - 0.16, ALTO, VG)
    if "almenas" in feats:
        pretil(p, e, f, zt, 0.30, 0.24, AL)
        almenas(p, e, f, zt + 0.30, AL)
    else:
        pretil(p, e, f, zt, 0.30, 0.22, AL)
    for (x, y, r) in cfg.get("dom", []):
        domo(p, x, y, zt, r, A, CU, tambor=0.30)
        if r > 1.5:
            for a_ in (0.6, 2.2, 3.8, 5.4):
                p.esfera(x + math.cos(a_) * r * 0.85, y + math.sin(a_) * r * 0.85, zt + 0.78 + r * 0.16, 0.14, TB, lados=8, anillos=5, achat=0.5)
            p.tubo((x, y, zt + 0.3 + r * 0.85), (x, y, zt + 0.3 + r * 0.85 + 0.5), 0.05, 0.02, MT, lados=6)
    if "depurador" in feats:
        p.cil(3.9, 2.4, zt, 0.28, 0.24, 0.9, MT, lados=10)
        p.cil(3.9, 2.4, zt + 0.9, 0.34, 0.34, 0.06, MT, lados=10)
    if "torre" in feats:
        p.cil(-e + 0.95, f - 0.95, zt, 0.95, 0.85, 1.5, A, lados=14)
        pretil_t = 0.20
        p.cil(-e + 0.95, f - 0.95, zt + 1.5, 1.0, 1.0, pretil_t, AL, lados=14)
        cupula(p, -e + 0.95, f - 0.95, zt + 1.7, 0.7, 0.55, CU, lados=12, anillos=6)
        for k in range(4):
            a_ = k * math.pi / 2 + 0.4
            ab(p, -e + 0.95 + math.cos(a_) * 0.86 - 0.08, -e + 0.95 + math.cos(a_) * 0.86 + 0.08,
               f - 0.95 + math.sin(a_) * 0.86 - 0.08, f - 0.95 + math.sin(a_) * 0.86 + 0.08, zt + 0.7, zt + 1.15, VG)
    if "pergola" in feats:
        pergola(p, -3.6, -0.6, -2.2, 0.6, zt, 2.1, VG, VG, LN)
        ab(p, -3.5, -0.7, -2.1, 0.5, zt, zt + 0.06, ZO)
    rodapie(p, ZO, 0.14)
    return cerrar(p, "casa_" + n)



# ============================================================
#  MARMOL: marmol claro, arcos, columnas y tejado verde
# ============================================================

MAR_VEN = {
    "alto": W([(-3.6, -2.5, 0.55, 2.35), (2.5, 3.6, 0.55, 2.35)], [(-1.4, 1.4, 0.55, 2.35)],
              [(-2.3, -1.3, 0.55, 2.35), (1.3, 2.3, 0.55, 2.35)]),
    "seis": W([(-4.0, -3.2, 0.55, 2.35), (-2.9, -2.1, 0.55, 2.35), (2.1, 2.9, 0.55, 2.35), (3.2, 4.0, 0.55, 2.35)],
              [(-2.6, -1.6, 0.55, 2.35), (-0.5, 0.5, 0.55, 2.35), (1.6, 2.6, 0.55, 2.35)],
              [(-2.6, -1.6, 0.55, 2.35), (-0.5, 0.5, 0.55, 2.35), (1.6, 2.6, 0.55, 2.35)]),
    "bajas": W([(-3.8, -2.4, 1.0, 2.2), (2.4, 3.8, 1.0, 2.2)], [(-3.8, -2.4, 1.0, 2.2), (2.4, 3.8, 1.0, 2.2)],
               [(-2.4, -0.6, 1.0, 2.2), (0.6, 2.4, 1.0, 2.2)]),
}

MAR_VARIANTES = [
    dict(id="marmol", nombre="Palacete de Marmol", extra_precio=600,
         desc="Mármol claro, pórtico de columnas, arcos dorados y tejado verde con cúpula.",
         ven="alto", feats=["portico", "arcos", "cornisa", "hip", "cupola", "faroles"], cols=[-3.4, -1.55, 1.55, 3.4]),
    dict(id="marmol_villa", nombre="Villa de Theed", extra_precio=750,
         desc="Pórtico de seis columnas, azotea con balaustrada y dos cúpulas doradas. La casa de un diplomático.",
         ven="seis", feats=["portico", "arcos", "cornisa", "balaustrada", "cupulas", "faroles"],
         cols=[-3.9, -2.7, -1.55, 1.55, 2.7, 3.9], dom=[(-2.6, 0.0, 0.95), (2.6, 0.0, 0.95)]),
    dict(id="marmol_lago", nombre="Casa del lago", extra_precio=550,
         desc="Piedra cálida y madera, porche de vigas con tarima delante, tejado de teja y chimenea. Para vivir junto al agua.",
         ven="bajas", feats=["porche", "hip", "chimenea", "faroles", "tarima", "jardineras"],
         pal=dict(marmol=(0.74, 0.66, 0.54), interior=(0.86, 0.80, 0.68), teja=(0.55, 0.32, 0.22), teja2=(0.40, 0.22, 0.16), oro=(0.36, 0.24, 0.16))),
    dict(id="marmol_torre", nombre="Villa con torre", extra_precio=800,
         desc="Torreón de esquina con tejado cónico, tejado a cuatro aguas y pórtico de dos columnas.",
         ven="alto", feats=["portico", "arcos", "cornisa", "hip", "torre", "faroles"], cols=[-1.55, 1.55]),
    dict(id="marmol_jardin", nombre="Casa jardín", extra_precio=650,
         desc="Azotea ajardinada con cenador y balaustrada, jardineras en la fachada y arcos en las ventanas.",
         ven="seis", feats=["portico", "arcos", "cornisa", "balaustrada", "azotea_jardin", "jardineras", "faroles"], cols=[-1.55, 1.55],
         pal=dict(marmol=(0.90, 0.92, 0.86), oro=(0.55, 0.62, 0.34))),
    dict(id="marmol_cupulas", nombre="Casa de las cúpulas", extra_precio=900,
         desc="Tres cúpulas de teja verde sobre una azotea con balaustrada, y pórtico de cuatro columnas.",
         ven="alto", feats=["portico", "arcos", "cornisa", "balaustrada", "cupulas", "faroles"], cols=[-3.4, -1.55, 1.55, 3.4],
         dom=[(-3.0, 0.0, 1.05), (0.0, 0.0, 1.55), (3.0, 0.0, 1.05)]),
]


def _marmol(cfg):
    pal = cfg.get("pal", {})
    c = lambda k, d: pal.get(k, d)
    n = cfg["id"]
    L = Lote(n)
    M = L.add("marmol", c("marmol", (0.92, 0.90, 0.84)), 0.5)
    MI = L.add("marmol_int", c("interior", (0.95, 0.93, 0.87)), 0.6)
    ZO = L.add("zocalo", (0.66, 0.66, 0.64), 0.7)
    OR = L.add("oro", c("oro", (0.82, 0.66, 0.26)), 0.35, 0.8)
    TE = L.add("teja", c("teja", (0.20, 0.50, 0.44)), 0.45, 0.4)
    TE2 = L.add("teja_oscura", c("teja2", (0.13, 0.36, 0.32)), 0.5, 0.4)
    MD = L.add("madera", (0.30, 0.20, 0.14), 0.7)
    CR = L.add("crema", (0.86, 0.82, 0.72), 0.6)
    VD = L.usa(VIDRIO_C)
    CI = L.add("cielo", (0.93, 0.90, 0.82), 0.6, 0.0, (0.93, 0.90, 0.82), 0.6)
    LZ = L.add("luz", (1.0, 0.92, 0.70), 0.4, 0.0, (1.0, 0.85, 0.5), 3.0)
    VE = L.add("verde", (0.22, 0.44, 0.16), 0.9)
    TI = L.add("tierra", (0.32, 0.22, 0.15), 1.0)
    p = L.pieza()
    ex = 0.12
    cfg = dict(cfg, extra=ex, ven=MAR_VEN[cfg["ven"]])
    feats = cfg["feats"]
    muros(p, cfg, MI, M, VD, OR, ancho=0.06, fuera=0.08, dentro=0.03)
    yw = dist_ext("F", ex)

    if "arcos" in feats:
        for lado in ("F", "B"):
            for (a, b, c_, d) in cfg["ven"][lado]:
                cx, r = (a + b) / 2, (b - a) / 2
                yy = -(yw + 0.05) if lado == "F" else (yw + 0.05)
                arco_xz(p, cx, yy, d + 0.04, r, r + 0.13, 0.10, OR)
        # pilastras entre ventanas de los lados
        for lado in ("L", "R"):
            for (a, b, c_, d) in cfg["ven"][lado]:
                ext(p, lado, a - 0.12, a - 0.02, 0.0, ALTO - 0.22, 0.0, 0.05, ex, CR)
                ext(p, lado, b + 0.02, b + 0.12, 0.0, ALTO - 0.22, 0.0, 0.05, ex, CR)
    banda(p, ex, 0.0, 0.55, 0.0, 0.06, ZO)
    if "cornisa" in feats:
        banda(p, ex, 2.78, 3.0, 0.0, 0.16, M)
        banda(p, ex, 2.74, 2.78, 0.0, 0.18, OR)
        banda(p, ex, 2.55, 2.60, 0.0, 0.03, OR)

    # Interior: panelado bajo con moldura y rodapie.
    for (x0, x1, y0, y1) in ((-IX, IX, -IY, -IY + 0.02), (-IX, IX, IY - 0.02, IY), (-IX, -IX + 0.02, -IY, IY), (IX - 0.02, IX, -IY, IY)):
        ab(p, x0, x1, y0, y1, 0.0, 1.0, CR)
    for (x0, x1, y0, y1) in ((-IX, IX, -IY, -IY + 0.03), (-IX, IX, IY - 0.03, IY), (-IX, -IX + 0.03, -IY, IY), (IX - 0.03, IX, -IY, IY)):
        ab(p, x0, x1, y0, y1, 1.0, 1.05, OR)
        ab(p, x0, x1, y0, y1, 0.0, 0.10, OR)
        ab(p, x0, x1, y0, y1, ALTO - 0.10, ALTO, OR)

    # Puerta y portico
    a_p = PUERTA_A / 2
    ext(p, "F", -a_p - 0.12, -a_p, 0.0, PUERTA_H + 0.12, 0.0, 0.10, ex, OR)
    ext(p, "F", a_p, a_p + 0.12, 0.0, PUERTA_H + 0.12, 0.0, 0.10, ex, OR)
    ext(p, "F", -a_p - 0.12, a_p + 0.12, PUERTA_H, PUERTA_H + 0.12, 0.0, 0.10, ex, OR)
    escalon(p, ex, ZO, ancho=1.5, fondo=0.8)
    if "portico" in feats:
        cols = cfg["cols"]
        yc = -(yw + 1.35)
        mitad = max(abs(x) for x in cols) + 0.45
        for x in cols:
            p.cil(x, yc, 0.0, 0.26, 0.26, 0.12, M, lados=12)
            p.cil(x, yc, 0.12, 0.17, 0.15, 2.66, M, lados=14)
            for k in range(6):   # estrias
                a_ = k * math.pi / 3
                p.tubo((x + math.cos(a_) * 0.155, yc + math.sin(a_) * 0.155, 0.3), (x + math.cos(a_) * 0.14, yc + math.sin(a_) * 0.14, 2.7), 0.012, 0.012, CR, lados=4)
            p.cil(x, yc, 2.78, 0.24, 0.24, 0.10, M, lados=12)
            p.cil(x, yc, 2.78, 0.19, 0.19, 0.03, OR, lados=12)
        ab(p, -mitad, mitad, yc - 0.32, yc + 0.32, 2.88, 3.28, M)
        ab(p, -mitad - 0.05, mitad + 0.05, yc - 0.36, yc + 0.36, 3.28, 3.34, OR)
        ab(p, -mitad, mitad, yc + 0.32, -yw, 2.88, 3.28, M)
        ab(p, -mitad, mitad, yc - 0.6, -yw, 0.0, 0.03, CR)
        if "hip" in feats or len(cols) <= 4:
            p.hexa([(-mitad - 0.05, yc - 0.34, 3.34), (mitad + 0.05, yc - 0.34, 3.34), (mitad + 0.05, yc + 0.34, 3.34), (-mitad - 0.05, yc + 0.34, 3.34),
                    (0.0, yc - 0.30, 4.15), (0.0, yc - 0.30, 4.15), (0.0, yc + 0.30, 4.15), (0.0, yc + 0.30, 4.15)], M)
            p.esfera(0.0, yc - 0.31, 3.66, 0.18, OR, lados=10, anillos=6, achat=0.5)
    if "porche" in feats:
        pergola(p, -3.2, 3.2, -(yw + 1.9), -(yw + 0.25), 0.0, 2.7, MD, MD, None)
        for x in (-3.2, -1.6, 0.0, 1.6, 3.2):
            ab(p, x - 0.05, x + 0.05, -(yw + 1.95), -(yw + 0.2), 2.62, 2.70, MD)
        # techado inclinado del porche
        p.hexa([(-3.4, -(yw + 0.05), 3.05), (3.4, -(yw + 0.05), 3.05), (3.4, -(yw + 2.05), 2.72), (-3.4, -(yw + 2.05), 2.72),
                (-3.4, -(yw + 0.05), 3.13), (3.4, -(yw + 0.05), 3.13), (3.4, -(yw + 2.05), 2.80), (-3.4, -(yw + 2.05), 2.80)], TE)
    if "tarima" in feats:
        ab(p, -3.6, 3.6, -(yw + 2.3), -(yw + 0.02), 0.0, 0.12, MD)
        for k in range(9):
            ab(p, -3.6, 3.6, -(yw + 2.3) + k * 0.26, -(yw + 2.3) + k * 0.26 + 0.02, 0.12, 0.125, TI)
    if "faroles" in feats:
        farol(p, "F", -1.45, 1.95, ex, OR, LZ)
        farol(p, "F", 1.45, 1.95, ex, OR, LZ)
        for x in (-3.0, 3.0):
            farol(p, "F", x, 2.1, ex, OR, LZ)
    if "jardineras" in feats:
        for x in (-2.9, -1.9, 1.9, 2.9):
            ab(p, x - 0.3, x + 0.3, -(yw + 0.55), -(yw + 0.05), 0.0, 0.42, M)
            ab(p, x - 0.26, x + 0.26, -(yw + 0.51), -(yw + 0.09), 0.42, 0.48, TI)
            p.esfera(x, -(yw + 0.3), 0.62, 0.3, VE, lados=8, anillos=5, achat=0.8)
            p.esfera(x + 0.12, -(yw + 0.3), 0.8, 0.13, LZ, lados=6, anillos=4)

    # Techo
    if "hip" in feats:
        v = VUELO + 0.10
        e, f, _ = losa(p, CI, M, ex, v, 0.30)
        e2 = e
        prisma_techo(p, -e, e, -f, f, ALTO + 0.30, -1.8, 1.8, -0.35, 0.35, ALTO + 1.55, TE)
        prisma_techo(p, -e - 0.10, e + 0.10, -f - 0.10, f + 0.10, ALTO + 0.26, -e, e, -f, f, ALTO + 0.34, TE2)
        zc = ALTO + 1.55
        if "cupola" in feats:
            p.cil(0.0, 0.0, zc, 0.85, 0.85, 0.55, M, lados=16)
            for k in range(8):
                a_ = 2 * math.pi * k / 8
                p.cil(math.cos(a_) * 0.72, math.sin(a_) * 0.72, zc + 0.05, 0.06, 0.06, 0.45, OR, lados=6)
            cupula(p, 0.0, 0.0, zc + 0.55, 0.95, 0.85, TE, lados=16, anillos=8)
            p.tubo((0, 0, zc + 1.30), (0, 0, zc + 1.95), 0.04, 0.012, OR, lados=6)
            p.esfera(0, 0, zc + 1.98, 0.06, OR, lados=8, anillos=5)
        if "chimenea" in feats:
            chimenea(p, 3.0, 1.8, ALTO + 1.0, 1.4, M, TE2, ancho=0.7)
    else:
        e, f, zt = losa(p, CI, M, ex, VUELO + 0.10, 0.30)
        ab(p, -e - 0.05, e + 0.05, -f - 0.05, f + 0.05, ALTO + 0.26, ALTO + 0.34, OR)
        zt = ALTO + 0.30
        if "balaustrada" in feats:
            balaustrada(p, e - 0.05, f - 0.05, zt, M)
        for (x, y, r) in cfg.get("dom", []):
            p.cil(x, y, zt, r + 0.10, r + 0.10, 0.25, M, lados=18)
            cupula(p, x, y, zt + 0.25, r, r * 0.95, TE, lados=18, anillos=8)
            p.tubo((x, y, zt + 0.25 + r * 0.95), (x, y, zt + 0.25 + r * 0.95 + 0.5), 0.035, 0.012, OR, lados=6)
            p.esfera(x, y, zt + 0.25 + r * 0.95 + 0.52, 0.06, OR, lados=8, anillos=5)
        if "azotea_jardin" in feats:
            pergola(p, -3.4, 0.4, -2.0, 1.4, zt, 2.2, M, OR, None)
            for k in range(6):
                x = -3.4 + k * 0.76
                p.esfera(x, -2.0, zt + 2.35, 0.20, VE, lados=8, anillos=5, achat=0.7)
                p.esfera(x, 1.4, zt + 2.35, 0.20, VE, lados=8, anillos=5, achat=0.7)
            for (x, y) in ((2.5, -1.8), (3.3, 0.6), (2.6, 2.3)):
                ab(p, x - 0.5, x + 0.5, y - 0.4, y + 0.4, zt, zt + 0.35, M)
                ab(p, x - 0.45, x + 0.45, y - 0.35, y + 0.35, zt + 0.35, zt + 0.40, TI)
                p.esfera(x, y, zt + 0.72, 0.42, VE, lados=8, anillos=5, achat=0.8)
    if "torre" in feats:
        tx, ty = -5.25, 4.1
        p.cil(tx, ty, 0.0, 1.05, 0.95, ALTO + 2.2, M, lados=16)
        p.cil(tx, ty, ALTO + 2.2, 1.15, 1.15, 0.14, OR, lados=16)
        for z in (1.0, 2.2):
            p.cil(tx, ty, z, 1.08, 1.08, 0.05, OR, lados=16)
        for a_ in (0.8, 2.4, 4.0, 5.5):
            for z in (0.8, ALTO + 0.8):
                ab(p, tx + math.cos(a_) * 0.95 - 0.12, tx + math.cos(a_) * 0.95 + 0.12,
                   ty + math.sin(a_) * 0.95 - 0.12, ty + math.sin(a_) * 0.95 + 0.12, z, z + 0.8, VD)
        cono(p, tx, ty, ALTO + 2.34, 1.30, 1.9, TE, lados=16)
        p.tubo((tx, ty, ALTO + 4.2), (tx, ty, ALTO + 4.9), 0.03, 0.012, OR, lados=6)
        p.esfera(tx, ty, ALTO + 4.92, 0.07, OR, lados=8, anillos=5)
    return cerrar(p, "casa_" + n)


# ============================================================
#  CRISTAL: hormigon y paneles, lineas rectas y neon
# ============================================================

CRI_VEN = {
    "base": W([(-4.0, -1.7, 0.9, 2.5), (1.7, 4.0, 0.9, 2.5)], [(-3.5, 3.5, 1.2, 2.4)], [(-2.7, 2.7, 1.2, 2.4)]),
    "cristal": W([(-4.2, -1.4, 0.3, 2.6), (1.4, 4.2, 0.3, 2.6)], [(-4.0, 4.0, 0.3, 2.6)], [(-3.0, 3.0, 0.3, 2.6)]),
    "cinta": W([(-4.2, -1.2, 1.6, 2.6), (1.2, 4.2, 1.6, 2.6)], [(-4.0, 4.0, 1.6, 2.6)], [(-3.0, 3.0, 1.6, 2.6)]),
    "puerto": W([(-3.8, -2.8, 1.2, 2.2), (-2.5, -1.5, 1.2, 2.2), (1.5, 2.5, 1.2, 2.2), (2.8, 3.8, 1.2, 2.2)],
                [(-3.0, -1.8, 1.2, 2.2), (-0.6, 0.6, 1.2, 2.2), (1.8, 3.0, 1.2, 2.2)],
                [(-2.4, -1.2, 1.2, 2.2), (-0.6, 0.6, 1.2, 2.2), (1.2, 2.4, 1.2, 2.2)]),
}

CRI_VARIANTES = [
    dict(id="cristal", nombre="Moderna de Cristal", extra_precio=500,
         desc="Hormigón y paneles azules, grandes ventanales, marquesina y tira de neón.",
         ven="base", feats=["marquesina", "paneles", "aletas", "solar", "aire", "antena", "neon_borde", "macetas"]),
    dict(id="cristal_astillero", nombre="Casa de astillero", extra_precio=550,
         desc="Estética industrial: franjas de peligro, grúa de pórtico, contenedores en la azotea y tuberías vistas.",
         ven="puerto", feats=["marquesina", "peligro", "grua", "contenedores", "tuberias", "mastiles"],
         pal=dict(hormigon=(0.46, 0.47, 0.48), panel=(0.86, 0.42, 0.08), neon=(1.0, 0.65, 0.20))),
    dict(id="cristal_neon", nombre="Torre de neón", extra_precio=700,
         desc="Fachada oscura recorrida de neón magenta, letrero vertical y ventanas en cinta. Se ve desde lejos.",
         ven="cinta", feats=["marquesina", "letrero", "neon_lineas", "neon_borde", "antena", "aire"],
         pal=dict(hormigon=(0.22, 0.22, 0.27), panel=(0.10, 0.10, 0.16), neon=(1.0, 0.25, 0.75), luz=(1.0, 0.7, 0.95), fuerza=1.6)),
    dict(id="cristal_loft", nombre="Loft de cristal", extra_precio=800,
         desc="Casi todo cristal, terraza en la azotea con barandilla de vidrio, tumbonas y jardineras.",
         ven="cristal", feats=["marquesina", "terraza_cristal", "macetas", "solar", "neon_borde"],
         pal=dict(hormigon=(0.74, 0.76, 0.78), panel=(0.30, 0.36, 0.42))),
    dict(id="cristal_puerto", nombre="Casa de puerto", extra_precio=500,
         desc="Contenedores apilados junto a la fachada, mástiles con luces y un radar giratorio en el techo.",
         ven="puerto", feats=["marquesina", "contenedores_suelo", "mastiles", "radar", "peligro", "aire"],
         pal=dict(hormigon=(0.42, 0.46, 0.50), panel=(0.16, 0.36, 0.30))),
    dict(id="cristal_azotea", nombre="Casa con piscina", extra_precio=750,
         desc="Piscina en la azotea con tarima y sombrilla, terraza con barandilla, paneles solares y marquesina.",
         ven="base", feats=["marquesina", "paneles", "piscina", "terraza_cristal", "neon_borde", "aletas"],
         pal=dict(hormigon=(0.80, 0.80, 0.78), panel=(0.10, 0.44, 0.52))),
]


def _cristal(cfg):
    pal = cfg.get("pal", {})
    c = lambda k, d: pal.get(k, d)
    n = cfg["id"]
    L = Lote(n)
    H = L.add("hormigon", c("hormigon", (0.56, 0.58, 0.61)), 0.85)
    PN = L.add("panel", c("panel", (0.20, 0.30, 0.42)), 0.4, 0.3)
    AL = L.add("aluminio", (0.72, 0.74, 0.78), 0.3, 0.9)
    NE = L.add("neon", c("neon", (0.4, 0.75, 1.0)), 0.3, 0.0, c("neon", (0.25, 0.65, 1.0)), c("fuerza", 4.0))
    IN = L.add("blanco", (0.90, 0.91, 0.93), 0.7)
    OS = L.add("oscuro", (0.12, 0.13, 0.15), 0.7)
    LZ = L.add("luz", c("luz", (1.0, 1.0, 1.0)), 0.3, 0.0, c("luz", (1.0, 1.0, 0.95)), 5.0)
    SO = L.add("solar", (0.08, 0.14, 0.30), 0.2, 0.4)
    VD = L.usa(VIDRIO_AZUL)
    CI = L.add("cielo", (0.88, 0.90, 0.94), 0.5, 0.0, (0.88, 0.90, 0.94), 0.5)
    HZ = L.add("peligro", (0.90, 0.70, 0.05), 0.7)
    AG = L.add("agua", (0.15, 0.65, 0.85), 0.2, 0.0, (0.10, 0.55, 0.80), 1.5)
    PL = L.add("planta", (0.20, 0.45, 0.20), 0.9)
    C1 = L.add("cont_rojo", (0.62, 0.16, 0.12), 0.6, 0.3)
    C2 = L.add("cont_azul", (0.14, 0.28, 0.52), 0.6, 0.3)
    C3 = L.add("cont_verde", (0.16, 0.42, 0.28), 0.6, 0.3)
    MAD = L.add("madera", (0.46, 0.32, 0.20), 0.8)
    p = L.pieza()
    ex = 0.10
    cfg = dict(cfg, extra=ex, ven=CRI_VEN[cfg["ven"]])
    feats = cfg["feats"]
    muros(p, cfg, IN, H, VD, AL, ancho=0.05, fuera=0.07, dentro=0.02)

    # montantes que parten el cristal de los ventanales
    for lado in ("F", "B", "L", "R"):
        for (a, b, c_, d) in cfg["ven"][lado]:
            k = max(1, int((b - a) / 1.2))
            for i in range(1, k):
                u = a + (b - a) * i / k
                ext(p, lado, u - 0.02, u + 0.02, c_, d, -0.03, 0.03, ex - 0.0, AL)
    banda(p, ex, 0.0, 0.30, 0.0, 0.04, OS)
    yf = -dist_ext("F", ex)

    if "paneles" in feats:
        ext(p, "F", -MX - 0.2, MX + 0.2, 2.55, 3.0, 0.0, 0.05, ex, PN)
        ext(p, "F", -0.9, 0.9, 2.3, 2.55, 0.0, 0.07, ex, PN)
    if "aletas" in feats:
        for k in range(5):
            z = 0.20 + k * 0.5
            ext(p, "R", -3.2, 3.2, z, z + 0.05, 0.0, 0.07, ex, AL)
            ext(p, "L", -3.2, 3.2, z, z + 0.05, 0.0, 0.07, ex, AL)
    if "neon_borde" in feats:
        banda(p, ex, 2.90, 2.94, 0.0, 0.05, NE)
    if "neon_lineas" in feats:
        for u in (-4.35, 4.35):
            ext(p, "F", u - 0.03, u + 0.03, 0.4, 2.85, 0.0, 0.06, ex, NE)
        for u in (-3.2, 3.2):
            ext(p, "L", u - 0.03, u + 0.03, 0.4, 2.85, 0.0, 0.06, ex, NE)
            ext(p, "R", u - 0.03, u + 0.03, 0.4, 2.85, 0.0, 0.06, ex, NE)
        banda(p, ex, 0.30, 0.34, 0.0, 0.06, NE)
        ext(p, "F", -1.5, 1.5, 2.62, 2.66, 0.0, 0.06, ex, NE)
    if "peligro" in feats:
        for k in range(8):
            x0 = -MX + k * 1.15
            if abs(x0 + 0.27) > 1.6:
                ext(p, "F", x0, x0 + 0.55, 0.30, 0.62, 0.0, 0.05, ex, HZ)
        for k in range(6):
            y0 = -3.0 + k * 1.1
            ext(p, "R", y0, y0 + 0.5, 0.30, 0.62, 0.0, 0.05, ex, HZ)
            ext(p, "L", y0, y0 + 0.5, 0.30, 0.62, 0.0, 0.05, ex, HZ)
    if "tuberias" in feats:
        for u in (-4.3, 4.3):
            ext(p, "B", u - 0.10, u + 0.10, 0.0, ALTO + TECHO_G + 0.3, 0.05, 0.25, ex, AL)
        ext(p, "B", -4.3, 4.3, 2.4, 2.55, 0.10, 0.25, ex, AL)
    if "letrero" in feats:
        ext(p, "F", 3.86, 4.06, 1.0, 3.7, 0.05, 1.05, ex, OS)
        ext(p, "F", 3.82, 3.86, 1.1, 3.6, 0.10, 1.00, ex, NE)
        ext(p, "F", 4.06, 4.10, 1.1, 3.6, 0.10, 1.00, ex, NE)
        ext(p, "F", 3.86, 4.06, 0.0, 1.0, 0.05, 0.12, ex, AL)
    if "macetas" in feats:
        for x in (-2.9, 2.9):
            ab(p, x - 0.35, x + 0.35, yf - 0.6, yf - 0.05, 0.0, 0.5, H)
            p.esfera(x, yf - 0.32, 0.72, 0.35, PL, lados=8, anillos=5, achat=0.8)

    # Puerta y marquesina
    if "marquesina" in feats:
        ext(p, "F", -2.0, 2.0, 2.45, 2.60, 0.0, 1.8, ex, H)
        ext(p, "F", -2.0, 2.0, 2.42, 2.45, 1.74, 1.8, ex, NE)
        ext(p, "F", -2.0, -1.94, 2.42, 2.45, 0.0, 1.8, ex, NE)
        ext(p, "F", 1.94, 2.0, 2.42, 2.45, 0.0, 1.8, ex, NE)
        ext(p, "F", 1.85, 1.95, 0.0, 2.45, 1.62, 1.72, ex, AL)
        ext(p, "F", -1.4, 1.4, 2.36, 2.42, 0.10, 1.7, ex, LZ)
    marco_puerta(p, ex, AL, 0.12, 0.06)
    escalon(p, ex, OS, ancho=1.6, fondo=2.4, alto=0.03)
    cartel_puerta(p, ex, OS, LZ)

    # Techo
    e, f, zt = losa(p, CI, H, ex, VUELO + 0.05)
    pretil(p, e, f, zt, 0.40, 0.16, PN)
    ab(p, -e, e, -f - 0.02, -f + 0.02, zt + 0.32, zt + 0.38, NE)
    if "aire" in feats:
        ab(p, 2.0, 3.6, 1.2, 2.4, zt, zt + 0.7, AL)
        p.cil(2.8, 1.8, zt + 0.70, 0.45, 0.45, 0.04, OS, lados=14)
        for k in range(4):
            ab(p, 2.05, 3.55, 1.25 + k * 0.28, 1.28 + k * 0.28, zt + 0.1, zt + 0.55, OS)
    if "solar" in feats:
        for k in range(3):
            x = -3.6 + k * 1.5
            p.hexa([(x, -1.5, zt + 0.25), (x + 1.3, -1.5, zt + 0.25), (x + 1.3, 0.3, zt + 0.70), (x, 0.3, zt + 0.70),
                    (x, -1.5, zt + 0.28), (x + 1.3, -1.5, zt + 0.28), (x + 1.3, 0.3, zt + 0.73), (x, 0.3, zt + 0.73)], SO)
            p.tubo((x + 0.1, -1.4, zt), (x + 0.1, -1.4, zt + 0.27), 0.03, 0.03, AL, lados=5)
            p.tubo((x + 1.2, -1.4, zt), (x + 1.2, -1.4, zt + 0.27), 0.03, 0.03, AL, lados=5)
    if "antena" in feats:
        p.tubo((-3.9, 2.4, zt), (-3.9, 2.4, zt + 2.2), 0.04, 0.02, AL, lados=6)
        p.esfera(-3.9, 2.4, zt + 2.22, 0.06, NE, lados=6, anillos=4)
    if "mastiles" in feats:
        for (x, y) in ((-4.1, -3.3), (4.1, 3.3)):
            p.tubo((x, y, zt), (x, y, zt + 3.0), 0.05, 0.03, AL, lados=6)
            ab(p, x - 0.25, x + 0.25, y - 0.05, y + 0.05, zt + 2.9, zt + 3.0, AL)
            p.esfera(x - 0.25, y, zt + 3.0, 0.08, LZ, lados=6, anillos=4)
            p.esfera(x + 0.25, y, zt + 3.0, 0.08, LZ, lados=6, anillos=4)
    if "radar" in feats:
        p.tubo((0.0, 1.0, zt), (0.0, 1.0, zt + 1.2), 0.08, 0.06, AL, lados=8)
        p.cil(0.0, 1.0, zt + 1.2, 0.5, 0.05, 0.28, AL, lados=14)
        ab(p, -0.55, 0.55, 0.92, 1.08, zt + 1.55, zt + 1.60, AL)
        ab(p, -0.03, 0.03, 0.9, 1.1, zt + 1.6, zt + 2.0, NE)
    if "grua" in feats:
        for x in (-4.4, 4.4):
            ab(p, x - 0.10, x + 0.10, -0.15, 0.15, zt, zt + 3.2, PN)
        ab(p, -4.5, 4.5, -0.12, 0.12, zt + 3.05, zt + 3.35, PN)
        ab(p, 0.9, 1.5, -0.20, 0.20, zt + 2.85, zt + 3.05, AL)
        p.tubo((1.2, 0.0, zt + 2.85), (1.2, 0.0, zt + 1.4), 0.02, 0.02, OS, lados=5)
        ab(p, 1.1, 1.3, -0.08, 0.08, zt + 1.2, zt + 1.4, HZ)
        for k in range(7):
            x = -4.2 + k * 1.4
            ab(p, x, x + 0.7, -0.12, 0.12, zt + 3.35, zt + 3.42, HZ)
    if "contenedores" in feats:
        for (x, y, z, mat) in ((-3.0, 2.0, 0.0, C1), (-0.4, 2.0, 0.0, C2), (-1.7, 2.0, 1.15, C3)):
            ab(p, x - 1.2, x + 1.2, y - 0.6, y + 0.6, zt + z, zt + z + 1.1, mat)
            for k in range(9):
                ab(p, x - 1.15 + k * 0.29, x - 1.12 + k * 0.29, y - 0.62, y - 0.6, zt + z + 0.1, zt + z + 1.0, OS)
    if "contenedores_suelo" in feats:
        for (x, z, mat) in ((-6.0, 0.0, C1), (-6.0, 1.2, C2), (6.0, 0.0, C3)):
            ab(p, x - 0.62, x + 0.62, -2.4, 2.4, z, z + 1.15, mat)
            for k in range(11):
                ab(p, x - 0.64, x - 0.62, -2.3 + k * 0.42, -2.27 + k * 0.42, z + 0.1, z + 1.05, OS)
    if "piscina" in feats:
        ab(p, -3.8, 0.2, -2.6, 1.6, zt, zt + 0.45, AL)
        ab(p, -3.6, 0.0, -2.4, 1.4, zt + 0.38, zt + 0.42, AG)
        ab(p, -4.2, 0.6, -3.0, 2.0, zt, zt + 0.06, MAD)
        p.tubo((1.2, 1.4, zt), (1.2, 1.4, zt + 2.2), 0.04, 0.04, AL, lados=6)
        cono(p, 1.2, 1.4, zt + 1.85, 1.1, 0.42, PN, lados=10)
        ab(p, 0.9, 1.7, 0.4, 1.0, zt + 0.06, zt + 0.35, IN)
    if "terraza_cristal" in feats:
        for lado_y in (-1, 1):
            ab(p, -e + 0.05, e - 0.05, lado_y * (f - 0.09) - 0.02, lado_y * (f - 0.09) + 0.02, zt, zt + 1.05, VD)
            ab(p, -e + 0.03, e - 0.03, lado_y * (f - 0.09) - 0.05, lado_y * (f - 0.09) + 0.05, zt + 1.05, zt + 1.10, AL)
        for lado_x in (-1, 1):
            ab(p, lado_x * (e - 0.09) - 0.02, lado_x * (e - 0.09) + 0.02, -f + 0.1, f - 0.1, zt, zt + 1.05, VD)
            ab(p, lado_x * (e - 0.09) - 0.05, lado_x * (e - 0.09) + 0.05, -f + 0.05, f - 0.05, zt + 1.05, zt + 1.10, AL)
        if "piscina" not in feats:
            for (x, y) in ((-2.0, 1.6), (0.0, 1.6), (2.0, -1.6)):
                ab(p, x - 0.35, x + 0.35, y - 0.9, y + 0.9, zt, zt + 0.32, IN)
                ab(p, x - 0.35, x + 0.35, y + 0.55, y + 0.9, zt + 0.32, zt + 0.75, IN)
            ab(p, 3.3, 3.9, 1.6, 2.4, zt, zt + 0.5, PN)
            p.esfera(3.6, 2.0, zt + 0.85, 0.42, PL, lados=8, anillos=5, achat=0.8)
    # interior: rodapie de aluminio y paneles de luz
    rodapie(p, AL, 0.09)
    for x in (-3.0, 0.0, 3.0):
        for y in (-1.6, 1.6):
            ab(p, x - 0.6, x + 0.6, y - 0.25, y + 0.25, ALTO - 0.02, ALTO, LZ)
    return cerrar(p, "casa_" + n)


# ============================================================
#  GENERICA: prefabricadas de chapa, madera y obra sencilla
# ============================================================

GEN_VEN = {
    "base": W([(-3.4, -2.2, 1.2, 2.2), (2.2, 3.4, 1.2, 2.2)], [(-0.6, 0.6, 1.2, 2.2)], [(-2.4, -1.2, 1.2, 2.2), (1.2, 2.4, 1.2, 2.2)]),
    "cabana": W([(-3.6, -2.4, 1.1, 2.1), (2.4, 3.6, 1.1, 2.1)], [(-3.6, -2.4, 1.1, 2.1), (2.4, 3.6, 1.1, 2.1)],
                [(-1.6, -0.4, 1.1, 2.1), (0.4, 1.6, 1.1, 2.1)]),
    "modular": W([(-3.8, -1.8, 1.5, 2.3), (1.8, 3.8, 1.5, 2.3)], [(-2.0, 2.0, 1.5, 2.3)], [(-2.6, 2.6, 1.5, 2.3)]),
    "colonial": W([(-3.6, -2.4, 0.9, 2.2), (2.4, 3.6, 0.9, 2.2)], [(-3.0, -2.0, 0.9, 2.2), (-0.7, 0.7, 0.9, 2.2), (2.0, 3.0, 0.9, 2.2)],
                  [(-2.4, -1.2, 0.9, 2.2), (1.2, 2.4, 0.9, 2.2)]),
    "taller": W([(-4.0, -2.4, 1.6, 2.6), (2.4, 4.0, 1.6, 2.6)], [(-3.0, -1.0, 1.6, 2.6), (1.0, 3.0, 1.6, 2.6)],
                [(-2.6, -0.6, 1.6, 2.6), (0.6, 2.6, 1.6, 2.6)]),
}

GEN_VARIANTES = [
    dict(id="generica", nombre="Prefabricada", extra_precio=150,
         desc="Chapa ondulada, tejado a dos aguas y aire acondicionado. Sencilla y resistente.",
         ven="base", feats=["costillas", "visera", "aire", "zocalo", "dos_aguas", "antena"]),
    dict(id="generica_cabana", nombre="Cabaña de madera", extra_precio=200,
         desc="Tablas de madera, porche con barandilla, chimenea de piedra y tejado a dos aguas.",
         ven="cabana", feats=["tablas", "porche", "chimenea", "dos_aguas", "zocalo_piedra", "leña"],
         pal=dict(pared=(0.52, 0.36, 0.22), techo=(0.32, 0.22, 0.16), marco=(0.22, 0.15, 0.10))),
    dict(id="generica_modular", nombre="Módulo prefabricado", extra_precio=180,
         desc="Cubo blanco de paneles con franja naranja, ventanal corrido, azotea con aire y paneles solares.",
         ven="modular", feats=["paneles_juntas", "franja", "plano", "aire", "solar", "visera", "antena"],
         pal=dict(pared=(0.86, 0.86, 0.83), marco=(0.85, 0.42, 0.10), techo=(0.60, 0.62, 0.64))),
    dict(id="generica_colonial", nombre="Casa colonial", extra_precio=250,
         desc="Paredes encaladas, tejado rojo con buhardillas, porche de columnas, persianas y chimenea de ladrillo.",
         ven="colonial", feats=["persianas", "porche_columnas", "dos_aguas", "buhardillas", "chimenea_ladrillo", "zocalo"],
         pal=dict(pared=(0.92, 0.90, 0.84), techo=(0.55, 0.20, 0.14), marco=(0.95, 0.94, 0.90))),
    dict(id="generica_chalet", nombre="Chalet alpino", extra_precio=300,
         desc="Tejado empinado de dos aguas hacia la fachada, base de piedra, revestimiento de madera y chimenea.",
         ven="cabana", feats=["tablas", "zocalo_piedra_alto", "dos_aguas_frontal", "chimenea", "visera", "leña"],
         pal=dict(pared=(0.62, 0.46, 0.30), techo=(0.24, 0.26, 0.30), marco=(0.20, 0.14, 0.10))),
    dict(id="generica_taller", nombre="Casa-taller", extra_precio=200,
         desc="Tejado en dientes de sierra con claraboyas, depósito de agua, tubería vista y ventanas altas.",
         ven="taller", feats=["costillas", "sierra", "tanque", "tuberia", "visera", "zocalo"],
         pal=dict(pared=(0.60, 0.62, 0.60), techo=(0.36, 0.38, 0.40), marco=(0.85, 0.55, 0.10))),
]


def _generica(cfg):
    pal = cfg.get("pal", {})
    c = lambda k, d: pal.get(k, d)
    n = cfg["id"]
    L = Lote(n)
    PA = L.add("panel", c("pared", (0.76, 0.72, 0.62)), 0.8)
    ON = L.add("onda", (0.66, 0.66, 0.62), 0.6, 0.3)
    MC = L.add("marco", c("marco", (0.28, 0.30, 0.32)), 0.5, 0.5)
    TE = L.add("techo", c("techo", (0.42, 0.46, 0.50)), 0.5, 0.5)
    IN = L.add("beige", (0.86, 0.82, 0.70), 0.8)
    HO = L.add("hormigon", (0.55, 0.55, 0.53), 0.9)
    VD = L.usa(VIDRIO_C)
    CI = L.add("cielo", (0.86, 0.82, 0.70), 0.8, 0.0, (0.86, 0.82, 0.70), 0.5)
    LZ = L.add("luz", (1.0, 0.92, 0.7), 0.4, 0.0, (1.0, 0.85, 0.5), 3.0)
    PI = L.add("piedra", (0.50, 0.48, 0.44), 1.0)
    LA = L.add("ladrillo", (0.58, 0.28, 0.20), 1.0)
    MD = L.add("madera", (0.40, 0.28, 0.18), 0.9)
    SO = L.add("solar", (0.08, 0.14, 0.30), 0.2, 0.4)
    AC = L.add("acero", (0.62, 0.64, 0.66), 0.4, 0.8)
    p = L.pieza()
    ex = 0.06
    cfg = dict(cfg, extra=ex, ven=GEN_VEN[cfg["ven"]])
    feats = cfg["feats"]
    muros(p, cfg, IN, PA, VD, MC, ancho=0.06, fuera=0.08, dentro=0.02)
    yf = -dist_ext("F", ex)

    if "costillas" in feats:
        for k in range(29):
            x = -4.2 + k * 0.3
            if not any(a - 0.1 < x < b + 0.1 for (a, b, c_, d) in cfg["ven"]["F"]) and not (-1.15 < x < 1.15):
                ext(p, "F", x - 0.03, x + 0.03, 0.15, 2.85, 0.0, 0.05, ex, ON)
            if not any(a - 0.1 < x < b + 0.1 for (a, b, c_, d) in cfg["ven"]["B"]):
                ext(p, "B", x - 0.03, x + 0.03, 0.15, 2.85, 0.0, 0.05, ex, ON)
        for k in range(22):
            y = -3.15 + k * 0.3
            for lado in ("L", "R"):
                if not any(a - 0.1 < y < b + 0.1 for (a, b, c_, d) in cfg["ven"][lado]):
                    ext(p, lado, y - 0.03, y + 0.03, 0.15, 2.85, 0.0, 0.05, ex, ON)
    if "tablas" in feats:
        for z in [0.35 + 0.3 * k for k in range(9)]:
            banda(p, ex, z, z + 0.035, 0.0, 0.03, MD if int(z * 10) % 2 else MC)
    if "paneles_juntas" in feats:
        for k in range(-3, 4):
            u = k * 1.2
            if abs(u) > 1.2:
                ext(p, "F", u - 0.015, u + 0.015, 0.0, ALTO, 0.0, 0.03, ex, MC)
            ext(p, "B", u - 0.015, u + 0.015, 0.0, ALTO, 0.0, 0.03, ex, MC)
        for u in (-2.4, -1.2, 0.0, 1.2, 2.4):
            ext(p, "L", u - 0.015, u + 0.015, 0.0, ALTO, 0.0, 0.03, ex, MC)
            ext(p, "R", u - 0.015, u + 0.015, 0.0, ALTO, 0.0, 0.03, ex, MC)
    if "franja" in feats:
        banda(p, ex, 0.75, 1.05, 0.0, 0.035, MC)
    if "zocalo" in feats:
        banda(p, ex, 0.0, 0.20, 0.0, 0.08, HO)
    if "zocalo_piedra" in feats or "zocalo_piedra_alto" in feats:
        alto = 1.0 if "zocalo_piedra_alto" in feats else 0.45
        banda(p, ex, 0.0, alto, 0.0, 0.08, PI)
        banda(p, ex, alto, alto + 0.06, 0.0, 0.11, MD)
        for k in range(int(alto / 0.25)):
            banda(p, ex, 0.25 * (k + 1) - 0.012, 0.25 * (k + 1) + 0.012, 0.0, 0.09, ON)
    if "persianas" in feats:
        for lado in ("F", "B", "L", "R"):
            for (a, b, c_, d) in cfg["ven"][lado]:
                for (u0, u1) in ((a - 0.42, a - 0.05), (b + 0.05, b + 0.42)):
                    ext(p, lado, u0, u1, c_ - 0.05, d + 0.05, 0.0, 0.05, ex, MC)
                    for z in [c_ + 0.1 * k for k in range(int((d - c_) / 0.1))]:
                        ext(p, lado, u0 + 0.03, u1 - 0.03, z, z + 0.02, 0.05, 0.07, ex, PA)

    # Puerta: marco, escalon, visera / porche.
    puerta_comun(p, cfg, MC, MC, LZ, HO, marco_ancho=0.12)
    cartel_puerta(p, ex, MC, LZ)
    if "visera" in feats:
        ext(p, "F", -1.3, 1.3, 2.55, 2.62, 0.0, 0.9, ex, TE)
        ext(p, "F", -1.3, -1.24, 2.30, 2.55, 0.0, 0.9, ex, MC)
        ext(p, "F", 1.24, 1.3, 2.30, 2.55, 0.0, 0.9, ex, MC)
    if "porche" in feats or "porche_columnas" in feats:
        ext(p, "F", -3.4, 3.4, 0.0, 0.14, 0.0, 2.0, ex, MD)
        for k in range(11):
            ext(p, "F", -3.4, 3.4, 0.14, 0.145, 0.0 + k * 0.18, 0.02 + k * 0.18, ex, MC)
        for x in (-3.3, 3.3, -1.5, 1.5):
            if "porche_columnas" in feats:
                p.cil(x, yf - 1.9, 0.14, 0.13, 0.11, 2.4, PA, lados=10)
                p.cil(x, yf - 1.9, 0.14, 0.17, 0.17, 0.10, PA, lados=10)
                p.cil(x, yf - 1.9, 2.5, 0.16, 0.16, 0.08, PA, lados=10)
            else:
                ab(p, x - 0.07, x + 0.07, yf - 1.97, yf - 1.83, 0.14, 2.55, MD)
        # barandilla
        for x in [-3.3 + 0.3 * k for k in range(23)]:
            if abs(x) > 1.6:
                ab(p, x - 0.02, x + 0.02, yf - 1.93, yf - 1.87, 0.14, 0.95, MD)
        ab(p, -3.4, -1.6, yf - 1.95, yf - 1.85, 0.95, 1.02, MD)
        ab(p, 1.6, 3.4, yf - 1.95, yf - 1.85, 0.95, 1.02, MD)
        # techo del porche
        p.hexa([(-3.6, yf - 0.05, 3.05), (3.6, yf - 0.05, 3.05), (3.6, yf - 2.15, 2.62), (-3.6, yf - 2.15, 2.62),
                (-3.6, yf - 0.05, 3.15), (3.6, yf - 0.05, 3.15), (3.6, yf - 2.15, 2.72), (-3.6, yf - 2.15, 2.72)], TE)
    if "leña" in feats:
        for k in range(4):
            for j in range(3 - k // 2):
                p.cil(MX + 0.6 + 0.0, -2.0 + j * 0.24 + k * 0.12, 0.1 + 0.2 * k, 0.11, 0.11, 0.8, MD, lados=6)
        ab(p, MX + 0.3, MX + 0.95, -2.3, -1.0, 0.0, 0.06, MD)

    # Techo
    v = VUELO
    if "dos_aguas" in feats or "dos_aguas_frontal" in feats:
        e, f, _ = losa(p, CI, TE, ex, v, 0.25)
        zt = ALTO + 0.25
        if "dos_aguas_frontal" in feats:
            prisma_techo(p, -e, e, -f, f, zt, -0.06, 0.06, -f + 0.15, f - 0.15, zt + 2.4, TE)
            ab(p, -0.10, 0.10, -f + 0.1, f - 0.1, zt + 2.36, zt + 2.44, MC)
            # hastial de madera en el frente
            p.hexa([(-e + 0.25, -f + 0.25, zt), (e - 0.25, -f + 0.25, zt), (e - 0.25, -f + 0.30, zt), (-e + 0.25, -f + 0.30, zt),
                    (-0.06, -f + 0.25, zt + 2.2), (0.06, -f + 0.25, zt + 2.2), (0.06, -f + 0.30, zt + 2.2), (-0.06, -f + 0.30, zt + 2.2)], MD)
        else:
            prisma_techo(p, -e, e, -f, f, zt, -e + 0.10, e - 0.10, -0.06, 0.06, zt + 0.95 + (0.5 if "colonial" in n else 0.0), TE)
            ab(p, -e + 0.10, e - 0.10, -0.10, 0.10, zt + 0.93 + (0.5 if "colonial" in n else 0.0), zt + 1.01 + (0.5 if "colonial" in n else 0.0), MC)
    elif "plano" in feats:
        e, f, zt = losa(p, CI, PA, ex, v, 0.30)
        pretil(p, e, f, zt, 0.25, 0.14, TE)
    else:
        e, f, zt = losa(p, CI, TE, ex, v, 0.25)
        pretil(p, e, f, zt, 0.15, 0.12, TE)
    zt = ALTO + (0.25 if "plano" not in feats else 0.30)
    if "aire" in feats:
        ab(p, 2.4, 3.6, -2.6, -1.6, zt + (0.35 if "dos_aguas" in feats else 0.0), zt + (0.95 if "dos_aguas" in feats else 0.6), PA if "plano" not in feats else AC)
        p.cil(3.0, -2.1, zt + (0.95 if "dos_aguas" in feats else 0.6), 0.30, 0.30, 0.04, MC, lados=12)
    if "antena" in feats:
        p.tubo((-3.5, 2.6, zt + 0.35), (-3.5, 2.6, zt + 1.5), 0.05, 0.05, MC, lados=8)
        p.esfera(-3.5, 2.6, zt + 1.55, 0.13, MC, lados=8, anillos=5, achat=0.6)
    if "solar" in feats:
        for k in range(3):
            x = -3.3 + k * 1.5
            p.hexa([(x, -1.2, zt + 0.20), (x + 1.3, -1.2, zt + 0.20), (x + 1.3, 0.6, zt + 0.60), (x, 0.6, zt + 0.60),
                    (x, -1.2, zt + 0.23), (x + 1.3, -1.2, zt + 0.23), (x + 1.3, 0.6, zt + 0.63), (x, 0.6, zt + 0.63)], SO)
    if "chimenea" in feats or "chimenea_ladrillo" in feats:
        m = PI if "chimenea" in feats else LA
        h = 1.5 if "dos_aguas_frontal" not in feats else 3.2
        chimenea(p, 3.2, 1.6, zt + 0.1, h, m, HO, ancho=0.7)
    if "buhardillas" in feats:
        for x in (-2.6, 2.6):
            ab(p, x - 0.55, x + 0.55, -1.3, -0.5, zt + 0.35, zt + 1.05, PA)
            p.hexa([(x - 0.65, -1.4, zt + 1.05), (x + 0.65, -1.4, zt + 1.05), (x + 0.65, -0.4, zt + 1.05), (x - 0.65, -0.4, zt + 1.05),
                    (x, -1.4, zt + 1.45), (x, -1.4, zt + 1.45), (x, -0.4, zt + 1.45), (x, -0.4, zt + 1.45)], TE)
            ab(p, x - 0.3, x + 0.3, -1.32, -1.28, zt + 0.5, zt + 0.95, VD)
    if "sierra" in feats:
        for k in range(3):
            x0 = -4.5 + k * 3.0
            # diente: cara vertical acristalada hacia el frente y cara inclinada hacia atras
            p.hexa([(x0, -f + 0.2, zt), (x0 + 3.0, -f + 0.2, zt), (x0 + 3.0, f - 0.2, zt), (x0, f - 0.2, zt),
                    (x0, -f + 0.2, zt + 1.5), (x0 + 0.06, -f + 0.2, zt + 1.5), (x0 + 0.06, f - 0.2, zt + 1.5), (x0, f - 0.2, zt + 1.5)], TE)
            ab(p, x0 - 0.02, x0 + 0.02, -f + 0.3, f - 0.3, zt + 0.15, zt + 1.4, VD)
    if "tanque" in feats:
        tanque(p, 3.6, 2.6, zt, 0.9, 1.6, AC, MC)
    if "tuberia" in feats:
        ext(p, "R", -3.3, -3.15, 0.0, ALTO + 0.6, 0.05, 0.25, ex, AC)
        ext(p, "R", -3.3, 3.3, ALTO + 0.45, ALTO + 0.6, 0.05, 0.25, ex, AC)
    rodapie(p, MC, 0.10)
    return cerrar(p, "casa_" + n)


# ============================================================
#  BASALTO: bunkeres de basalto con lava
# ============================================================

BAS_VEN = {
    "base": W([(-3.6, -3.3, 1.5, 2.6), (-2.5, -2.2, 1.5, 2.6), (2.2, 2.5, 1.5, 2.6), (3.3, 3.6, 1.5, 2.6)],
              [(-1.4, -1.1, 1.5, 2.6), (1.1, 1.4, 1.5, 2.6)], [(-2.0, -1.7, 1.5, 2.6), (-0.15, 0.15, 1.5, 2.6), (1.7, 2.0, 1.5, 2.6)]),
    "troneras": W([(-3.8, -2.6, 1.6, 2.0), (2.6, 3.8, 1.6, 2.0)], [(-2.4, -1.2, 1.6, 2.0), (1.2, 2.4, 1.6, 2.0)],
                  [(-2.4, -1.2, 1.6, 2.0), (1.2, 2.4, 1.6, 2.0)]),
    "ojos": W([(-3.4, -2.6, 1.3, 2.3), (2.6, 3.4, 1.3, 2.3)], [(-0.5, 0.5, 1.3, 2.3)], [(-1.4, -0.6, 1.3, 2.3), (0.6, 1.4, 1.3, 2.3)]),
}

BAS_VARIANTES = [
    dict(id="basalto", nombre="Búnker de Basalto", extra_precio=800,
         desc="Basalto negro con vetas de lava, puerta blindada y aletas de refrigeración.",
         ven="base", feats=["contrafuertes", "vetas", "blindada", "aletas", "chimeneas_chicas"]),
    dict(id="basalto_forja", nombre="Forja volcánica", extra_precio=900,
         desc="Tres chimeneas incandescentes, canal de lava junto a la puerta, yunque y tuberías de refrigeración.",
         ven="troneras", feats=["contrafuertes", "vetas", "blindada", "chimeneas", "canal", "yunque", "tuberias"],
         pal=dict(bas=(0.16, 0.13, 0.12), bas2=(0.26, 0.20, 0.17))),
    dict(id="basalto_obsidiana", nombre="Casa de obsidiana", extra_precio=1000,
         desc="Muros de vidrio volcánico y cristales rojos que brotan de las esquinas y del tejado.",
         ven="ojos", feats=["cristales", "vetas", "blindada", "cristales_techo"],
         pal=dict(bas=(0.05, 0.05, 0.08), bas2=(0.10, 0.09, 0.14), lava=(0.55, 0.15, 1.0), fuerza=1.4)),
    dict(id="basalto_ciudadela", nombre="Ciudadela", extra_precio=1100,
         desc="Techo escalonado tipo zigurat, cuatro torres con brasas y estandartes en la fachada.",
         ven="troneras", feats=["torres", "zigurat", "blindada", "estandartes", "vetas"],
         pal=dict(bas=(0.14, 0.13, 0.15), bas2=(0.28, 0.24, 0.22))),
    dict(id="basalto_geotermica", nombre="Planta geotérmica", extra_precio=900,
         desc="Tanques y tuberías por todas partes, chorros de vapor en el techo y pasarela con barandilla.",
         ven="base", feats=["contrafuertes", "blindada", "tuberias", "tanques", "vapor", "pasarela"],
         pal=dict(bas=(0.17, 0.16, 0.16), bas2=(0.30, 0.28, 0.26))),
    dict(id="basalto_roca", nombre="Casa de roca", extra_precio=750,
         desc="Un refugio excavado entre peñascos: rocas apiladas en los lados y el tejado, y grietas de lava.",
         ven="ojos", feats=["rocas", "vetas", "blindada"],
         pal=dict(bas=(0.20, 0.17, 0.15), bas2=(0.30, 0.25, 0.21))),
]


def _basalto(cfg):
    pal = cfg.get("pal", {})
    c = lambda k, d: pal.get(k, d)
    n = cfg["id"]
    L = Lote(n)
    B = L.add("basalto", c("bas", (0.13, 0.12, 0.13)), 0.15 if "obsidiana" in n else 0.95, 0.3 if "obsidiana" in n else 0.0)
    B2 = L.add("basalto_claro", c("bas2", (0.22, 0.19, 0.18)), 0.95)
    LV = L.add("lava", c("lava", (1.0, 0.36, 0.06)), 0.4, 0.0, c("lava", (1.0, 0.30, 0.04)), c("fuerza", 4.5))
    MT = L.add("metal", (0.10, 0.10, 0.11), 0.5, 0.7)
    HZ = L.add("peligro", (0.86, 0.66, 0.05), 0.7)
    IN = L.add("int", (0.16, 0.14, 0.14), 0.7, 0.3)
    CE = L.add("ceniza", (0.62, 0.60, 0.58), 1.0, 0.0, (0.5, 0.48, 0.46), 0.3, 0.55)
    VD = L.usa(VIDRIO_LAVA)
    CI = L.add("cielo", (0.30, 0.16, 0.10), 0.9, 0.0, (0.30, 0.16, 0.10), 0.7)
    ES = L.add("estandarte", (0.55, 0.08, 0.06), 1.0)
    p = L.pieza()
    ex = 0.40
    cfg = dict(cfg, extra=ex, ven=BAS_VEN[cfg["ven"]])
    feats = cfg["feats"]
    muros(p, cfg, IN, B, VD)
    o = 0.175 + ex
    yf = -dist_ext("F", ex)

    def contrafuerte(cx, cy):
        p.hexa([(cx - 0.55, cy - 0.55, 0.0), (cx + 0.55, cy - 0.55, 0.0), (cx + 0.55, cy + 0.55, 0.0), (cx - 0.55, cy + 0.55, 0.0),
                (cx - 0.28, cy - 0.28, 2.6), (cx + 0.28, cy - 0.28, 2.6), (cx + 0.28, cy + 0.28, 2.6), (cx - 0.28, cy + 0.28, 2.6)], B2)

    if "contrafuertes" in feats:
        for sx in (-1, 1):
            for sy in (-1, 1):
                contrafuerte(sx * (MX + o + 0.10), sy * (MY + o + 0.10))
            contrafuerte(sx * (MX + o + 0.10), 0.0)
    if "vetas" in feats:
        for lado in ("F", "B", "L", "R"):
            span = 4.4 if lado in ("F", "B") else 3.2
            for k in range(5):
                u = ((k * 1.83 + (1.1 if lado in "BR" else 0.0)) % (2 * span)) - span
                z = 0.25 + (k * 0.61) % 1.1
                h = 0.5 + (k * 0.37) % 0.8
                if lado == "F" and abs(u) < 1.5:
                    continue
                if any(a - 0.15 < u < b + 0.15 for (a, b, cc, d) in cfg["ven"][lado]) and z + h > 1.3:
                    continue
                ext(p, lado, u - 0.03, u + 0.03, z, z + h, 0.0, 0.03, ex, LV)
                ext(p, lado, u + 0.03, u + 0.20, z + h - 0.05, z + h, 0.0, 0.03, ex, LV)
    if "blindada" in feats:
        a_p = PUERTA_A / 2
        ext(p, "F", -a_p - 0.30, -a_p, 0.0, PUERTA_H + 0.30, 0.0, 0.20, ex, MT)
        ext(p, "F", a_p, a_p + 0.30, 0.0, PUERTA_H + 0.30, 0.0, 0.20, ex, MT)
        ext(p, "F", -a_p - 0.30, a_p + 0.30, PUERTA_H, PUERTA_H + 0.30, 0.0, 0.20, ex, MT)
        for k in range(6):
            z = 0.10 + k * 0.38
            ext(p, "F", -a_p - 0.30, -a_p, z, z + 0.16, 0.20, 0.215, ex, HZ)
            ext(p, "F", a_p, a_p + 0.30, z, z + 0.16, 0.20, 0.215, ex, HZ)
        ext(p, "F", -1.5, 1.5, 2.75, 2.90, 0.0, 0.9, ex, B2)
        for x in (-1.4, 1.4):
            ext(p, "F", x - 0.08, x + 0.08, 0.0, 2.75, 0.74, 0.90, ex, MT)
        x_, y_ = pos_ext("F", 0.0, 0.06, ex)
        p.esfera(x_, y_, PUERTA_H + 0.16, 0.10, LV, lados=8, anillos=5)
        ext(p, "F", -1.6, 1.6, 0.0, 0.10, 0.0, 0.9, ex, B2)
        farol(p, "F", -1.75, 1.7, ex, MT, LV, r=0.08)
        farol(p, "F", 1.75, 1.7, ex, MT, LV, r=0.08)
    if "canal" in feats:
        ext(p, "F", -4.6, 4.6, 0.0, 0.03, 0.9, 1.25, ex, LV)
        ext(p, "F", -4.6, 4.6, 0.0, 0.06, 0.85, 0.9, ex, MT)
        ext(p, "F", -4.6, 4.6, 0.0, 0.06, 1.25, 1.30, ex, MT)
        ext(p, "F", -0.9, 0.9, 0.03, 0.07, 0.86, 1.29, ex, MT)
    if "yunque" in feats:
        x, y = 3.1, yf - 0.9
        ab(p, x - 0.35, x + 0.35, y - 0.20, y + 0.20, 0.0, 0.55, MT)
        ab(p, x - 0.55, x + 0.55, y - 0.24, y + 0.24, 0.55, 0.75, MT)
        cono(p, x + 0.75, y, 0.55, 0.15, 0.20, MT, lados=6)
    if "tuberias" in feats:
        for u in (-4.9, 4.9):
            ext(p, "B", u - 0.12, u + 0.12, 0.0, ALTO + 0.9, 0.05, 0.30, ex, MT)
        ext(p, "B", -4.9, 4.9, 2.2, 2.4, 0.10, 0.30, ex, MT)
        ext(p, "L", -3.2, 3.2, 0.5, 0.65, 0.05, 0.25, ex, MT)
        ext(p, "R", -3.2, 3.2, 0.5, 0.65, 0.05, 0.25, ex, MT)
        for u in (-2.0, 0.0, 2.0):
            ext(p, "R", u - 0.06, u + 0.06, 0.45, 0.7, 0.20, 0.30, ex, LV)
    if "estandartes" in feats:
        for u in (-3.3, 3.3):
            ext(p, "F", u - 0.35, u + 0.35, 0.6, 2.7, 0.0, 0.03, ex, ES)
            ext(p, "F", u - 0.40, u + 0.40, 2.7, 2.78, 0.0, 0.05, ex, MT)
            ext(p, "F", u - 0.06, u + 0.06, 1.0, 1.7, 0.03, 0.05, ex, LV)
    if "cristales" in feats:
        for sx in (-1, 1):
            for sy in (-1, 1):
                for (dx, dy, hh, r) in ((0.0, 0.0, 2.6, 0.32), (0.45, 0.2, 1.7, 0.22), (-0.3, 0.5, 1.3, 0.2)):
                    x, y = sx * (MX + o + 0.65) + dx * sx, sy * (MY + o + 0.65) + dy * sy
                    cono(p, x, y, 0.0, r, hh, LV, lados=5)
    if "rocas" in feats:
        for k in range(16):
            a_ = k * 2.4
            r = 0.4 + (math.sin(a_ * 3.1) + 1) * 0.35
            lado_x = (MX + o + r * 0.8) * (1 if k % 2 else -1)
            y = -3.6 + (k * 0.47) % 7.2
            p.esfera(lado_x + math.sin(k) * 0.2, y, r * 0.5, r, B2 if k % 3 else B, lados=7, anillos=5, achat=0.7)
        for k in range(6):
            x = -3.9 + k * 1.6
            r = 0.45 + (k % 3) * 0.2
            p.esfera(x, MY + o + r * 0.8, r * 0.5, r, B2 if k % 2 else B, lados=7, anillos=5, achat=0.7)
        for (x, y, r) in ((-3.9, -3.9, 0.7), (4.0, -4.0, 0.8), (-4.4, 0.0, 0.9)):
            p.esfera(x * 1.35, y * 1.05, r * 0.5, r, B, lados=7, anillos=5, achat=0.7)

    # Techo
    if "zigurat" in feats:
        e, f, zt = losa(p, CI, B, ex, 0.15, 0.55)
        for k, (ee, ff) in enumerate(((e - 0.6, f - 0.6), (e - 1.5, f - 1.5), (e - 2.6, f - 2.4))):
            ab(p, -ee, ee, -ff, ff, zt + k * 0.45, zt + (k + 1) * 0.45, B2 if k % 2 == 0 else B)
            ab(p, -ee - 0.02, ee + 0.02, -ff - 0.02, ff + 0.02, zt + (k + 1) * 0.45 - 0.06, zt + (k + 1) * 0.45, LV)
        p.cil(0.0, 0.0, zt + 1.35, 0.55, 0.42, 0.9, B2, lados=8)
        p.cil(0.0, 0.0, zt + 2.25, 0.46, 0.46, 0.07, LV, lados=8)
    else:
        e, f, zt = losa(p, CI, B, ex, VUELO - 0.2, 0.55)
        ab(p, -e + 0.2, e - 0.2, -f + 0.2, f - 0.2, zt, zt + 0.15, B2)
        zt += 0.15
    if "torres" in feats:
        for sx in (-1, 1):
            for sy in (-1, 1):
                cx, cy = sx * (e - 0.1), sy * (f - 0.1)
                p.cil(cx, cy, 0.0, 0.85, 0.7, ALTO + 1.7, B2, lados=8)
                p.cil(cx, cy, ALTO + 1.7, 0.95, 0.95, 0.20, B, lados=8)
                p.cil(cx, cy, ALTO + 1.9, 0.62, 0.62, 0.05, LV, lados=8)
    if "chimeneas_chicas" in feats:
        for k in range(14):
            x = -4.6 + k * 0.71
            ab(p, x, x + 0.08, -2.4, 0.2, zt, zt + 0.55, MT)
        p.cil(3.0, 1.7, zt, 0.55, 0.42, 1.6, B2, lados=10)
        p.cil(3.0, 1.7, zt + 1.6, 0.46, 0.46, 0.08, LV, lados=10)
        p.cil(-3.4, 1.9, zt, 0.30, 0.26, 0.9, MT, lados=8)
        p.cil(-3.4, 1.9, zt + 0.9, 0.28, 0.28, 0.05, LV, lados=8)
    if "chimeneas" in feats:
        for (x, y, h, r) in ((-3.2, 1.6, 2.8, 0.55), (0.0, 2.0, 3.4, 0.65), (3.2, 1.4, 2.4, 0.5)):
            p.cil(x, y, zt, r * 1.3, r, h, B2, lados=10)
            p.cil(x, y, zt + h, r + 0.10, r + 0.10, 0.12, B, lados=10)
            p.cil(x, y, zt + h + 0.12, r * 0.85, r * 0.85, 0.04, LV, lados=10)
            for k in range(3):
                p.cil(x, y, zt + 0.3 + k * (h / 3), r * 1.25 - k * 0.05, r * 1.25 - k * 0.05, 0.05, MT, lados=10)
        for k in range(10):
            x = -4.4 + k * 0.5
            ab(p, x, x + 0.08, -2.4, -0.4, zt, zt + 0.5, MT)
    if "cristales_techo" in feats:
        for (x, y, hh, r) in ((-3.0, 1.8, 1.9, 0.38), (-2.5, 2.2, 1.2, 0.25), (-3.5, 2.4, 1.0, 0.22), (3.2, -1.2, 1.6, 0.34), (3.6, -0.6, 0.9, 0.22), (0.5, 2.4, 1.3, 0.3)):
            cono(p, x, y, zt, r, hh, LV, lados=5)
    if "tanques" in feats:
        for (x, y, r, h) in ((-2.8, 1.4, 0.95, 1.6), (0.2, 1.8, 0.75, 1.3), (3.0, -1.6, 0.8, 1.5)):
            p.cil(x, y, zt, r, r, h, MT, lados=14)
            p.cil(x, y, zt + h, r * 0.85, r * 0.85, 0.12, B2, lados=14)
            for z in (0.4, h - 0.4):
                p.cil(x, y, zt + z, r + 0.03, r + 0.03, 0.06, HZ, lados=14)
        ab(p, -2.8, 0.2, 1.75, 1.85, zt + 1.0, zt + 1.1, MT)
    if "vapor" in feats:
        for (x, y) in ((3.4, 2.2), (-3.6, -1.6), (1.8, -1.9)):
            p.cil(x, y, zt, 0.25, 0.18, 0.7, MT, lados=8)
            for k in range(4):
                p.esfera(x + 0.05 * k, y, zt + 0.95 + k * 0.5, 0.3 + k * 0.12, CE, lados=8, anillos=5)
    if "pasarela" in feats:
        for x in (-4.6, 4.6):
            ab(p, x - 0.03, x + 0.03, -f + 0.3, f - 0.3, zt, zt + 0.95, MT)
        ab(p, -e + 0.15, e - 0.15, -f + 0.25, -f + 0.30, zt + 0.95, zt + 1.0, MT)
        ab(p, -e + 0.15, e - 0.15, -f + 0.25, -f + 0.30, zt + 0.50, zt + 0.53, MT)
        for x in [-e + 0.3 + 0.9 * k for k in range(int((2 * e - 0.6) / 0.9) + 1)]:
            ab(p, x - 0.03, x + 0.03, -f + 0.25, -f + 0.30, zt, zt + 1.0, MT)
    rodapie(p, MT, 0.12)
    for (x0, x1, y0, y1) in ((-IX, IX, -IY, -IY + 0.02), (-IX, IX, IY - 0.02, IY), (-IX, -IX + 0.02, -IY, IY), (IX - 0.02, IX, -IY, IY)):
        ab(p, x0, x1, y0, y1, 2.55, 2.60, LV)
    return cerrar(p, "casa_" + n)


# ------------------------------------------------------------
#  Registro de estilos: familia -> (constructor, variantes)
# ------------------------------------------------------------
FAMILIAS = [
    ("adobe", _adobe, ADO_VARIANTES),
    ("marmol", _marmol, MAR_VARIANTES),
    ("cristal", _cristal, CRI_VARIANTES),
    ("generica", _generica, GEN_VARIANTES),
    ("basalto", _basalto, BAS_VARIANTES),
]

# ------------------------------------------------------------
#  Generar y exportar
# ------------------------------------------------------------
for ob in [o for o in bpy.data.objects if o.name.startswith("casa_")]:
    bpy.data.objects.remove(ob, do_unlink=True)

SOLO = globals().get("SOLO_CASAS")     # p. ej. SOLO_CASAS = ["marmol_torre"] para rehacer unas pocas
resultado_casas = []
objs = []
catalogo = {}
for fam, fn, variantes in FAMILIAS:
    for cfg in variantes:
        catalogo[cfg["id"]] = {"familia": fam, "nombre": cfg["nombre"], "extra": cfg["extra_precio"], "descripcion": cfg["desc"]}
        if SOLO and cfg["id"] not in SOLO:
            continue
        try:
            ob = fn(cfg)
            objs.append((cfg["id"], ob, fam))
        except Exception as e:
            import traceback
            resultado_casas.append("FALLO construir " + cfg["id"] + ": " + traceback.format_exc()[-600:])

for id_, ob, fam in objs:
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    ruta = os.path.join(SALIDA_CASAS, id_ + ".glb")
    try:
        bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True,
                                  export_apply=True, export_yup=True)
        resultado_casas.append((id_, len(ob.data.vertices), os.path.getsize(ruta) // 1024))
    except Exception as e:
        resultado_casas.append("FALLO exportar " + id_ + ": " + str(e))

# Los datos que el servidor necesita (nombre, descripcion, extra): un solo origen.
with open(r"E:\naves mmo\server\casas_estilos.json", "w", encoding="utf-8") as fh:
    json.dump(catalogo, fh, ensure_ascii=False, indent=1)

# Cuadricula de muestra en el visor: una fila por familia.
fila = {}
for id_, ob, fam in objs:
    i = fila.get(fam, 0)
    fila[fam] = i + 1
    ob.location = (i * 18.0, [f[0] for f in FAMILIAS].index(fam) * 18.0, 0.0)

result = {"casas": resultado_casas}
