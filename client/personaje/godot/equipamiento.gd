class_name Equipamiento
extends Node
## Gestiona las prendas, los tintes y las armas del personaje importado
## (res://personaje/exportados/Personaje_<Cuerpo>.glb).
##
## - Personaje_<Cuerpo>.glb trae lo básico y el conjunto Contrabandista; las demás prendas se
##   cargan la primera vez que se equipan desde su GLB suelto y se reutilizan después.
## - Todas las prendas comparten el mismo Skeleton3D, así que se mueven con cualquier animación.
## - Al equipar una prenda se ocultan las zonas del cuerpo que cubre (Cabeza, Torso, Brazos,
##   Manos, Piernas, Pies): no hay piel atravesando la ropa.
## - Un casco o una capucha pueden esconder otras prendas (pelo, cejas) con oculta_slots.
## - equipar_conjunto() viste un atuendo completo (ConjuntoEquipable).
## - Los tintes cambian los materiales <Prenda>_Primario / _Secundario / _Metal.

signal equipo_cambiado(slot: String)

const ZONAS := ["Cabeza", "Torso", "Brazos", "Manos", "Piernas", "Pies"]
const ARMAS := ["Pistola", "Rifle", "Espada_Energia"]
## Slots que no forman parte de un atuendo (se conservan al cambiar de conjunto).
const SLOTS_BASICOS := ["Interior", "Cejas", "Pelo", "Vello_Facial"]
## Carpeta con los ConjuntoEquipable generados (<Cuerpo>_<Conjunto>.tres).
const CARPETA_CONJUNTOS := "res://personaje/godot/conjuntos"

## Instancia del GLB del personaje.
@export var modelo: Node3D
## "Masculino" o "Femenino" (debe coincidir con el GLB).
@export var cuerpo: String = "Masculino"
## Prendas (ItemEquipable) que se equipan al empezar.
@export var equipo_inicial: Array = []

var esqueleto: Skeleton3D
var equipado: Dictionary = {}          # slot -> {"item": ItemEquipable, "malla": MeshInstance3D}
var arma_actual: String = ""
var _partes: Dictionary = {}           # zona -> MeshInstance3D del cuerpo
var _sueltas: Dictionary = {}          # ruta del GLB suelto -> MeshInstance3D ya cargada


func _ready() -> void:
	esqueleto = _buscar_esqueleto(modelo)
	for zona in ZONAS:
		_partes[zona] = modelo.find_child("Cuerpo_%s_%s" % [cuerpo, zona], true, false)
	# En el GLB completo vienen todas las prendas y armas: empezar con todo oculto
	for malla in _mallas(modelo):
		if malla.name.begins_with(cuerpo + "_"):
			malla.visible = false
	_activar_colores_de_vertice(modelo)
	for item in equipo_inicial:
		equipar(item)
	equipar_arma("")


## Equipa una prenda, sustituyendo la que hubiera en su slot.
func equipar(item: ItemEquipable) -> void:
	if item == null:
		return
	if equipado.has(item.slot):
		desequipar(item.slot)
	var malla := modelo.find_child(item.nodo_malla, true, false) as MeshInstance3D
	if malla == null and item.escena_suelta != "":
		malla = _sueltas.get(item.escena_suelta)
		if malla == null:
			malla = _cargar_suelta(item.escena_suelta)
			_sueltas[item.escena_suelta] = malla
	if malla == null:
		push_warning("Prenda no encontrada: %s" % item.id)
		return
	malla.visible = true
	equipado[item.slot] = {"item": item, "malla": malla}
	_actualizar_cuerpo()
	equipo_cambiado.emit(item.slot)


## Quita la prenda del slot indicado.
func desequipar(slot: String) -> void:
	if not equipado.has(slot):
		return
	equipado[slot]["malla"].visible = false
	equipado.erase(slot)
	_actualizar_cuerpo()
	equipo_cambiado.emit(slot)


## Viste un atuendo completo: quita las prendas del atuendo anterior (no el pelo ni lo básico)
## y equipa las del conjunto.
func equipar_conjunto(conjunto: ConjuntoEquipable) -> void:
	for slot in equipado.keys():
		if slot not in SLOTS_BASICOS:
			desequipar(slot)
	for item in conjunto.items:
		equipar(item)


## Nombres de los conjuntos generados para este cuerpo, ordenados.
func conjuntos_disponibles() -> Array[ConjuntoEquipable]:
	var lista: Array[ConjuntoEquipable] = []
	var dir := DirAccess.open(CARPETA_CONJUNTOS)
	if dir == null:
		return lista
	var archivos := dir.get_files()
	archivos.sort()
	for archivo in archivos:
		archivo = archivo.trim_suffix(".remap")          # proyectos exportados
		if archivo.begins_with(cuerpo + "_") and archivo.ends_with(".tres"):
			var c := load(CARPETA_CONJUNTOS.path_join(archivo)) as ConjuntoEquipable
			if c:
				lista.append(c)
	return lista


## Cambia los colores de la prenda equipada en `slot`. Deja null lo que no quieras cambiar.
func tenir(slot: String, primario = null, secundario = null, metal = null) -> void:
	if not equipado.has(slot):
		return
	var malla: MeshInstance3D = equipado[slot]["malla"]
	var colores := {"_Primario": primario, "_Secundario": secundario, "_Metal": metal}
	for i in malla.get_surface_override_material_count():
		var mat := malla.get_active_material(i) as StandardMaterial3D
		if mat == null:
			continue
		for sufijo in colores:
			if colores[sufijo] != null and mat.resource_name.ends_with(sufijo):
				var copia := mat.duplicate() as StandardMaterial3D
				copia.albedo_color = colores[sufijo]
				malla.set_surface_override_material(i, copia)


## Tono de piel (multiplica el color pintado en los vértices; blanco = original).
func tono_piel(color: Color) -> void:
	for zona in ZONAS:
		var parte: MeshInstance3D = _partes[zona]
		if parte == null:
			continue
		for i in parte.get_surface_override_material_count():
			var mat := parte.get_active_material(i) as StandardMaterial3D
			if mat and mat.resource_name == "Piel":
				var copia := mat.duplicate() as StandardMaterial3D
				copia.albedo_color = color
				parte.set_surface_override_material(i, copia)


## Muestra el arma indicada en la mano derecha ("" = ninguna).
func equipar_arma(nombre: String) -> void:
	arma_actual = nombre
	for arma in ARMAS:
		var nodo := modelo.find_child("%s_Arma_%s" % [cuerpo, arma], true, false) as Node3D
		if nodo:
			nodo.visible = arma == nombre


func _actualizar_cuerpo() -> void:
	var ocultas := {}
	var slots_ocultos := {}
	for slot in equipado:
		var item: ItemEquipable = equipado[slot]["item"]
		for zona in item.oculta_partes:
			ocultas[zona] = true
		for otro in item.oculta_slots:
			slots_ocultos[otro] = true
	for zona in ZONAS:
		if _partes[zona]:
			_partes[zona].visible = not ocultas.has(zona)
	for slot in equipado:
		equipado[slot]["malla"].visible = not slots_ocultos.has(slot)


# Las prendas se quedan cargadas: si no, cada piloto a pie nuevo (cada vez
# que uno se levanta de los mandos) las volvia a leer del disco.
static var _escenas := {}

func _cargar_suelta(ruta: String) -> MeshInstance3D:
	if not _escenas.has(ruta):
		_escenas[ruta] = load(ruta)
	var escena: Node = _escenas[ruta].instantiate()
	var mallas := _mallas(escena)
	if mallas.is_empty():
		escena.queue_free()
		return null
	var malla: MeshInstance3D = mallas[0]
	malla.owner = null
	malla.get_parent().remove_child(malla)
	esqueleto.add_child(malla)
	# La piel (Skin) de la prenda enlaza los huesos por nombre: basta con cambiar el esqueleto
	malla.skeleton = malla.get_path_to(esqueleto)
	_activar_colores_de_vertice(malla)
	escena.queue_free()
	return malla


func _activar_colores_de_vertice(raiz: Node) -> void:
	# Piel y pelo llevan el color (labios, barba, raíces...) en los vértices
	for malla in _mallas(raiz):
		for i in malla.get_surface_override_material_count():
			var mat := malla.get_active_material(i) as StandardMaterial3D
			if mat and (mat.resource_name == "Piel" or mat.resource_name.begins_with("Pelo")):
				mat.vertex_color_use_as_albedo = true


func _mallas(raiz: Node) -> Array[MeshInstance3D]:
	var lista: Array[MeshInstance3D] = []
	if raiz is MeshInstance3D:
		lista.append(raiz)
	for hijo in raiz.get_children():
		lista.append_array(_mallas(hijo))
	return lista


func _buscar_esqueleto(raiz: Node) -> Skeleton3D:
	if raiz is Skeleton3D:
		return raiz
	for hijo in raiz.get_children():
		var s := _buscar_esqueleto(hijo)
		if s:
			return s
	return null
