extends SceneTree

# El sembrado cercano (PlanetSurface._h_celda) y los carteles lejanos
# (arboles_impostor.gdshader, h_celda) tienen que dar el MISMO hash por celda:
# si no, en la franja de relevo cada arbol se cambia por otro. Pinta en la GPU
# el hash de 64x64 celdas (con varias caras y sales) y lo compara bit a bit.
#     godot --path client --script tests/hash_celdas.gd   (con ventana)

const Surf = preload("res://scripts/PlanetSurface.gd")
const N := 64


func _initialize() -> void:
	_corre.call_deferred()


func _corre() -> void:
	var fallos := 0
	var total := 0
	for caso in [[0, 37, -30, -40], [3, 11, 500, -700], [5, 89, -900, 880], [2, 71, 0, 0]]:
		var vp := SubViewport.new()
		vp.size = Vector2i(N, N)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var rect := ColorRect.new()
		rect.size = Vector2(N, N)
		var mat := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = """shader_type canvas_item;
uniform int cara_id = 0;
uniform int sal = 0;
uniform ivec2 base = ivec2(0);
uint pcg(uint v) {
	uint s = v * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return (w >> 22u) ^ w;
}
void fragment() {
	ivec2 c = base + ivec2(FRAGCOORD.xy);
	uint h = pcg(uint(c.x + 1048576) ^ pcg(uint(c.y + 1048576) ^ pcg(uint(cara_id) * 977u + 1u * 131u + uint(sal))));
	uint v = h >> 8u;
	COLOR = vec4(float((v >> 16u) & 255u), float((v >> 8u) & 255u), float(v & 255u), 255.0) / 255.0;
}"""
		mat.shader = sh
		mat.set_shader_parameter("cara_id", caso[0])
		mat.set_shader_parameter("sal", caso[1])
		mat.set_shader_parameter("base", Vector2i(caso[2], caso[3]))
		rect.material = mat
		vp.add_child(rect)
		get_root().add_child(vp)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		var datos := img.get_data()
		for y in range(N):
			for x in range(N):
				var o := (y * N + x) * 4
				var gpu := (datos[o] << 16) | (datos[o + 1] << 8) | datos[o + 2]
				var cpu := int(Surf._h_celda(caso[0], caso[2] + x, caso[3] + y, caso[1]) * 16777216.0)
				total += 1
				if gpu != cpu:
					if fallos < 5:
						print("distinto en cara %d celda (%d,%d): gpu %d cpu %d" % [caso[0], caso[2] + x, caso[3] + y, gpu, cpu])
					fallos += 1
		vp.queue_free()
	print("%s  %d de %d celdas con el mismo hash" % ["OK " if fallos == 0 else "MAL", total - fallos, total])
	quit(0 if fallos == 0 else 1)
