extends SceneTree

# PARIDAD DEL IFCS ENTRE SERVIDOR Y CLIENTE (lado cliente)
#
#     node server/tests/ifcs_paridad.js      (primero: escribe el vuelo)
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/ifcs_paridad.gd
#
# Repite paso a paso el vuelo de _ifcs_paridad.json con scripts/IFCS.gd y lo
# compara con lo que calculo server/ifcs.js. Si las dos copias se separan, la
# prediccion del cliente corregiria contra el servidor en cada paquete: la
# nave propia temblaria.

const IFCS := preload("res://scripts/IFCS.gd")

const TOL_POS := 1e-6
const TOL_VEL := 1e-7
const TOL_EJE := 1e-9


func _initialize() -> void:
	var f := FileAccess.open("res://tests/_ifcs_paridad.json", FileAccess.READ)
	if f == null:
		print("FALLA: no hay tests/_ifcs_paridad.json (corre antes node server/tests/ifcs_paridad.js)")
		quit(1)
		return
	var datos: Dictionary = JSON.parse_string(f.get_as_text())
	var p: Dictionary = datos["perfil"]
	# Los daños de los sistemas: con_danos tiene que dar el mismo perfil que conDanos.
	var p_danos: Dictionary = IFCS.con_danos(p, datos.get("danos", {}))
	var desde_danos := int(datos.get("desdeDanos", 1 << 30))
	var ref: Dictionary = datos.get("perfilDanado", {})
	for grupo in ["acel", "giro", "acelGiro"]:
		for k in ref.get(grupo, {}):
			if absf(float(p_danos[grupo][k]) - float(ref[grupo][k])) > 1e-9:
				print("FALLA: con_danos difiere en %s.%s" % [grupo, k])
				quit(1)
				return
	var av_ref: Dictionary = ref.get("averia", {})
	var av_gd: Dictionary = p_danos.get("averia", {})
	if av_ref.size() != av_gd.size():
		print("FALLA: con_danos difiere en averia")
		quit(1)
		return
	for k in av_ref:
		if absf(float(av_gd[k]) - float(av_ref[k])) > 1e-9:
			print("FALLA: con_danos difiere en averia.%s" % k)
			quit(1)
			return
	if ref.has("boost") and absf(float(p_danos["boost"]) - float(ref["boost"])) > 1e-9:
		print("FALLA: con_danos difiere en boost")
		quit(1)
		return
	var env: Dictionary = datos["env"]
	var e: Dictionary = (datos["inicio"] as Dictionary).duplicate()
	var peor_pos := 0.0
	var peor_vel := 0.0
	var peor_eje := 0.0
	var peor_otros := 0.0
	var primer_malo := -1
	var i := 0
	var t0 := float(datos.get("t0", 0.0))
	var salto_vel := int(datos.get("saltoVel", -1))
	for paso in datos["pasos"]:
		var cfg: Dictionary = paso["cfg"]
		var t := {}
		env["t"] = t0 + float(i) * IFCS.PASO
		var pe: Dictionary = paso.get("env", {})
		for k in pe:
			env[k] = float(pe[k])
		if i == salto_vel:
			e["vx"] = 90.0; e["vy"] = 4.0; e["vz"] = 120.0
		IFCS.paso(e, paso["m"], cfg, p_danos if i >= desde_danos else p, env, IFCS.PASO, t)
		var s: Dictionary = paso["e"]
		var dp := Vector3(float(e["px"]) - float(s["px"]), float(e["py"]) - float(s["py"]), float(e["pz"]) - float(s["pz"])).length()
		var dv := Vector3(float(e["vx"]) - float(s["vx"]), float(e["vy"]) - float(s["vy"]), float(e["vz"]) - float(s["vz"])).length()
		var de := 0.0
		for k in ["fx", "fy", "fz", "ux", "uy", "uz"]:
			de = maxf(de, absf(float(e[k]) - float(s[k])))
		var dotros := 0.0
		for k in ["wp", "wy", "wr", "boost", "estres", "inconsciente", "cruceroVel", "hielo", "empA"]:
			dotros = maxf(dotros, absf(float(e[k]) - float(s[k])))
		dotros = maxf(dotros, absf(float(t["gVer"]) - float(paso["t"]["gVer"])))
		dotros = maxf(dotros, absf(float(t["empAde"]) - float(paso["t"]["empAde"])))
		dotros = maxf(dotros, absf(float(t["tope"]) - float(paso["t"]["tope"])))
		for k in ["alfa", "beta", "perdida", "aero", "hielo", "suelo", "avGui", "avAla"]:
			if paso["t"].has(k):
				dotros = maxf(dotros, absf(float(t[k]) - float(paso["t"][k])))
		peor_pos = maxf(peor_pos, dp)
		peor_vel = maxf(peor_vel, dv)
		peor_eje = maxf(peor_eje, de)
		peor_otros = maxf(peor_otros, dotros)
		if primer_malo < 0 and (dp > TOL_POS or dv > TOL_VEL or de > TOL_EJE or dotros > 1e-7):
			primer_malo = i
		i += 1
	print("pasos: %d" % i)
	print("peor diferencia: posicion %s m, velocidad %s m/s, ejes %s, giros/estres/telemetria %s" % [str(peor_pos), str(peor_vel), str(peor_eje), str(peor_otros)])
	if primer_malo >= 0:
		print("FALLA: se separan desde el paso %d" % primer_malo)
		quit(1)
	else:
		print("TODO CORRECTO")
		quit(0)
