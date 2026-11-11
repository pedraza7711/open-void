# Edificios de las ciudades planetarias, por familia de estilo, exportados a GLB con COLOR DE VERTICE
# (client/assets/ciudad/<familia>_<id>.glb) y un catalogo (edificios.json) con la altura, la planta y
# la silueta lejana de cada uno. El cliente los planta con MultiMesh en PlanetCity.gd y los pinta con
# el shader de la ciudad, asi que las ventanas y el neon salen de ahi.
#
# Se ejecuta DENTRO de Blender (MCP: exec(open(RUTA, encoding="utf-8").read())).
# SOLO_CIUDAD = ["marmol"] rehace solo una familia.
#
# Cuatro ideas de SWTOR/SWG: Coruscant y Cristal (torres de cristal escalonadas y neon), Theed
# (marmol, columnatas y cupulas verdes), Mos Eisley/Mos Espa (adobe y cupulas), Nar Shaddaa (bloques
# industriales apilados, carteles enormes) y Dromund Kaas/Basalto (agujas goticas de basalto y lava).

import os
_dir = r"E:\naves mmo\tools"
for _f in ("blender_ciudad_base.py", "blender_ciudad_fam1.py", "blender_ciudad_fam2.py", "blender_ciudad_props.py", "blender_ciudad_fam3.py"):
    exec(open(os.path.join(_dir, _f), encoding="utf-8").read())

FAMILIAS_CIUDAD = [("cristal", CRISTAL), ("marmol", MARMOL), ("adobe", ADOBE), ("generica", GENERICA), ("basalto", BASALTO)]
_solo = globals().get("SOLO_CIUDAD")

for ob in [o for o in bpy.data.objects if o.get("ciudad_edificio")]:
    bpy.data.objects.remove(ob, do_unlink=True)

catalogo_ciudad = {}
resumen = []
fila = 0
for fam, fns in FAMILIAS_CIUDAD:
    lista = []
    for col, fn in enumerate(fns):
        ed = fn()
        planta_baja(ed, PB_PAL[fam])
        info, ob = exporta(ed, fam)
        ob["ciudad_edificio"] = True
        ob.location = (col * 90.0, fila * 90.0, 0.0)
        lista.append(info)
        resumen.append((fam, info["id"], info["h"], info["tris"]))
    catalogo_ciudad[fam] = lista
    fila += 1

# Mobiliario urbano y centros de plaza (props.json): farolas, bancos, arboles, puestos, fuentes...
catalogo_props = {}
for fam, lista in PROPS_CIUDAD:
    catalogo_props[fam] = []
    for col, (cat, fn) in enumerate(lista):
        ed = fn()
        info, ob = exporta(ed, "prop_" + fam)
        ob["ciudad_edificio"] = True
        ob.location = (col * 30.0, (fila + 1) * 90.0 + len(catalogo_props) * 30.0, 0.0)
        catalogo_props[fam].append({"id": ed.nombre, "cat": cat, "h": info["h"], "tris": info["tris"]})
        resumen.append(("prop_" + fam, ed.nombre, info["h"], info["tris"]))

with open(os.path.join(SALIDA, "edificios.json"), "w", encoding="utf-8") as fh:
    json.dump(catalogo_ciudad, fh)
with open(os.path.join(SALIDA, "props.json"), "w", encoding="utf-8") as fh:
    json.dump(catalogo_props, fh)
result = {"edificios": resumen, "total_tris": sum(r[3] for r in resumen)}
