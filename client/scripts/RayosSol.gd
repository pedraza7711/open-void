extends Node

# ============================================================
#  RAYOS DE SOL Y DESTELLO EN EL CRISTAL
#
#  Rayos de luz que se cuelan entre nubes y crestas al mirar hacia el sol, y
#  en la cabina el destello del sol en la cristalera (rayos_sol.gdshader).
#  Va en una CanvasLayer por debajo de las gotas del cristal y de los
#  filtros: los rayos estan "fuera", en el aire; las gotas y el destello,
#  en el cristal, pero el destello se suma y no tapa nada.
#
#  Si la nave tiene cupula (SalpicaduraAgua.tiene_cristal), el destello no
#  se pinta aqui sino SOBRE el cristal (cristal_cabina.gdshader): aqui
#  quedan solo los rayos, que estan en el aire y no en el vidrio.
#
#  Solo de dia, dentro de la atmosfera y con el sol en pantalla o cerca.
# ============================================================

const CAPA := -4

var _nave: Node3D = null
# La luz del sol. Si se deja nula se busca en /root/Main/StarLight (los
# bancos, que no montan Main.tscn, la pasan a mano).
var estrella: DirectionalLight3D = null
var _capa: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial
var fuerza := 0.0
var destello := 0.0


func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/rayos_sol.gdshader")
	_capa = CanvasLayer.new()
	_capa.layer = CAPA
	add_child(_capa)
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	_rect.visible = false
	_capa.add_child(_rect)


func configura(nave: Node3D) -> void:
	_nave = nave


func _process(delta: float) -> void:
	if _nave == null or not is_instance_valid(_nave):
		return
	var cam := get_viewport().get_camera_3d()
	var star := estrella if estrella != null else get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	var planeta: Node3D = _nave._busca_planeta() if _nave.has_method("_busca_planeta") else null
	var obj_f := 0.0
	var obj_d := 0.0
	var al_sol_v := Vector3.ZERO
	if cam != null and star != null and planeta != null and bool(_nave.get("is_in_atmosphere")):
		var al_sol := star.global_transform.basis.z.normalized()
		al_sol_v = al_sol
		var arriba := (cam.global_position - planeta.global_position).normalized()
		var alto := al_sol.dot(arriba)
		var punto := cam.global_position + al_sol * 5000.0
		if alto > -0.05 and not cam.is_position_behind(punto):
			var sp := cam.unproject_position(punto)
			var tam := get_viewport().get_visible_rect().size
			var uv := sp / tam
			# En pantalla o algo fuera: los rayos de un sol que acaba de salir
			# por el borde se siguen viendo.
			var fuera := maxf(maxf(-uv.x, uv.x - 1.0), maxf(-uv.y, uv.y - 1.0))
			var en_pantalla := 1.0 - smoothstep(0.0, 0.35, fuera)
			_mat.set_shader_parameter("sol_uv", uv)
			obj_f = en_pantalla * smoothstep(-0.05, 0.15, alto)
			# El destello del cristal, mirando casi de frente al sol y sentado.
			var de_frente := (-cam.global_basis.z).dot(al_sol)
			if bool(_nave.get("_en_cabina")):
				obj_d = smoothstep(0.80, 0.98, de_frente) * smoothstep(-0.05, 0.2, alto)
	fuerza = move_toward(fuerza, obj_f, delta * 2.0)
	destello = move_toward(destello, obj_d, delta * 2.5)
	var cristal = _nave.get("salpicadura")
	var en_cristal: bool = cristal != null and cristal.has_method("tiene_cristal") and cristal.tiene_cristal()
	if cristal != null and cristal.has_method("set_destello"):
		cristal.set_destello(destello if en_cristal else 0.0, al_sol_v)
	var d_pantalla := 0.0 if en_cristal else destello
	_rect.visible = fuerza > 0.01 or d_pantalla > 0.01
	_mat.set_shader_parameter("fuerza", fuerza)
	_mat.set_shader_parameter("destello", d_pantalla)
