# Genera todas las piezas del subte y las exporta a client/assets/metro (ver blender_metro.py).
import os
_dir = r"E:\naves mmo\tools"
for _f in ("blender_metro.py", "blender_metro_esc.py"):
    exec(open(os.path.join(_dir, _f), encoding="utf-8").read())

_objs = genera_base()
for _n, _fn in genera_escenarios():
    _ob = _fn()
    _ob.name = _n
    _objs.append((_n, _ob))

_res = []
for _i, (_n, _ob) in enumerate(_objs):
    _kb = exporta_metro(_ob, _n)
    _bb = [_ob.matrix_world @ Vector(c) for c in _ob.bound_box]
    _res.append((_n, _kb, [round(min(v[k] for v in _bb), 1) for k in range(3)], [round(max(v[k] for v in _bb), 1) for k in range(3)], len(_ob.data.polygons)))
    _ob.location = (_i * 60.0, 0.0, 0.0)
result = _res
