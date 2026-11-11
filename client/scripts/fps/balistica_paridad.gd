extends SceneTree

# Banco: la balistica del cliente (fps/Balistica.gd) da los mismos tiros que
# la del servidor (server/armas_mano.js). Los vectores de referencia salen de
# node (desviaSemilla({0,0,-1}, 0.05, semillaTiro(sal, n))).
#
#   Godot --headless --path client --script res://scripts/fps/balistica_paridad.gd

const B := preload("res://scripts/fps/Balistica.gd")
const CASOS := [
	[12345, 7, 1401185262, Vector3(0.029384516327937992, -0.034583248047595064, -0.9989697438634725)],
	[4000000000, 1, 1885098417, Vector3(-0.029554190420673827, -0.030011890855468695, -0.9991125243113801)],
	[1, 999, 1786503606, Vector3(-0.006074128961225171, -0.021095216987991074, -0.9997590193529599)],
]


func _init() -> void:
	var fallos := 0
	for c in CASOS:
		var s := B.semilla(int(c[0]), int(c[1]))
		var v := B.desvia(Vector3(0, 0, -1), 0.05, s)
		var ok: bool = s == int(c[2]) and v.distance_to(c[3]) < 1e-6
		if not ok:
			fallos += 1
		print(("  OK   " if ok else "  MAL  ") + "sal %d tiro %d -> semilla %d %s" % [c[0], c[1], s, str(v)])
	print("TODO CORRECTO" if fallos == 0 else "FALLOS: %d" % fallos)
	quit(1 if fallos > 0 else 0)
