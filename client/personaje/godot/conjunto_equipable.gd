class_name ConjuntoEquipable
extends Resource
## Un atuendo completo: lista de prendas que se equipan juntas.
## Los recursos de godot/conjuntos/ se generan automáticamente desde Blender.

@export var nombre: String = ""
@export var cuerpo: String = "Masculino"
@export var items: Array[ItemEquipable] = []
