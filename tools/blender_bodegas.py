# INTERIORES CON BODEGA: explorador, crucero y carguero.
#
#   E:/BLENDER/blender.exe -b --python "E:/naves mmo/tools/blender_bodegas.py"
#
# Reutiliza el adaptador y los materiales del subte (blender_metro.py) y las
# piezas del interior del crucero (blender_nave_crucero_interior.py: vestibulo,
# paredes con alcobas, aseo, cabina y `sala_de_carga`). La distribucion de las
# bodegas sale de server/bodegas.json -zonas de carga, porton, paso interno-:
# lo que se construye aqui es lo que valida el servidor.
#
# Salen a client/assets/naves/<clase>_interior.glb, cada uno con dos mallas:
# la del casco (con colision) y la de decoracion ("deco" en el nombre, sin
# colision), como el crucero. EL SUELO ES UN PLANO UNICO a y = SUELO: el juego
# le pone debajo una losa analitica (NaveInterior._suelo_solido).
#
# Ejes de Godot, origen en el umbral de la escotilla, la puerta mira a -x.

import os
import bpy

exec(open(r"E:\naves mmo\tools\blender_metro.py", encoding="utf-8").read())
exec(open(r"E:\naves mmo\tools\blender_nave_crucero_interior.py", encoding="utf-8").read())

SALIDA_NAVES = r"E:\naves mmo\client\assets\naves"


def _exporta(objs, nombre):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    ruta = os.path.join(SALIDA_NAVES, nombre + "_interior.glb")
    bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True)
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    return ruta


def _cabina_pequena(e, d, x0, x1, a, alto):
    """Cabina de un solo puesto: embudo desde la bodega, ventanal y asiento."""
    _piso(e, d, x0, x1, a)
    e.caja(x0, x1, alto, alto + 0.1, -a - 0.08, a + 0.08, "crema")
    for s in (-1, 1):
        e.caja(x0, x1, 0.0, alto, s * a, s * (a + 0.08), "crema")
        d.caja(x0, x1, 1.20, 1.26, s * (a - 0.05), s * a, "bronce")
    y_bajo, y_alto = 0.95, alto - 0.2
    e.caja(x1, x1 + 0.04, 0.0, y_bajo, -a, a, "crema")
    e.caja(x1, x1 + 0.04, y_bajo, y_alto, -a, a, "cristal")
    e.caja(x1, x1 + 0.04, y_alto, alto, -a, a, "crema")
    for zz in (-a + 0.05, 0.0, a - 0.05):
        d.caja(x1 - 0.08, x1 + 0.05, y_bajo, y_alto, zz - 0.04, zz + 0.04, "bronce")
    # consola, pantallas y asiento
    e.caja(x1 - 0.85, x1 - 0.1, 0.0, 0.95, -a + 0.1, a - 0.1, "crema_osc")
    for zz in (-0.4, 0.0, 0.4):
        d.caja(x1 - 0.8, x1 - 0.3, 0.95, 0.965, zz - 0.17, zz + 0.17, "negro")
        d.caja(x1 - 0.78, x1 - 0.32, 0.965, 0.975, zz - 0.15, zz + 0.15, "cian")
    e.caja(x1 - 1.55, x1 - 1.05, 0.42, 0.52, -0.3, 0.3, "acolchado")
    e.caja(x1 - 1.72, x1 - 1.55, 0.52, 1.15, -0.28, 0.28, "acolchado")
    e.caja(x1 - 1.5, x1 - 1.1, 0.0, 0.42, -0.24, 0.24, "bronce_osc")
    d.caja(x0 + 0.3, x1 - 0.3, alto - 0.06, alto - 0.04, -0.12, 0.12, "luz_calida")


def interior_scout():
    """Explorador: esclusa, una bodega de 3,3 x 2,5 m detras y la cabina."""
    alto = BODEGAS["scout"]["techo"]
    e = G(CLAVES)
    d = G(CLAVES)
    # esclusa 0 - 1.4
    av = 1.0
    _piso(e, d, 0.0, 1.4, av)
    for s in (-1, 1):
        e.caja(0.0, 1.4, 0.0, alto, s * av, s * (av + 0.08), "crema")
    e.caja(0.0, 1.4, alto, alto + 0.1, -av, av, "crema")
    _portal(d, 0.0, av - 0.05, alto - 0.15, "bronce", grosor=0.18, vuelo=0.12)
    for k in range(4):
        z0 = -av + k * (2 * av) / 4
        if k % 2 == 0:
            d.caja(0.1, 0.5, SUELO, SUELO + 0.004, z0, z0 + (2 * av) / 4, "amarillo")
    d.caja(0.9, 1.3, 1.0, 1.5, -av + 0.02, -av + 0.08, "bronce_osc")
    d.caja(0.95, 1.25, 1.1, 1.4, -av + 0.08, -av + 0.09, "cian")
    # bodega 1.4 - 4.8 (bodegas.json: zona [1.45, 4.75, -1.25, 1.25])
    sala_de_carga(e, d, 1.4, 4.8, -1.3, 1.3, alto,
                  huecos=(('x0', -av, av, alto - 0.2), ('x1', -0.9, 0.9, alto - 0.25)))
    # cabina 4.8 - 6.8
    _cabina_pequena(e, d, 4.8, 6.8, 0.9, alto)
    casco = e.objeto("nave_scout_interior")
    deco = d.objeto("nave_scout_interior_deco")
    return _exporta([casco, deco], "scout")


def _literas(e, d, x0, x1, a, prof):
    """Dos literas en la alcoba (lado -z), con colchon y luz de lectura."""
    z0, z1 = -(a + prof) + 0.05, -a - 0.05
    for y in (0.35, 1.45):
        e.caja(x0 + 0.05, x1 - 0.05, y, y + 0.14, z0, z1, "bronce_osc")
        d.caja(x0 + 0.1, x1 - 0.1, y + 0.14, y + 0.28, z0 + 0.05, z1 - 0.05, "acolchado")
        d.caja(x0 + 0.15, x0 + 0.6, y + 0.28, y + 0.38, z0 + 0.1, z1 - 0.1, "cojin")
        d.caja(x1 - 0.4, x1 - 0.2, y + 0.75, y + 0.8, z0 + 0.02, z0 + 0.06, "luz_suave")


def interior_carguero():
    """Carguero: esclusa, pasillo de tripulacion, bodega de 14 x 7,2 x 5 m con
    porton lateral, camara frigorifica y compartimento de contencion a popa, y
    la cabina al fondo."""
    c = BODEGAS["carguero"]["carga"]
    e = G(CLAVES)
    d = G(CLAVES)
    vestibulo(e, d)                                   # 0 - 3 (mismo que el crucero)
    a = ANCHO_PASILLO / 2.0
    _piso(e, d, 3.0, 7.0, a)
    ASEO = {"lado": 1, "x0": 3.6, "x1": 5.4, "prof": 1.7, "puerta": 0.95}
    LITERAS = {"lado": -1, "x0": 3.6, "x1": 6.4, "prof": 0.9}
    _paredes(e, d, 3.0, 7.0, a, alcobas=(LITERAS, ASEO))
    _aseo(e, d, ASEO, a)
    _literas(e, d, LITERAS["x0"], LITERAS["x1"], a, LITERAS["prof"])
    # BODEGA 7 - 21, +-3.6, 5 de alto (zona [7.1, 20.9, -3.5, 3.5])
    AB = 5.0
    sala_de_carga(e, d, 7.0, 21.0, -3.6, 3.6, AB, porton=c["porton"],
                  huecos=(('x0', -a, a, ALTO - 0.2), ('x1', -a, a, ALTO - 0.2),
                          ('x1', -3.0, -1.6, 2.3), ('x1', 1.6, 3.0, 2.3)))
    # Puente-grua: dos carriles bajo el techo y el carro con su gancho.
    for zz in (-2.6, 2.6):
        d.caja(7.2, 20.8, AB - 0.55, AB - 0.35, zz - 0.12, zz + 0.12, "amarillo")
    d.caja(12.6, 13.4, AB - 0.75, AB - 0.55, -2.8, 2.8, "amarillo")
    d.caja(12.8, 13.2, AB - 1.05, AB - 0.75, -0.3, 0.3, "negro")
    d.tubo((13.0, AB - 1.05, 0.0), (13.0, AB - 2.3, 0.0), 0.015, 0.015, "metal", lados=6)
    d.caja(12.88, 13.12, AB - 2.45, AB - 2.3, -0.12, 0.12, "amarillo")
    # Camara frigorifica (zona refrigerado) y contencion (zona contencion).
    sala_de_carga(e, d, 21.0, 25.0, -3.6, -a, ALTO, huecos=(('x0', -3.0, -1.6, 2.3),),
                  franja=False, pared_k="crema")
    for zz in (-3.5, -a - 0.1):
        d.caja(21.2, 24.8, 2.4, 2.45, zz - 0.02, zz + 0.02, "cian")
    d.caja(20.92, 21.0, 2.35, 2.5, -2.9, -1.7, "cian")
    sala_de_carga(e, d, 21.0, 25.0, a, 3.6, ALTO, huecos=(('x0', 1.6, 3.0, 2.3),), franja=False)
    for k in range(10):
        xx = 21.1 + k * 0.39
        d.caja(xx, xx + 0.19, 0.2, 0.5, 3.52, 3.5 + 0.0 + 0.02, "amarillo")
    d.caja(20.92, 21.0, 2.35, 2.5, 1.7, 2.9, "rojo")
    # pasillo entre las dos, hacia la cabina
    _piso(e, d, 21.0, 25.0, a)
    e.caja(21.0, 25.0, ALTO, ALTO + 0.1, -a, a, "metal")
    d.caja(21.3, 24.7, ALTO - 0.06, ALTO - 0.04, -0.12, 0.12, "luz_calida")
    casco = e.objeto("nave_carguero_interior")
    deco = d.objeto("nave_carguero_interior_deco")
    # Cabina: la del crucero (16 - 20.4), desplazada a 25 - 29.4.
    e2 = G(CLAVES)
    d2 = G(CLAVES)
    cabina(e2, d2)
    casco2 = e2.objeto("nave_carguero_interior_cabina")
    deco2 = d2.objeto("nave_carguero_interior_cabina_deco")
    for ob in (casco2, deco2):
        ob.location.x += 9.0
    return _exporta([casco, deco, casco2, deco2], "carguero")


print("CRUCERO", genera_interior_crucero())
print("SCOUT", interior_scout())
print("CARGUERO", interior_carguero())
