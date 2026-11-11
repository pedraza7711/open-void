extends Control

# ============================================================
#  SEGUIMIENTO DE CONTRATOS (HUD)
#
#  Siempre en pantalla mientras haya contratos en curso:
#   - arriba a la izquierda, una linea por contrato con lo que toca ahora:
#     "Recoger 2/6 en Puerto Industrial 04", "En bodega 6/6 → Colonia Vega,
#     Almacén 2", "Entregadas 3/6", y el tiempo que queda;
#   - un MARCADOR en el mundo hacia el puesto al que hay que ir (el origen
#     mientras quedan cajas en su muelle; despues, el destino). Cerca del
#     puesto, marca el muelle o la bahia de entrega. Fuera de pantalla, una
#     flecha en el borde. Tambien lo pinta el radar (puesto_objetivo) y la
#     luz de la bahia de entrega se pone verde;
#   - avisos: la carga suelta que golpea ("¡CRASH!"), correas rotas, cada
#     entrega, y el RECIBO al liquidar.
#
#  Tambien los VIAJEROS (una linea por encargo y destino). Cada linea lleva su
#  puesto ("ruta") para ponerle rumbo desde la pantalla CONTRATOS de la
#  cabina; esa ruta se borra sola al cumplirse el encargo.
#
#  Solo lee NetworkManager: mis_contratos, cajas, viajeros_activos y los puestos.
# ============================================================

const UIStyle := preload("res://scripts/UIStyle.gd")
const PANEL := preload("res://scripts/ContratosPanel.gd")
const PUESTOS := preload("res://scripts/PuestosCarga.gd")

var _lineas: Array = []           # [{texto, color}]
var _objetivo: Dictionary = {}    # {puesto, etapa: "recoger"|"entregar", bahia}
var _aviso := ""
var _aviso_t := 0.0
var _aviso_color := Color.WHITE
var _recibo_capa: PanelContainer = null
var _recibo_t := 0.0
var _t := 0.0
var _bahia_marcada := ""
var lineas_alfa := 1.0
var _ruta_de_encargo := ""       # la ruta marcada, si es a un puesto de un encargo


# Las lineas de los contratos en curso, para la pantalla de la cabina.
func lineas() -> Array:
	return _lineas


func _ready() -> void:
	add_to_group("seguimiento_contrato")
	name = "SeguimientoContrato"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	NetworkManager.mis_contratos_cambiaron.connect(_recalcula)
	NetworkManager.cajas_cambiaron.connect(func(_c): _recalcula())
	NetworkManager.carga_golpe.connect(_al_golpe)
	NetworkManager.contrato_evento.connect(_al_evento)
	NetworkManager.viajeros_cambiaron.connect(_recalcula)


func _process(delta: float) -> void:
	_t += delta
	if _aviso_t > 0.0:
		_aviso_t -= delta
	if _recibo_t > 0.0:
		_recibo_t -= delta
		if _recibo_t <= 0.0 and _recibo_capa != null:
			_recibo_capa.queue_free()
			_recibo_capa = null
	if int(_t * 2.0) != int((_t - delta) * 2.0):
		_recalcula()
	queue_redraw()


func _recalcula() -> void:
	_lineas.clear()
	_objetivo = {}
	for c in NetworkManager.mis_contratos:
		var cid := str(c.get("id", ""))
		var n := int(c.get("nCajas", 0))
		var en_muelle := 0
		var en_bodega := 0
		var entregadas := int(c.get("entregadas", 0))
		for k in NetworkManager.cajas.values():
			if str(k.get("contratoId", "")) != cid:
				continue
			var t := str((k.get("ubicacion", {}) as Dictionary).get("tipo", ""))
			if t == "muelle":
				en_muelle += 1
			elif t == "bodega" or t == "mano":
				en_bodega += 1
		var queda := float(c.get("plazoS", 0)) - float(c.get("usadoS", 0))
		var reloj := PANEL.tiempo(queda) if queda > 0 else "¡FUERA DE PLAZO!"
		var texto: String
		if en_muelle > 0:
			texto = tr("%s · Recoger %d/%d en %s") % [cid, n - en_muelle, n, str(c.get("origenNombre", ""))]
			if _objetivo.is_empty():
				_objetivo = {"puesto": str(c.get("origen", "")), "etapa": "recoger", "bahia": 0}
		else:
			texto = tr("%s · %d/%d a bordo → %s, Almacén %d · entregadas %d/%d") % [cid, en_bodega, n,
				str(c.get("destinoNombre", "")), int(c.get("bahia", 1)), entregadas, n]
			if _objetivo.is_empty():
				_objetivo = {"puesto": str(c.get("destino", "")), "etapa": "entregar", "bahia": int(c.get("bahia", 1))}
		_lineas.append(_con_rumbo({"texto": tr("📦 %s   ⏱ %s") % [texto, reloj],
			"color": UIStyle.COL_RED if queda < 300 else UIStyle.COL_TEXT},
			str(c.get("origen", "")) if en_muelle > 0 else str(c.get("destino", ""))))
	_lineas_viajeros()
	_borra_ruta_cumplida()
	var nuevo := str(_objetivo.get("puesto", ""))
	NetworkManager.puesto_objetivo = nuevo
	# La luz de la bahia de entrega, en verde
	var marca := nuevo + ":" + str(_objetivo.get("bahia", 0)) if _objetivo.get("etapa", "") == "entregar" else ""
	if marca != _bahia_marcada:
		for pc in get_tree().get_nodes_in_group("puestos_carga"):
			if _bahia_marcada != "":
				var viejo := _bahia_marcada.split(":")
				pc.marca_bahia(viejo[0], int(viejo[1]), "espera")
			if marca != "":
				pc.marca_bahia(nuevo, int(_objetivo["bahia"]), "tuya")
		_bahia_marcada = marca


# Los viajeros: una linea por encargo mientras esperan en el anden y, a
# bordo, una por destino (un desvio parte el grupo).
func _lineas_viajeros() -> void:
	for c in NetworkManager.viajeros_activos:
		var cid := str(c.get("id", ""))
		var queda := float(c.get("plazoS", 0)) - float(c.get("usadoS", 0))
		var reloj := PANEL.tiempo(queda) if queda > 0 else "¡FUERA DE PLAZO!"
		var col := UIStyle.COL_RED if queda < 300 else UIStyle.COL_TEXT
		var esperan := 0
		var por_destino := {}
		var orden: Array = []
		for v in c.get("viajeros", []):
			var est := str(v.get("estado", ""))
			if est == "esperando":
				esperan += 1
			elif est == "a_bordo":
				var d := str(v.get("destino", c.get("destino", "")))
				if not por_destino.has(d):
					por_destino[d] = {"n": 0, "nombre": str(v.get("destinoNombre", c.get("destinoNombre", "")))}
					orden.append(d)
				por_destino[d]["n"] += 1
		if esperan > 0:
			_lineas.append(_con_rumbo({"texto": tr("🧳 %s · Embarcar %d en %s   ⏱ %s") % [cid, esperan,
				str(c.get("origenNombre", "")), reloj], "color": col}, str(c.get("origen", ""))))
		# A otro sistema (fase 5): el destino no esta aqui; se dice a donde hay que saltar
		var fuera := ""
		if str(c.get("destinoSistema", "")) != "" and str(c.get("destinoSistema", "")) != NetworkManager.current_system_id:
			fuera = tr(" · ✦ salta a %s") % str(c.get("destinoSistemaNombre", c.get("destinoSistema", "")))
		for d in orden:
			_lineas.append(_con_rumbo({"texto": tr("🧳 %s · %d a bordo → %s%s   ⏱ %s") % [cid, int(por_destino[d]["n"]),
				str(por_destino[d]["nombre"]), fuera, reloj], "color": col}, d))


# La linea con su puesto para ponerle rumbo desde la pantalla de CONTRATOS,
# y la distancia y hacia donde queda si el puesto esta en este sistema.
func _con_rumbo(l: Dictionary, puesto: String) -> Dictionary:
	if puesto == "":
		return l
	l["ruta"] = "p:" + puesto
	var main := get_node_or_null("/root/Main")
	var d: Dictionary = main.destino_por_id(l["ruta"]) if main != null and main.has_method("destino_por_id") else {}
	if not d.is_empty():
		l["dist"] = float(d.get("dist", 0.0))
		l["rumbo_rel"] = float(d.get("rumbo_rel", 0.0))
		var partes := str(l["texto"]).split("   ")
		partes[0] += " · " + _distancia(l["dist"])
		l["texto"] = "   ".join(partes)
	return l


# Una ruta puesta a un puesto de un encargo se borra sola cuando el encargo
# ya no lleva alli (entregado, todos bajaron o se abandono).
func _borra_ruta_cumplida() -> void:
	var main := get_node_or_null("/root/Main")
	if main == null or main.get("ruta_id") == null:
		return
	var vivas := {}
	for l in _lineas:
		if l.has("ruta"):
			vivas[l["ruta"]] = true
	var ruta := str(main.ruta_id)
	if ruta != "" and ruta == _ruta_de_encargo and not vivas.has(ruta):
		main.ruta_id = ""
		main.ruta_pos = Vector3.INF
		main.ruta_nombre = ""
		main.avisa("🧭 Destino alcanzado: ruta borrada")
	_ruta_de_encargo = ruta if vivas.has(ruta) else ""


func _al_golpe(d: Dictionary) -> void:
	var golpes: Array = d.get("golpes", [])
	var rotas: Array = d.get("rotas", [])
	if d.has("explosion"):
		_avisa(tr("💥 ¡La carga peligrosa ha explotado en la bodega! (%s)") % str(d["explosion"]), UIStyle.COL_RED, 5.0)
		return
	if d.has("fuga"):
		_avisa(tr("☢ FUGA en la bodega: saca la caja %s (%d %%) antes de que explote") % [str(d["fuga"].get("id", "")),
			int(d["fuga"].get("estado", 0))], UIStyle.COL_RED, 1.5)
		return
	if d.has("frio"):
		_avisa(tr("❄ Cadena de frío rota: %s a %.1f °C") % [str(d["frio"].get("id", "")), float(d["frio"].get("temp", 0))],
			UIStyle.COL_AMBER, 4.0)
		return
	if not rotas.is_empty():
		_avisa(tr("⚠ ¡CORREA ROTA! La carga se ha soltado (%d)") % rotas.size(), UIStyle.COL_RED, 3.5)
		return
	if golpes.is_empty():
		return
	var peor: Dictionary = golpes[0]
	for g in golpes:
		if float(g.get("daño", 0)) > float(peor.get("daño", 0)):
			peor = g
	var c: Dictionary = NetworkManager.cajas.get(str(peor.get("id", "")), {})
	var que := "Impacto en el casco" if bool(peor.get("impacto", false)) else "Aterrizaje duro" if bool(peor.get("aterrizaje", false)) else ("La carga se cae" if bool(peor.get("caida", false))
		else "¡CRASH! Carga suelta")
	_avisa(tr("⚠ %s: %s a %.1f m/s — %s al %d %%") % [tr(que), str(c.get("nombre", "caja")), float(peor.get("v", 0)),
		str(peor.get("id", "")), int(peor.get("estado", 0))], UIStyle.COL_AMBER, 3.0)


func _al_evento(d: Dictionary) -> void:
	var tipo := str(d.get("tipo", ""))
	if tipo == "entrega":
		_avisa("✔ " + str(d.get("texto", "Entrega")), UIStyle.COL_GREEN, 3.0)
	elif tipo == "aduana":
		_avisa(("🛃 " if bool(d.get("ok", false)) else "🚨 ") + str(d.get("texto", "")),
			UIStyle.COL_GREEN if bool(d.get("ok", false)) else UIStyle.COL_RED, 6.0)
	elif tipo == "nave_retirada":
		_avisa("🚀 " + str(d.get("texto", "")), UIStyle.COL_CYAN, 12.0)
	elif tipo == "escuadron":
		# Un contrato aceptado para el escuadron: cuantas cajas te tocan y donde.
		_avisa("👥 " + str(d.get("texto", "")), UIStyle.COL_CYAN, 10.0)
	elif tipo == "liquidado" or tipo == "fallido" or tipo == "abandonado":
		_muestra_recibo(d.get("recibo", {}), tipo)


func _avisa(t: String, c: Color, s: float) -> void:
	_aviso = t
	_aviso_color = c
	_aviso_t = s


func _muestra_recibo(r: Dictionary, tipo: String) -> void:
	if _recibo_capa != null:
		_recibo_capa.queue_free()
	_recibo_capa = PanelContainer.new()
	_recibo_capa.add_theme_stylebox_override("panel", UIStyle.panel(UIStyle.COL_PANEL_BG_SOLID, UIStyle.COL_BORDER_BRIGHT, 10))
	_recibo_capa.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_recibo_capa.offset_top = 90
	_recibo_capa.offset_left = -260
	_recibo_capa.offset_right = 260
	_recibo_capa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_recibo_capa)
	var m := MarginContainer.new()
	for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(k, 12)
	_recibo_capa.add_child(m)
	var v := VBoxContainer.new()
	m.add_child(v)
	var titulo := Label.new()
	titulo.text = {"liquidado": "✔ CONTRATO CUMPLIDO", "fallido": "✖ CONTRATO FALLIDO",
		"abandonado": "✖ CONTRATO ABANDONADO"}.get(tipo, "CONTRATO") + "  ·  " + str(r.get("contrato", ""))
	titulo.add_theme_font_size_override("font_size", 19)
	titulo.add_theme_color_override("font_color", UIStyle.COL_GREEN if tipo == "liquidado" else UIStyle.COL_RED)
	v.add_child(titulo)
	var sub := Label.new()
	sub.text = tr("%s · %s → %s · %d/%d cajas") % [str(r.get("producto", "")), str(r.get("origen", "")),
		str(r.get("destino", "")), int(r.get("entregadas", 0)), int(r.get("n", 0))]
	sub.add_theme_color_override("font_color", UIStyle.COL_TEXT_DIM)
	v.add_child(sub)
	v.add_child(PANEL.texto_recibo(r, true))
	_recibo_t = 9.0


# ------------------------------------------------------------ dibujo

func _draw() -> void:
	var fuente := ThemeDB.fallback_font
	var y := 150.0
	# Las lineas se ven un rato al cambiar (HudLimpio pone lineas_alfa); el
	# detalle esta siempre en la pantalla de CONTRATOS de la cabina.
	if lineas_alfa > 0.01:
		for l in _lineas:
			draw_string_outline(fuente, Vector2(22, y), str(l["texto"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0, 0, 0, 0.85 * lineas_alfa))
			draw_string(fuente, Vector2(22, y), str(l["texto"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(l["color"], lineas_alfa))
			y += 21.0
	if _aviso_t > 0.0:
		var a := clampf(_aviso_t, 0.0, 1.0)
		var w := fuente.get_string_size(tr(_aviso), HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		var p := Vector2(size.x * 0.5 - w * 0.5, size.y * 0.30)
		draw_string_outline(fuente, p, _aviso, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 6, Color(0, 0, 0, 0.9 * a))
		draw_string(fuente, p, tr(_aviso), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(_aviso_color, a))
	_dibuja_marcador(fuente)


## Adonde hay que ir ahora, en el mundo: {pos, etiqueta}, o {"texto"} si
## el puesto no esta cargado (otro sistema), o vacio si no hay contrato.
## Lo usan el marcador de pantalla y el HUD del cristal (HudCristal.gd).
func destino_actual() -> Dictionary:
	var pid := str(_objetivo.get("puesto", ""))
	if pid == "":
		return {}
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var pos := Vector3.INF
	var fino := Vector3.INF
	var nombre := ""
	for pc in get_tree().get_nodes_in_group("puestos_carga"):
		var datos: Dictionary = (pc._puestos.get(pid, {}) as Dictionary).get("datos", {})
		if datos.is_empty():
			continue
		nombre = str(datos.get("nombre", ""))
		pos = pc.to_global(PUESTOS.origen_de(datos))
		var holder: Node3D = pc.nodo_de(pid)
		if holder != null:
			var m: Dictionary = NetworkManager.modelo_de_puesto(datos)
			var local := Vector3.INF
			if _objetivo.get("etapa", "") == "entregar":
				for b in m.get("bahias", []):
					if int(b.get("n", 0)) == int(_objetivo.get("bahia", 0)):
						var c: Array = b["centro"]
						local = Vector3(float(c[0]), 0.4, float(c[2]))
			else:
				var rs: Array = m.get("ranuras", [])
				if not rs.is_empty():
					var a: Array = rs[0]["pos"]
					var z: Array = rs[rs.size() - 1]["pos"]
					local = Vector3((float(a[0]) + float(z[0])) * 0.5, 0.4, (float(a[2]) + float(z[2])) * 0.5)
			if local != Vector3.INF:
				fino = holder.to_global(local)
		break
	if pos == Vector3.INF:
		return {"texto": "→ " + ("recoger en " if _objetivo.get("etapa", "") == "recoger" else "entregar en ") + pid}
	var d := cam.global_position.distance_to(pos)
	var destino := pos
	var etiqueta := "%s  %s" % [nombre, _distancia(d)]
	if fino != Vector3.INF and d < 400.0:
		destino = fino
		etiqueta = (tr("ALMACÉN %d  ") % int(_objetivo.get("bahia", 0)) if _objetivo.get("etapa", "") == "entregar" else "MUELLE  ") 			+ _distancia(cam.global_position.distance_to(fino))
	return {"pos": destino, "etiqueta": etiqueta, "nombre": nombre}


func _dibuja_marcador(fuente: Font) -> void:
	var dest := destino_actual()
	if dest.is_empty():
		return
	if dest.has("texto"):
		# En otro sistema (o su planeta no esta cargado): solo texto
		draw_string(fuente, Vector2(22, 150 + _lineas.size() * 21 + 6), str(dest["texto"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UIStyle.COL_AMBER)
		return
	# Sentado a los mandos, el destino va en el HUD del cristal, no aqui.
	var hud := get_tree().get_first_node_in_group("hud_cristal")
	if hud != null and hud.activo():
		return
	var cam := get_viewport().get_camera_3d()
	var destino: Vector3 = dest["pos"]
	var etiqueta: String = dest["etiqueta"]
	var col := UIStyle.COL_GREEN
	var detras := cam.global_transform.basis.z.dot(destino - cam.global_position) > 0.0
	var p := cam.unproject_position(destino)
	# (Sin maquetar todavia el control mide 0: el margen no puede dejarlo negativo.)
	var r := Rect2(Vector2(40, 40), (size - Vector2(80, 80)).max(Vector2.ZERO))
	if detras or not r.has_point(p):
		# Flecha en el borde, apuntando hacia el objetivo
		var centro := size * 0.5
		var dir := (p - centro) if not detras else (centro - p)
		if dir.length() < 1.0:
			dir = Vector2(0, -1)
		dir = dir.normalized()
		var k := minf((size.x * 0.5 - 50) / maxf(absf(dir.x), 0.001), (size.y * 0.5 - 50) / maxf(absf(dir.y), 0.001))
		var punta := centro + dir * k
		var perp := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([punta + dir * 14, punta - dir * 6 + perp * 10, punta - dir * 6 - perp * 10]), col)
		draw_string_outline(fuente, punta - dir * 28 + Vector2(-60, 5), etiqueta, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.9))
		draw_string(fuente, punta - dir * 28 + Vector2(-60, 5), tr(etiqueta), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
		return
	var s := 9.0 + 2.0 * sin(_t * 4.0)
	draw_polyline(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0), p + Vector2(0, -s)]), col, 2.5, true)
	draw_string_outline(fuente, p + Vector2(14, 5), etiqueta, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.9))
	draw_string(fuente, p + Vector2(14, 5), tr(etiqueta), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)


func _distancia(d: float) -> String:
	return (tr("%.1f km") % (d / 1000.0)) if d >= 1000.0 else (tr("%d m") % int(d))
