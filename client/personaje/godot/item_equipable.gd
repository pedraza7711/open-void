class_name ItemEquipable
extends Resource
## Una prenda equipable. Los recursos .tres de godot/items/ se generan automáticamente
## desde Blender (generar_personaje.py) a partir de los metadatos de cada prenda.

## Identificador de la prenda (p. ej. "Chaqueta_Corta").
@export var id: String = ""
## Cuerpo para el que está ajustada: "Masculino" o "Femenino".
@export var cuerpo: String = "Masculino"
## Hueco que ocupa. Equipar otra prenda del mismo slot sustituye a esta.
@export var slot: String = ""
## Nombre del nodo MeshInstance3D dentro de Personaje_<Cuerpo>.glb.
@export var nodo_malla: String = ""
## GLB con la prenda suelta (mismo esqueleto), por si no está en el GLB completo.
@export_file("*.glb") var escena_suelta: String = ""
## Zonas del cuerpo que se ocultan al llevarla (evita que la piel atraviese la ropa).
@export var oculta_partes: PackedStringArray = []
## "reemplazo" (sustituye una zona del cuerpo) o "superpuesta" (capa encima).
@export var capa: String = "reemplazo"
## Otras prendas (slots) que se esconden mientras se lleva esta: p. ej. un casco cerrado oculta
## "Pelo", "Cejas" y "Vello_Facial". No se desequipan: vuelven a verse al quitarla.
@export var oculta_slots: PackedStringArray = []
## Conjunto al que pertenece (vacío si es suelta).
@export var conjunto: String = ""
