extends SceneTree

# GALERIA DE ROPA SENTADA (para elegir ViajeroSentado.ROPA)
#
#     ROPA=Tecnico,Colono,... FOTOS=<dir> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/viajeros_ropa_fotos.gd
#
# Sienta en butacas cada atuendo (fila de arriba, femenino; abajo,
# masculino) y saca una foto por cada ocho. Sin ROPA, todos los atuendos.

const VIAJERO := preload("res://scripts/ViajeroSentado.gd")
const AVATAR := preload("res://scripts/AvatarPersonaje.gd")


func _initialize() -> void:
	_arranca.call_deferred()


func _dura(seg: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seg * 1000.0:
		await process_frame


func _arranca() -> void:
	var lista: Array = []
	if OS.get_environment("ROPA") != "":
		lista = Array(OS.get_environment("ROPA").split(","))
	else:
		lista = Array(AVATAR.atuendos("Masculino"))
	var dir := OS.get_environment("FOTOS")
	var butaca: PackedScene = load("res://assets/decoracion/ps_butaca.glb")
	var mundo := Node3D.new()
	get_root().add_child(mundo)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-40, 20, 0)
	mundo.add_child(luz)
	var amb := WorldEnvironment.new()
	amb.environment = Environment.new()
	amb.environment.background_mode = Environment.BG_COLOR
	amb.environment.background_color = Color(0.25, 0.27, 0.3)
	amb.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	amb.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	mundo.add_child(amb)
	var cam := Camera3D.new()
	mundo.add_child(cam)
	cam.current = true
	var hoja := 0
	var i := 0
	while i < lista.size():
		var grupo := Node3D.new()
		mundo.add_child(grupo)
		var nombres: Array = []
		for k in 8:
			if i + k >= lista.size():
				break
			var atuendo := str(lista[i + k])
			nombres.append(atuendo)
			for f in 2:
				var cuerpo := "Femenino" if f == 0 else "Masculino"
				var pieza := butaca.instantiate() as Node3D
				pieza.position = Vector3(k * 0.95, 0, f * 1.4)
				pieza.rotation.y = PI
				grupo.add_child(pieza)
				var v = VIAJERO.new()
				pieza.add_child(v)
				v.monta("R%d:%d" % [i + k, f], "tolerante", atuendo)
				v.avatar.viste(AVATAR.con_cuerpo(atuendo, cuerpo))
				v.position = Vector3(0, 0.56, -0.02)
				v.alto = 0.56
				v.mano_izq = Vector3(-0.31, 0.095, -0.08)
				v.mano_der = Vector3(0.31, 0.095, -0.08)
		cam.position = Vector3(3.3, 2.3, 5.6)
		cam.look_at(Vector3(3.3, 0.55, 0.7), Vector3.UP)
		await _dura(2.0)
		await RenderingServer.frame_post_draw
		if dir != "":
			get_root().get_texture().get_image().save_png(dir.path_join("ropa_%02d.png" % hoja))
		print("ropa_%02d: %s" % [hoja, ", ".join(nombres)])
		grupo.queue_free()
		hoja += 1
		i += 8
	quit()
