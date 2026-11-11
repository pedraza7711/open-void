extends Node3D

# ============================================================
#  EL FPS: LOS BRAZOS DEL PILOTO Y SU ARMA EN PRIMERA PERSONA
#
#  Sustituye al arma suelta que flotaba delante de la camara. Los brazos son
#  los del PERSONAJE, con la ropa que lleve puesta: un AvatarPersonaje oculto
#  se viste con el atuendo del piloto (y se re-viste cuando cambia), y de cada
#  prenda visible se copia solo lo que pesa en brazos y manos (mangas,
#  guantes, piel) sobre el esqueleto de client/assets/fps/fps_<cuerpo>.glb.
#  Ese .glb (tools/blender_fps.py) trae el mismo esqueleto del personaje, las
#  cuatro armas colgadas de la mano derecha y las animaciones horneadas en
#  Blender: "<arma>_<reposo|sacar|guardar|disparo|recarga|correr|golpe>".
#
#  ENCIMA DE LAS ANIMACIONES, lo que no se puede hornear:
#    - balanceo con el raton (el arma se queda un poco atras al girar),
#    - balanceo al andar y al correr, golpe al aterrizar,
#    - retroceso con muelle (posicion y giro) y patada de camara,
#    - apuntar: el conjunto se mueve y gira hasta que la mira del arma queda
#      en el centro de la pantalla, mirando al frente,
#    - la corredera que retrocede, el gatillo, la celula que se suelta al
#      recargar y la nueva que llega en la mano izquierda,
#    - fogonazo con luz.
#
#  SIN ATRAVESAR PAREDES: con una pared a menos de un brazo delante, el arma se
#  recoge y se levanta (como en los juegos de este tipo). Los materiales llevan
#  use_fov_override: el arma tiene su FOV aunque el de la camara cambie al
#  esprintar o apuntar. (use_z_clip_scale tambien evitaria cruzar paredes, pero
#  acerca el arma en perspectiva y la empuja a los bordes de la pantalla.)
#
#  APARTE (en la superficie de un planeta): el piloto esta a decenas de km del
#  origen del mundo, donde un float32 solo distingue ~4 mm. Para unos brazos a
#  30 cm de la camara eso es un temblor de casi un grado en cada fotograma (al
#  andar o al girar, las manos y el arma bailaban y se deformaban). Con
#  `aparte`, el FPS se dibuja en un SubViewport con su propio mundo, en el
#  origen, con una camara quieta, el sol copiado (en el marco de la camara) y
#  el entorno del mundo; se superpone a la imagen en una CanvasLayer debajo del
#  HUD. boca_global() devuelve igualmente el punto del mundo de verdad.
#
#  Cuelga de la Camera3D del piloto. Quien lo usa (ArmaMano.gd) llama a
#  muestra_arma(), dispara(), recarga(), golpe() y, cada fotograma, a
#  movimiento(); y lee boca_global() y apuntando.
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const ESCENAS := {"Masculino": "res://assets/fps/fps_masculino.glb", "Femenino": "res://assets/fps/fps_femenino.glb"}
const DATOS := "res://assets/fps/fps_%s.json"

# Donde quedan los ojos del personaje en el .glb, en Godot (los da el .json de
# cada cuerpo): el conjunto se coloca para que caigan en la camara.
var _ojos := Vector3(0.0, 1.7107, 0.1361)
const FOV_ARMA := 58.0
const Z_CLIP := 1.0
# Con una pared a menos de esto delante, el arma se recoge.
const PARED := 0.8
# Cuanto se mueve el conjunto respecto de los ojos, por arma: lo que hace que el
# arma quede en su sitio en la pantalla (x derecha, y arriba, z atras).
const ENCUADRE := {
	"pistola_ligera": Vector3(0.035, 0.045, 0.06),
	"blaster": Vector3(0.035, 0.04, 0.06),
	"rifle_pulsos": Vector3(0.02, 0.035, 0.03),
	"rifle_precision": Vector3(0.02, 0.035, 0.03),
}
# Distancia de la mira al ojo al apuntar
const DIST_MIRA := {"pistola_ligera": 0.28, "blaster": 0.28, "rifle_pulsos": 0.17, "rifle_precision": 0.075}
# Retroceso por disparo: [atras (m), arriba (rad), lado (rad), patada de camara]
const RETROCESO := {
	"pistola_ligera": [0.035, 0.07, 0.025, 0.010],
	"blaster": [0.05, 0.10, 0.03, 0.016],
	"rifle_pulsos": [0.018, 0.035, 0.02, 0.006],
	"rifle_precision": [0.07, 0.16, 0.03, 0.030],
}
const PIEZAS := ["corredera", "cargador", "gatillo"]
# Capa propia del FPS (ademas de la visual del sitio): la luz de relleno solo
# alumbra esto. En los interiores la luz del techo pilla las manos de espaldas
# y salian negras.
const CAPA_FPS := 1 << 17

var capa: int = 1               # capa visual (la estacion dibuja solo la suya)
var mascara_pared: int = 1      # con que choca el rayo que mira si hay pared delante
var _pegado := 0.0
var piloto: Node = null         # PilotFPSController (velocidad, suelo, zoom)
var arma := ""
var apuntando := false
# El segundo aumento de la mira (la rueda con el rifle de precision): multiplica
# el zoom del arma.
var zoom_mult := 1.0
var datos: Dictionary = {}

var _camara: Camera3D
var _rig: Node3D
var _esqueleto: Skeleton3D
var _animador: AnimationPlayer
var _armas: Dictionary = {}     # id -> MeshInstance3D del arma
var _piezas: Dictionary = {}    # id -> {pieza: [nodo, transform de reposo]}
var _avatar: Node3D
var _ropa: Array = []           # las mallas de brazos copiadas
var _cache_brazos: Dictionary = {}
var _rehacer := false
var _cuerpo := ""

# Estado procedural
var _sway := Vector2.ZERO
var _sway_obj := Vector2.ZERO
var _fase := 0.0
var _bob := 0.0
var _caida := 0.0
var _vcaida := 0.0
var _en_suelo_antes := true
var _vy_antes := 0.0
var _ret_pos := 0.0
var _ret_vpos := 0.0
var _ret_rot := Vector3.ZERO
var _ret_vrot := Vector3.ZERO
var _patada := 0.0
var _ads := 0.0
var _corre := 0.0
var _corredera := 0.0
var _recarga := {}              # {t, dur, fase}
var _ocupado := 0.0             # segundos que falta de una animacion de una vez
var _luz: OmniLight3D
var _luz_mundo: OmniLight3D     # con `aparte`, el fogonazo que alumbra el mundo de verdad
# Quien lo lleva (ArmaMano): si esta oculto, el FPS tampoco se ve.
var dueno: Node3D = null

# Con `aparte` (ver la cabecera)
var _aparte: CanvasLayer = null
var _sub: SubViewport
var _subcam: Camera3D
var _sol: DirectionalLight3D
var _sol_real: DirectionalLight3D
var _t_entorno := 0.0
var _rot_cielo := Vector3.ZERO


## El raton llega a la ventana, no al SubViewport: se le reenvia al FPS.
class _Reenvio extends Node:
	var vm: Node
	func _input(ev: InputEvent) -> void:
		if is_instance_valid(vm):
			vm._input(ev)


func monta(camara: Camera3D, p_capa: int, p_piloto: Node, p_mascara: int = 1, p_aparte := false) -> void:
	_camara = camara
	capa = p_capa
	mascara_pared = p_mascara
	piloto = p_piloto
	name = "ViewModel"
	if p_aparte:
		_monta_aparte(camara)
	else:
		camara.add_child(self)
	_avatar = AVATAR.new()
	_avatar.name = "Ropero"
	_avatar.visible = false
	add_child(_avatar)
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		if str(red.look) != "":
			_avatar.viste_look(str(red.look))
		elif str(red.atuendo) != "":
			_avatar.viste(str(red.atuendo))
		red.atuendo_cambiado.connect(func(n): _avatar.viste(n); _rehacer = true)
		red.look_cambiado.connect(func(l): _avatar.viste_look(l); _rehacer = true)
	_luz = OmniLight3D.new()
	_luz.light_energy = 0.0
	_luz.omni_range = 3.5
	_luz.shadow_enabled = false
	_luz.layers = capa
	add_child(_luz)
	camara.cull_mask |= CAPA_FPS
	var relleno := OmniLight3D.new()
	relleno.name = "Relleno"
	relleno.position = Vector3(-0.25, 0.25, 0.15)
	relleno.omni_range = 1.6
	relleno.omni_attenuation = 0.6
	relleno.light_energy = 0.55
	relleno.light_color = Color(0.92, 0.95, 1.0)
	relleno.light_specular = 0.25
	relleno.light_cull_mask = CAPA_FPS
	relleno.layers = capa
	add_child(relleno)
	_rehacer = true
	if _aparte:
		_luz_mundo = OmniLight3D.new()
		_luz_mundo.light_energy = 0.0
		_luz_mundo.omni_range = 3.5
		_luz_mundo.shadow_enabled = false
		camara.add_child(_luz_mundo)


## El FPS en su propio mundo, en el origen (ver la cabecera).
func _monta_aparte(camara: Camera3D) -> void:
	_aparte = CanvasLayer.new()
	_aparte.name = "ViewModelAparte"
	# Encima del 3D y debajo de cualquier HUD.
	_aparte.layer = -1
	camara.add_child(_aparte)
	# El lienzo no se oculta con el piloto (un CanvasLayer no hereda la
	# visibilidad del 3D): lo apaga _sigue_mundo. Al montar en el speeder el
	# piloto se DESACTIVA, y con el todo lo que cuelga de el: sin esto el
	# ultimo fotograma del arma se quedaba pintado encima de la camara del
	# speeder. Se procesa siempre; el resto de _process, solo si la camara puede.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sub = SubViewport.new()
	_sub.own_world_3d = true
	_sub.transparent_bg = true
	# Fondo transparente: sin FSR ni FXAA de serie (project.godot), que lo dejan opaco.
	_sub.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	_sub.scaling_3d_scale = 1.0
	_sub.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_sub.handle_input_locally = false
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_aparte.add_child(_sub)
	_subcam = Camera3D.new()
	_subcam.near = 0.01
	_subcam.far = 20.0
	_sub.add_child(_subcam)
	_subcam.current = true
	_subcam.add_child(self)
	_sol = DirectionalLight3D.new()
	_sol.shadow_enabled = false
	_sub.add_child(_sol)
	var lienzo := TextureRect.new()
	lienzo.set_anchors_preset(Control.PRESET_FULL_RECT)
	lienzo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lienzo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lienzo.stretch_mode = TextureRect.STRETCH_SCALE
	lienzo.texture = _sub.get_texture()
	_aparte.add_child(lienzo)
	var reenvio := _Reenvio.new()
	reenvio.vm = self
	_aparte.add_child(reenvio)


## Quita el FPS (y, con `aparte`, su mundo y su lienzo).
func libera() -> void:
	if is_instance_valid(_luz_mundo):
		_luz_mundo.queue_free()
	if _aparte and is_instance_valid(_aparte):
		_aparte.queue_free()
	else:
		queue_free()


## Cada fotograma, con `aparte`: tamaño, sol y entorno del mundo de verdad.
func _sigue_mundo(delta: float) -> void:
	var ver := is_instance_valid(_camara) and _camara.is_inside_tree() and _camara.current and _camara.can_process() \
		and _camara.is_visible_in_tree() and visible and arma != "" \
		and (dueno == null or not is_instance_valid(dueno) or dueno.is_visible_in_tree())
	_aparte.visible = ver
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS if ver else SubViewport.UPDATE_DISABLED
	if not ver:
		return
	var vp := _camara.get_viewport()
	var tam := Vector2i(vp.get_visible_rect().size)
	if _sub.size != tam:
		_sub.size = tam
	_sub.msaa_3d = vp.msaa_3d
	_sub.screen_space_aa = vp.screen_space_aa
	_subcam.fov = _camara.fov
	_subcam.v_offset = _camara.v_offset
	_subcam.h_offset = _camara.h_offset
	var inv := _camara.global_transform.basis.orthonormalized().inverse()
	_t_entorno -= delta
	if _t_entorno <= 0.0:
		_t_entorno = 1.5
		_copia_entorno()
	if is_instance_valid(_sol_real) and _sol_real.is_inside_tree():
		_sol.visible = _sol_real.is_visible_in_tree()
		_sol.light_color = _sol_real.light_color
		_sol.light_energy = _sol_real.light_energy
		_sol.light_indirect_energy = _sol_real.light_indirect_energy
		# El sol en el marco de la camara: la camara de aqui no gira.
		_sol.transform.basis = inv * _sol_real.global_transform.basis.orthonormalized()
	else:
		_sol.visible = false
	if _subcam.environment:
		_subcam.environment.sky_rotation = (inv * Basis.from_euler(_rot_cielo)).get_euler()


func _copia_entorno() -> void:
	var mejor: DirectionalLight3D = null
	for n in _camara.get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		var l := n as DirectionalLight3D
		if l == _sol or l.get_viewport() != _camara.get_viewport() or not l.is_visible_in_tree():
			continue
		if mejor == null or l.light_energy > mejor.light_energy:
			mejor = l
	_sol_real = mejor
	var fuente: Environment = _camara.environment
	if fuente == null and _camara.get_world_3d():
		fuente = _camara.get_world_3d().environment
	if fuente == null and _camara.get_world_3d():
		fuente = _camara.get_world_3d().fallback_environment
	if fuente == null:
		_subcam.environment = null
		return
	var e := fuente.duplicate() as Environment
	_rot_cielo = fuente.sky_rotation
	# Lo que es del paisaje (niebla, reflejos, GI, brillo) no va en unas manos.
	e.fog_enabled = false
	e.volumetric_fog_enabled = false
	e.sdfgi_enabled = false
	e.ssao_enabled = false
	e.ssil_enabled = false
	e.ssr_enabled = false
	e.glow_enabled = false
	_subcam.environment = e


# ------------------------------------------------------------
#  El cuerpo y la ropa
# ------------------------------------------------------------

func _monta_rig(cuerpo: String) -> void:
	if _rig:
		_rig.queue_free()
	_rig = null
	_armas.clear()
	_piezas.clear()
	_cuerpo = cuerpo
	var f := FileAccess.open(DATOS % cuerpo.to_lower(), FileAccess.READ)
	if f:
		var j = JSON.parse_string(f.get_as_text())
		datos = j if j is Dictionary else {}
		var o: Array = datos.get("ojos", [0.0, -0.1361, 1.7107])
		_ojos = _de_blender(o)
	var ruta: String = ESCENAS.get(cuerpo, ESCENAS["Masculino"])
	var esc := load(ruta) as PackedScene
	if esc == null:
		return
	_rig = esc.instantiate()
	_rig.name = "Rig"
	_rig.rotation.y = PI
	add_child(_rig)
	_esqueleto = _rig.find_child("Skeleton3D", true, false) as Skeleton3D
	_animador = _rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for n in _animador.get_animation_list():
		var a := _animador.get_animation(n)
		a.loop_mode = Animation.LOOP_LINEAR if (n.ends_with("_reposo") or n.ends_with("_correr")) else Animation.LOOP_NONE
	var manos := _rig.find_child("Cuerpo_*_Manos", true, false)
	if manos:
		(manos as Node3D).visible = false
	for n in _rig.find_children("arma_*", "MeshInstance3D", true, false):
		var id := String(n.name).trim_prefix("arma_")
		_armas[id] = n
		var pz := {}
		for p in PIEZAS:
			var h := n.find_child("%s_%s" % [id, p], false, false) as Node3D
			if h:
				pz[p] = [h, h.transform]
		_piezas[id] = pz
		(n as Node3D).visible = id == arma
	_prepara_materiales(_rig)
	_coloca_rig()


func _coloca_rig() -> void:
	if _rig == null:
		return
	var enc: Vector3 = ENCUADRE.get(arma, Vector3.ZERO)
	# Girado media vuelta (el .glb mira a +Z): los ojos quedan en (0, 1.71, -0.136)
	_rig.position = -Vector3(-_ojos.x, _ojos.y, -_ojos.z) + enc


## Copia de la ropa visible del avatar oculto, solo hombros, brazos y manos.
func _viste() -> void:
	if _avatar == null or _avatar.modelo == null:
		return
	var cuerpo: String = _avatar.cuerpo if _avatar.cuerpo != "" else "Masculino"
	if _rig == null or cuerpo != _cuerpo:
		_monta_rig(cuerpo)
	if _esqueleto == null:
		return
	for m in _ropa:
		if is_instance_valid(m):
			m.queue_free()
	_ropa.clear()
	var esq_av := _avatar.modelo.find_child("Skeleton3D", true, false) as Skeleton3D
	for mi in _avatar.modelo.find_children("*", "MeshInstance3D", true, false):
		var src := mi as MeshInstance3D
		if not src.is_visible_in_tree() and not _visible_en_avatar(src):
			continue
		if src.mesh == null or src.skin == null:
			continue
		if String(src.name).contains("_Arma_"):
			continue
		var malla := _solo_brazos(src.mesh as ArrayMesh, src.skin, esq_av)
		if malla == null:
			continue
		var copia := MeshInstance3D.new()
		copia.name = "Ropa_" + String(src.name)
		copia.mesh = malla
		copia.skin = src.skin
		_esqueleto.add_child(copia)
		copia.skeleton = copia.get_path_to(_esqueleto)
		for i in range(malla.get_surface_count()):
			var mat := src.get_active_material(i)
			if mat:
				copia.set_surface_override_material(i, _material_fps(mat))
		copia.layers = capa | CAPA_FPS
		copia.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ropa.append(copia)


# El avatar esta oculto (visible = false en su raiz): lo que cuenta es si la
# prenda estaria a la vista con el avatar visible.
func _visible_en_avatar(n: Node3D) -> bool:
	var x: Node = n
	while x != null and x != _avatar:
		if x is Node3D and not (x as Node3D).visible:
			return false
		x = x.get_parent()
	return true


static func es_brazo(hueso: String) -> bool:
	for k in ["UpperArm", "LowerArm", "Hand", "Index", "Middle", "Ring", "Little", "Thumb", "Socket_Mano"]:
		if k in hueso:
			return true
	return false


## Los triangulos de `mesh` que pesan en los brazos (2 de 3 vertices con su
## hueso dominante en un brazo). Cacheado por malla.
func _solo_brazos(mesh: ArrayMesh, skin: Skin, esq: Skeleton3D) -> ArrayMesh:
	if mesh == null:
		return null
	var clave := mesh.get_rid().get_id()
	if _cache_brazos.has(clave):
		return _cache_brazos[clave]
	var brazo := {}
	for b in range(skin.get_bind_count()):
		var nombre := String(skin.get_bind_name(b))
		if nombre == "" and esq:
			nombre = esq.get_bone_name(skin.get_bind_bone(b))
		brazo[b] = es_brazo(nombre)
	var nueva := ArrayMesh.new()
	for s in range(mesh.get_surface_count()):
		var arr := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var huesos = arr[Mesh.ARRAY_BONES]
		var pesos = arr[Mesh.ARRAY_WEIGHTS]
		if huesos == null or pesos == null or verts.is_empty():
			continue
		var por := int(huesos.size() / verts.size())
		var es := PackedByteArray()
		es.resize(verts.size())
		for v in range(verts.size()):
			var mejor := 0
			var w := -1.0
			for k in range(por):
				if pesos[v * por + k] > w:
					w = pesos[v * por + k]
					mejor = huesos[v * por + k]
			es[v] = 1 if brazo.get(mejor, false) else 0
		var idx = arr[Mesh.ARRAY_INDEX]
		if idx == null:
			idx = PackedInt32Array(range(verts.size()))
		var quedan := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if es[idx[t]] + es[idx[t + 1]] + es[idx[t + 2]] >= 2:
				quedan.append(idx[t])
				quedan.append(idx[t + 1])
				quedan.append(idx[t + 2])
		if quedan.is_empty():
			continue
		arr[Mesh.ARRAY_INDEX] = quedan
		var formato := mesh.surface_get_format(s)
		var flags := formato & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		# Sin formas (blend shapes): en primera persona no se ven
		var limpio := []
		limpio.resize(Mesh.ARRAY_MAX)
		for i in range(Mesh.ARRAY_MAX):
			limpio[i] = arr[i]
		nueva.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, limpio, [], {}, flags)
		nueva.surface_set_material(nueva.get_surface_count() - 1, mesh.surface_get_material(s))
	var res: ArrayMesh = nueva if nueva.get_surface_count() > 0 else null
	_cache_brazos[clave] = res
	return res


# FOV propio y profundidad comprimida: el arma no se deforma al esprintar ni
# atraviesa paredes. Una copia por material (cacheada por el propio material).
var _mats: Dictionary = {}

func _material_fps(m: Material) -> Material:
	if _mats.has(m):
		return _mats[m]
	var c := m
	if m is BaseMaterial3D:
		var b := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
		if "use_fov_override" in b:
			b.set("use_fov_override", true)
			b.set("fov_override", FOV_ARMA)
		var zc := float(OS.get_environment("VM_ZCLIP")) if OS.get_environment("VM_ZCLIP") != "" else Z_CLIP
		if "use_z_clip_scale" in b and zc < 0.999:
			b.set("use_z_clip_scale", true)
			b.set("z_clip_scale", zc)
		c = b
	_mats[m] = c
	return c


func _prepara_materiales(raiz: Node) -> void:
	for mi in raiz.find_children("*", "MeshInstance3D", true, false):
		var g := mi as MeshInstance3D
		g.layers = capa | CAPA_FPS
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if g.mesh == null:
			continue
		for i in range(g.mesh.get_surface_count()):
			var mat := g.get_active_material(i)
			if mat:
				g.set_surface_override_material(i, _material_fps(mat))


# ------------------------------------------------------------
#  Lo que pide el arma
# ------------------------------------------------------------

func muestra_arma(id: String) -> void:
	if id == arma:
		return
	arma = id
	for k in _armas:
		(_armas[k] as Node3D).visible = k == id
	_coloca_rig()
	_recarga.clear()
	if id != "" and _animador and _animador.has_animation(id + "_sacar"):
		_animador.play(id + "_sacar", 0.05)
		_ocupado = _animador.current_animation_length
	visible = id != ""


func dispara() -> void:
	if arma == "" or _animador == null:
		return
	var r: Array = RETROCESO.get(arma, [0.03, 0.06, 0.02, 0.01])
	var k := 0.45 if apuntando else 1.0
	_ret_vpos += float(r[0]) * 18.0 * k
	_ret_vrot += Vector3(float(r[1]) * 16.0 * k, randf_range(-1.0, 1.0) * float(r[2]) * 16.0 * k, randf_range(-1.0, 1.0) * float(r[2]) * 8.0)
	_patada += float(r[3]) * (0.6 if apuntando else 1.0)
	_corredera = 1.0
	if _animador.has_animation(arma + "_disparo") and not apuntando:
		_animador.play(arma + "_disparo", 0.02)
		_animador.seek(0.0, true)
		_ocupado = _animador.current_animation_length
	_fogonazo()


func recarga(duracion: float) -> void:
	if arma == "" or _animador == null or not _animador.has_animation(arma + "_recarga"):
		return
	var a := _animador.get_animation(arma + "_recarga")
	_animador.play(arma + "_recarga", 0.08, a.length / maxf(duracion, 0.1))
	_recarga = {"t": 0.0, "dur": duracion, "fase": 0}
	_ocupado = duracion


func golpe() -> void:
	if arma == "" or _animador == null or not _animador.has_animation(arma + "_golpe"):
		return
	_animador.play(arma + "_golpe", 0.04)
	_ocupado = _animador.current_animation_length


## Cada fotograma: velocidad (global), si pisa suelo y si esprinta.
func movimiento(vel: Vector3, en_suelo: bool, corriendo: bool) -> void:
	var horiz := Vector2(vel.x, vel.z).length()
	if en_suelo:
		_fase += get_process_delta_time() * (6.0 + horiz * 1.1) * (1.0 if horiz > 0.5 else 0.0)
	_bob = move_toward(_bob, clampf(horiz / 5.0, 0.0, 1.4) if en_suelo else 0.0, get_process_delta_time() * 4.0)
	if en_suelo and not _en_suelo_antes and _vy_antes < -2.0:
		_vcaida -= clampf(-_vy_antes * 0.06, 0.0, 0.9)
	_en_suelo_antes = en_suelo
	_vy_antes = vel.y
	_corre = move_toward(_corre, 1.0 if (corriendo and not apuntando) else 0.0, get_process_delta_time() * 5.0)


func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var k := 0.25 if apuntando else 1.0
		_sway_obj += Vector2(ev.relative.x, ev.relative.y) * 0.0009 * k


## La boca del arma en global (para el rayo y el fogonazo).
func boca_global() -> Vector3:
	var p := _boca_aqui()
	if _aparte and is_instance_valid(_camara):
		# Del mundo aparte (camara quieta en el origen) al de verdad.
		return _camara.global_transform * (_subcam.global_transform.affine_inverse() * p)
	return p


## La boca en el mundo en el que se dibuja el FPS.
func _boca_aqui() -> Vector3:
	var n: Node3D = _armas.get(arma)
	if n == null:
		return global_position
	var b: Array = (datos.get("armas", {}).get(arma, {}) as Dictionary).get("boca", [0, 0.2, 0.07])
	return n.global_transform * _de_blender(b)


static func _de_blender(p: Array) -> Vector3:
	return Vector3(float(p[0]), float(p[2]), -float(p[1]))


func zoom() -> float:
	return float((datos.get("armas", {}).get(arma, {}) as Dictionary).get("zoom", 1.3)) * zoom_mult


## Cuanto lleva apuntado (0 cadera, 1 con la mira en el ojo).
func ads() -> float:
	return _ads


# ------------------------------------------------------------
#  Cada fotograma
# ------------------------------------------------------------

func _process(delta: float) -> void:
	if _rehacer:
		_rehacer = false
		_viste.call_deferred()
	if _aparte:
		_sigue_mundo(delta)
		if not (is_instance_valid(_camara) and _camara.can_process()):
			return
	if _rig == null or arma == "":
		return
	delta = minf(delta, 0.05)
	# Animacion de fondo: reposo o correr, cuando no hay una de una vez
	_ocupado -= delta
	if _ocupado <= 0.0 and _animador:
		var base := arma + ("_correr" if _corre > 0.5 else "_reposo")
		if _animador.current_animation != base and _animador.has_animation(base):
			_animador.play(base, 0.25)
	# Muelles: retroceso y caida
	_ret_vpos += (-_ret_pos * 220.0 - _ret_vpos * 22.0) * delta
	_ret_pos += _ret_vpos * delta
	_ret_vrot += (-_ret_rot * 190.0 - _ret_vrot * 20.0) * delta
	_ret_rot += _ret_vrot * delta
	_vcaida += (-_caida * 120.0 - _vcaida * 14.0) * delta
	_caida += _vcaida * delta
	_sway_obj = _sway_obj.lerp(Vector2.ZERO, 1.0 - exp(-delta * 6.0))
	_sway = _sway.lerp(_sway_obj, 1.0 - exp(-delta * 14.0))
	_patada = move_toward(_patada, 0.0, delta * 0.12)
	if _camara:
		_camara.v_offset = _patada * 0.4
	_corredera = move_toward(_corredera, 0.0, delta * 9.0)
	_ads = move_toward(_ads, 1.0 if (apuntando and _pegado < 0.3) else 0.0, delta * 6.5)
	# Pared delante: el arma se recoge (atras, abajo y apuntando arriba)
	var obj_pegado := 0.0
	if _camara and is_inside_tree():
		var o := _camara.global_position
		var dir := -_camara.global_transform.basis.z
		var q := PhysicsRayQueryParameters3D.create(o, o + dir * PARED, mascara_pared)
		var r := _camara.get_world_3d().direct_space_state.intersect_ray(q)
		if not r.is_empty():
			obj_pegado = clampf(1.0 - o.distance_to(r["position"]) / PARED, 0.0, 1.0) * 1.6
	_pegado = move_toward(_pegado, clampf(obj_pegado, 0.0, 1.0), delta * 4.0)
	# Cadera: balanceo, sway, caida y retroceso
	var b := _bob * (1.0 - _ads * 0.85)
	var hip := Transform3D()
	hip.origin = Vector3(sin(_fase) * 0.012 * b, -absf(cos(_fase)) * 0.010 * b + _caida * 0.06, _ret_pos)
	hip.basis = Basis.from_euler(Vector3(_ret_rot.x - _sway.y * 0.6 + _caida * 0.15, _ret_rot.y - _sway.x * 0.6, _ret_rot.z - _sway.x * 0.9 + sin(_fase * 0.5) * 0.01 * b))
	# Apuntar: la mira al centro, mirando al frente
	var t := hip
	if _ads > 0.001:
		t = hip.interpolate_with(_transform_mira() * Transform3D(Basis.from_euler(Vector3(_ret_rot.x * 0.5, _ret_rot.y * 0.3, 0.0)), Vector3(0, 0, _ret_pos * 0.6)), _suave(_ads))
	if _pegado > 0.001:
		var p := _suave(_pegado)
		t = Transform3D(Basis.from_euler(Vector3(1.2 * p, 0.35 * p, -0.3 * p)), Vector3(0.07 * p, -0.13 * p, 0.12 * p)) * t
	transform = t
	if piloto and "zoom_fov" in piloto:
		piloto.zoom_fov = lerpf(1.0, zoom(), _suave(_ads))
	_piezas_moviles(delta)


static func _suave(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


## Donde tiene que estar este nodo (respecto de la camara) para que la mira del
## arma quede a DIST_MIRA delante del ojo, mirando al frente y sin ladear.
func _transform_mira() -> Transform3D:
	var n: Node3D = _armas.get(arma)
	var d: Dictionary = datos.get("armas", {}).get(arma, {})
	if n == null or d.is_empty():
		return Transform3D()
	var m := _de_blender(d.get("mira", [0, 0, 0.1]))
	var inv := global_transform.affine_inverse()
	var mira := inv * (n.global_transform * m)
	var delante := (inv * (n.global_transform * (m + Vector3(0, 0, -0.1))) - mira).normalized()
	var arriba := (inv.basis * (n.global_transform.basis * Vector3.UP)).normalized()
	var actual := Basis(delante.cross(arriba).normalized(), arriba, -delante).orthonormalized()
	var giro := actual.inverse()   # lleva el arma a mirar a -Z con su arriba en +Y
	var dist: float = DIST_MIRA.get(arma, 0.25)
	return Transform3D(giro, Vector3(0, 0, -dist) - giro * mira)


func _piezas_moviles(delta: float) -> void:
	var pz: Dictionary = _piezas.get(arma, {})
	if pz.has("corredera"):
		var c: Array = pz["corredera"]
		(c[0] as Node3D).transform = (c[1] as Transform3D).translated_local(Vector3(0, 0, 0.022 * _corredera))
	if pz.has("gatillo"):
		var g: Array = pz["gatillo"]
		(g[0] as Node3D).transform = (g[1] as Transform3D).translated_local(Vector3(0, 0, 0.004 * _corredera))
	# La recarga: la celula cae, desaparece y la nueva llega con la mano izquierda
	if not _recarga.is_empty() and pz.has("cargador"):
		_recarga["t"] += delta
		var r: Dictionary = (datos.get("armas", {}).get(arma, {}) as Dictionary).get("recarga", {})
		var esc: float = float(_recarga["dur"]) / maxf(float(r.get("duracion", 1.5)), 0.1)
		var tt: float = float(_recarga["t"]) / maxf(esc, 0.01)
		var c: Array = pz["cargador"]
		var nodo := c[0] as Node3D
		var reposo := c[1] as Transform3D
		var suelta := float(r.get("suelta", 0.3))
		var nuevo := float(r.get("nuevo", 0.7))
		var entra := float(r.get("entra", 1.0))
		if tt < suelta:
			nodo.visible = true
			nodo.transform = reposo
		elif tt < suelta + 0.45:
			var k := (tt - suelta) / 0.45
			nodo.transform = reposo.translated_local(Vector3(0, -0.6 * k * k, 0.04 * k))
			nodo.visible = k < 0.9
		elif tt < nuevo:
			nodo.visible = false
		elif tt < entra:
			var k2 := (tt - nuevo) / maxf(entra - nuevo, 0.01)
			nodo.visible = true
			# Viene en la mano: 5 cm por debajo y 2 detras del pozo, y entra
			nodo.transform = reposo.translated_local(Vector3(0, -0.05, 0.02) * (1.0 - _suave(k2)))
		else:
			nodo.visible = true
			nodo.transform = reposo
		if float(_recarga["t"]) > float(_recarga["dur"]):
			_recarga.clear()


func _fogonazo() -> void:
	var col: Color = {"pistola_ligera": Color(1.0, 0.6, 0.25), "blaster": Color(0.35, 0.85, 1.0),
		"rifle_pulsos": Color(0.75, 0.45, 1.0), "rifle_precision": Color(1.0, 0.7, 0.3)}.get(arma, Color.ORANGE)
	_luz.light_color = col
	_luz.global_position = _boca_aqui()
	_luz.light_energy = 2.5
	var tw := _luz.create_tween()
	tw.tween_property(_luz, "light_energy", 0.0, 0.07)
	if is_instance_valid(_luz_mundo):
		_luz_mundo.light_color = col
		_luz_mundo.global_position = boca_global()
		_luz_mundo.light_energy = 2.5
		var tw2 := _luz_mundo.create_tween()
		tw2.tween_property(_luz_mundo, "light_energy", 0.0, 0.07)
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.09, 0.09) * (1.6 if arma == "rifle_precision" else 1.0)
	q.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = col
	mat.albedo_texture = _textura_destello()
	q.material_override = _material_fps(mat)
	q.layers = capa
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(q)
	q.global_position = _boca_aqui()
	q.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	var t2 := q.create_tween()
	t2.tween_property(q, "scale", Vector3.ONE * 1.6, 0.05)
	t2.tween_callback(q.queue_free)


static var _destello: Texture2D = null

static func _textura_destello() -> Texture2D:
	if _destello == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.25, Color(1, 1, 1, 0.8))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_destello = t
	return _destello
