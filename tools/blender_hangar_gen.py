import os
_dir = r"E:\naves mmo\tools"
for _f in ("blender_metro.py", "blender_hangar_almacen.py"):
    exec(open(os.path.join(_dir, _f), encoding="utf-8").read())
_r = genera_almacen()
result = {"hangar": _r}
