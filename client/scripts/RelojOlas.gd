extends Node

# El reloj de las olas para los shaders (global `olas_tiempo`, ver
# planet_biomes.gdshader): OlasMar.reloj(), el mismo con el que flotan la
# nave amarizada y el piloto que nada. Asi el agua que se ve y la que se
# calcula son la misma.

const OLAS := preload("res://scripts/OlasMar.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100


func _process(_delta: float) -> void:
	RenderingServer.global_shader_parameter_set("olas_tiempo", OLAS.reloj())
