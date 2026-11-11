# ============================================================
#  PELAJE DEL YERMÓN: tarjetas de pelo con textura de mechones
#
#  Cada tarjeta es una tira de 4 tramos que nace un poco por dentro
#  de la piel, sale según la normal y cae hacia el suelo y hacia atrás.
#  El largo depende de la zona: melena en cruz, joroba y cuello, barba
#  bajo la quijada, faldón en los flancos que cuelga hasta media pata
#  (el abrigo que le deja aguantar el frío; en el calor lo muda, que en
#  el juego es solo acortar el faldón), corto en grupa y patas, nada en
#  la nariz. Las normales de cada tarjeta copian la de la piel en su
#  raíz: así el pelo se ilumina como un volumen y no como láminas.
# ============================================================

import bpy, math, os
import numpy as np
from mathutils import Vector

VARIANTES = 4          # columnas del atlas de mechones
TRAMOS = 4


def _suave(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def largo(P, N):
    """Largo del pelo (m) en cada punto de la piel. P, N: (n,3)."""
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    ax = np.abs(x)
    L = np.full(len(P), 0.3, np.float32)                                   # grupa y lomo
    # melena: cuello, cruz y joroba
    melena = _suave(0.3, 1.0, y) * _suave(3.0, 2.5, y) * _suave(1.9, 2.4, z)
    # en lo alto de la joroba se queda en 0.45: más largo asomaría de punta
    L = np.maximum(L, 0.3 + 0.5 * melena * (1 - 0.6 * _suave(2.8, 3.2, z)))
    # barba y garganta
    barba = _suave(2.0, 2.4, y) * _suave(3.3, 3.05, y) * _suave(2.35, 1.95, z)
    L = np.maximum(L, 0.75 * barba)
    # faldón: en los flancos cuelga hasta ~0.85 m del suelo
    flanco = _suave(-1.9, -1.3, y) * _suave(2.1, 1.5, y) * _suave(1.15, 1.45, z) * _suave(2.4, 1.9, z)
    L = np.maximum(L, flanco * np.clip(z - 0.95, 0.3, 0.95))
    # patas: corto, con una "bota" sobre el pie
    pata = _suave(1.4, 1.1, z)
    L = L * (1 - pata) + pata * (0.17 + 0.08 * _suave(0.45, 0.25, z))
    L = np.where(z < 0.12, 0.0, L)                                         # suela y uñas
    # cabeza: flequillo corto en la frente, morro y nariz desnudos
    # caña del morro con pelo corto; nariz y labios desnudos
    morro = _suave(2.9, 3.05, y)
    L = L * (1 - morro) + morro * 0.09
    desnudo = np.clip(_suave(3.28, 3.38, y) + _suave(2.95, 3.1, y) * _suave(2.0, 1.9, z), 0, 1)
    L = L * (1 - desnudo)
    frente = _suave(2.6, 2.75, y) * _suave(2.55, 2.75, z)
    L = np.where(frente > 0.5, np.minimum(L, 0.28), L)
    # cola: borla en la punta
    cola = _suave(-2.5, -2.75, y)
    L = L * (1 - cola) + cola * (0.2 + 0.35 * _suave(2.0, 1.6, z))
    # orejas: pelo corto
    oreja = (ax > 0.47) & (y > 2.35) & (y < 2.75) & (z > 2.45)
    L = np.where(oreja, 0.1, L)
    return L


def tono_por_zona(P):
    """Capa más clara en cruz, joroba y lomo (la parte que da al sol);
    patas y barba más oscuras."""
    y, z = P[:, 1], P[:, 2]
    capa = _suave(-1.2, 0.0, y) * _suave(2.7, 2.2, y) * _suave(2.3, 2.85, z)
    patas = _suave(1.3, 0.9, z)
    barba = _suave(2.3, 2.6, y) * _suave(2.3, 2.0, z)
    return (1 + 1.1 * capa) * (1 - 0.3 * patas) * (1 - 0.2 * barba)


def _muestras(ob, n, rng):
    me = ob.data
    me.calc_loop_triangles()
    V = np.array([v.co for v in me.vertices], np.float32)
    VN = np.array([v.normal for v in me.vertices], np.float32)
    T = np.array([t.vertices for t in me.loop_triangles], np.int64)
    a, b, c = V[T[:, 0]], V[T[:, 1]], V[T[:, 2]]
    area = 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1)
    tri = rng.choice(len(T), n, p=area / area.sum())
    r1 = np.sqrt(rng.random(n)); r2 = rng.random(n)
    w = np.stack([1 - r1, r1 * (1 - r2), r1 * r2], 1).astype(np.float32)
    P = (V[T[tri]] * w[:, :, None]).sum(1)
    N = (VN[T[tri]] * w[:, :, None]).sum(1)
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    return P, N, area.sum()


def tarjetas(cuerpo, nombre="yermon_pelo", n_obj=4200, semilla=7, excluir=None, ensancha=1.0):
    """ensancha: con menos tarjetas (versiones lejanas), cada una más ancha para tapar igual."""
    rng = np.random.default_rng(semilla)
    P, N, area = _muestras(cuerpo, n_obj * 3, rng)
    L = largo(P, N)
    # más tarjetas donde el pelo es largo (tapan más, pero el faldón y la
    # melena son lo que da la silueta) y ninguna donde no hay pelo
    peso = np.where(L > 0.06, 0.6 + 0.6 * L, 0.0)
    if excluir is not None:
        peso = np.where(excluir(P), 0.0, peso)
    elegir = rng.random(len(P)) < peso / peso.max()
    idx = np.flatnonzero(elegir)[:n_obj]
    P, N, L = P[idx], N[idx], L[idx]
    n = len(P)
    print("pelo:", n, "tarjetas sobre", round(float(area), 1), "m2")

    TONO = tono_por_zona(P)
    caida = np.array([0, -0.32, -1.0], np.float32)
    caida /= np.linalg.norm(caida)
    verts, normales, uvs, caras, tonos = [], [], [], [], []
    for i in range(n):
        p, nrm, l = P[i], N[i], float(L[i]) * rng.uniform(0.8, 1.15)
        g = caida.copy()
        if p[1] > 2.2:                      # barba y cara: cae recto
            g = np.array([0, 0.1, -1.0], np.float32)
        # raya en el espinazo: lo de arriba se peina hacia su lado
        lado = float(np.sign(p[0])) if abs(p[0]) > 0.05 else float(rng.choice([-1, 1]))
        g = g + np.array([lado * 0.9 * max(float(nrm[2]), 0.0), 0, 0], np.float32)
        g = g + rng.normal(0, 0.12, 3).astype(np.float32)
        g /= np.linalg.norm(g)
        # La caída se pega a la piel: en el lomo "hacia abajo" apuntaría dentro
        # del cuerpo, así que allí el pelo se peina hacia atrás y los lados.
        # Donde la piel ya mira abajo (panza, barba) cae libre.
        gt = g - nrm * float(g @ nrm)
        if np.linalg.norm(gt) < 1e-3:
            gt = np.array([0, -1, 0], np.float32) - nrm * float(nrm[1] * -1)
        gt /= np.linalg.norm(gt)
        libre = max(-float(nrm[2]), 0.0)
        g = gt * (1 - libre) + g * libre
        g = g / np.linalg.norm(g) + nrm * 0.12
        g /= np.linalg.norm(g)
        # el pelo corto se levanta algo; el largo se tumba con su peso
        despega = (0.4 if l < 0.35 else 0.22) * (1 - 0.6 * max(float(nrm[2]), 0.0))
        ancho = (0.08 + 0.22 * min(l, 1.0)) * rng.uniform(0.8, 1.2) * ensancha
        # eje del ancho: tangente perpendicular a la caída, con un giro al azar
        w = np.cross(g, nrm)
        if np.linalg.norm(w) < 1e-3:
            w = np.cross(np.array([1, 0, 0], np.float32), nrm)
        w /= np.linalg.norm(w)
        giro = rng.uniform(-0.6, 0.6)
        w = w * math.cos(giro) + np.cross(nrm, w) * math.sin(giro)
        var = int(rng.integers(VARIANTES))
        u0, u1 = var / VARIANTES + 0.004, (var + 1) / VARIANTES - 0.004
        base = len(verts)
        tono = rng.uniform(0.72, 1.12) * float(TONO[i])
        pos = p - nrm * 0.035
        for k in range(TRAMOS + 1):
            t = k / TRAMOS
            if k > 0:
                f = min(1.0, (t ** 0.8) * (1 - despega) + 0.25)
                d = nrm * (1 - f) + g * f
                d /= np.linalg.norm(d)
                pos = pos + d * (l / TRAMOS)
            a = ancho * (1 - 0.55 * t)
            verts += [pos - w * a * 0.5, pos + w * a * 0.5]
            normales += [nrm, nrm]
            tonos += [tono, tono]
            uvs += [(u0, 1 - t), (u1, 1 - t)]
            if k > 0:
                caras.append((base + 2 * k - 2, base + 2 * k - 1, base + 2 * k + 1, base + 2 * k))
    me = bpy.data.meshes.new(nombre)
    me.from_pydata([tuple(v) for v in verts], [], caras)
    uv = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        poly.use_smooth = True
        for li in poly.loop_indices:
            uv.data[li].uv = uvs[me.loops[li].vertex_index]
    me.normals_split_custom_set_from_vertices([tuple(v) for v in normales])
    col = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    for i, t in enumerate(tonos):
        col.data[i].color = (t, t * 0.98, t * 0.95, 1.0)
    ob = bpy.data.objects.new(nombre, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ------------------------------------------------------------
#  TEXTURA DE MECHONES (gris; el color lo pone el material)
# ------------------------------------------------------------

def textura_mechones(ruta, ancho=1024, alto=1024, semilla=11):
    rng = np.random.default_rng(semilla)
    col = ancho // VARIANTES
    alfa = np.zeros((alto, ancho), np.float32)
    luz = np.zeros((alto, ancho), np.float32)
    peso = np.zeros((alto, ancho), np.float32)
    for v in range(VARIANTES):
        x0c = v * col
        # denso, como las tarjetas de pelo de los juegos: opaco hasta ~80 % del largo y
        # deshilachado solo en la punta. Con hebras sueltas y huecos el alfa se quedaba
        # en ~0.2 a media tarjeta y en el juego (sin las muestras de Blender) no se veía
        for _ in range(430 + 60 * v):
            largo_f = rng.uniform(0.72, 1.0)
            filas = int(alto * largo_f)
            yy = np.arange(filas)
            t = yy / alto
            # más hebras al centro de la columna: los lados de la tarjeta se deshilachan y no se
            # ve su contorno (en el juego, cada tarjeta se leía como una escama)
            xc = x0c + col * float(np.clip(0.5 + rng.normal(0, 0.2), 0.06, 0.94))
            # ondulado suave y un poco de abanico hacia la punta
            xs = xc + rng.uniform(-1, 1) * 18 * t + np.sin(t * rng.uniform(3, 9) + rng.uniform(0, 6)) * rng.uniform(2, 7)
            grosor = rng.uniform(1.8, 3.8) * (1 - 0.55 * t / largo_f)
            brillo = rng.uniform(0.55, 1.0)
            a_hebra = (1 - (t / largo_f) ** 6) * rng.uniform(0.85, 1.0)
            fila = alto - 1 - yy                      # raíz arriba (v = 1)
            for dx in range(-4, 5):
                xi = np.clip(np.round(xs).astype(int) + dx, x0c, x0c + col - 1)
                cobertura = np.clip(grosor - np.abs(xi - xs), 0, 1)
                aa = cobertura * a_hebra
                np.maximum.at(alfa, (fila, xi), aa)
                np.add.at(luz, (fila, xi), aa * brillo)
                np.add.at(peso, (fila, xi), aa)
    gris = np.where(peso > 0, luz / np.maximum(peso, 1e-4), 0.7)
    # raíz en sombra (oclusión dentro del pelaje), puntas aclaradas por el sol
    v_coord = np.linspace(0, 1, alto)[:, None]            # 0 abajo = punta
    # raíz solo algo más oscura: muy oscura asomaba entre las puntas de la tarjeta de encima
    gris = gris * (0.72 + 0.28 * (1 - v_coord) ** 0.6) * (1 + 0.25 * (1 - v_coord) ** 3)
    img = np.zeros((alto, ancho, 4), np.float32)
    img[..., 0] = img[..., 1] = img[..., 2] = np.clip(gris, 0, 1)
    # la raíz entra fundida: si no, el borde superior de cada tarjeta se ve
    raiz = np.clip((v_coord - 0.0) / 0.02, 0, 1) * np.clip((1 - v_coord) / 0.06, 0, 1)
    img[..., 3] = np.clip(alfa * 1.15, 0, 1) * np.maximum(raiz, 0)
    # la fila 0 del array es la punta y Blender guarda la fila 0 abajo:
    # v=0 punta, v=1 raíz, como las UV de las tarjetas
    im = bpy.data.images.new(os.path.basename(ruta), ancho, alto, alpha=True)
    im.pixels.foreach_set(img.ravel())
    im.filepath_raw = ruta
    im.file_format = 'PNG'
    im.save()
    return im


def material_pelo(nombre, imagen, color):
    m = bpy.data.materials.new(nombre)
    nt = m.node_tree if m.node_tree else None
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = imagen
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = 'RGBA'
    mul.blend_type = 'MULTIPLY'
    mul.inputs["Factor"].default_value = 1.0
    mul.inputs[7].default_value = color
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    mul2 = nt.nodes.new("ShaderNodeMix")
    mul2.data_type = 'RGBA'
    mul2.blend_type = 'MULTIPLY'
    mul2.inputs["Factor"].default_value = 1.0
    nt.links.new(tex.outputs["Color"], mul2.inputs[6])
    nt.links.new(vc.outputs["Color"], mul2.inputs[7])
    nt.links.new(mul2.outputs[2], mul.inputs[6])
    nt.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = 0.8
    m.use_backface_culling = False
    try:
        m.surface_render_method = 'DITHERED'
    except Exception:
        m.blend_method = 'HASHED'
    return m
