base = r"E:\naves mmo\client\scripts" + "\\"


def leer(n):
    return open(base + n, encoding='utf-8', newline='').read().replace('\r\n', '\n')


def guarda(n, s):
    open(base + n, 'w', encoding='utf-8', newline='').write(s)


def mk(s):
    def R(a, b):
        nonlocal_s[0] = nonlocal_s[0]
    return None


class Ed:
    def __init__(self, n):
        self.n = n
        self.s = leer(n)

    def R(self, a, b):
        assert a in self.s, (self.n, a[:80])
        self.s = self.s.replace(a, b, 1)

    def fin(self):
        guarda(self.n, self.s)


# ============================================================ PlanetCity
e = Ed('PlanetCity.gd')
e.R("""		if nave != null and is_instance_valid(nave) and nave.is_landed and not subiendo:
			ciudad_posada = str(nave.landed_city_id)
""", """		if nave != null and is_instance_valid(nave) and nave.is_landed and not subiendo and not nave.guardada:
			ciudad_posada = str(nave.landed_city_id)
""")
e.R("""		if hg.montado():
			hg.actualiza(str(id) == ciudad_posada, delta)""", """		if hg.montado():
			# Si el servidor lleva una fase en esta plataforma (aterrizar, guardar, pedir la nave), esa
			# manda; si no, el modo local de siempre.
			var fase := _fase_del_hangar(str(id), main)
			if not fase.is_empty():
				hg.pon_fase(str(fase["fase"]), (_ahora_servidor_ms() - float(fase["t0"])) / 1000.0)
			else:
				hg.suelta_fase()
			hg.actualiza(str(id) == ciudad_posada, delta)""")
e.R("""# El nodo del hangar de una ciudad, o null. Lo pide""", """# La fase del hangar de una ciudad segun las naves posadas en ella: {fase, t0} o vacio.
func _fase_del_hangar(id: String, main: Node) -> Dictionary:
	if main == null:
		return {}
	for n in main.active_ships.values():
		if n != null and is_instance_valid(n) and n.is_landed and str(n.landed_city_id) == id and n.hangar_fase != "":
			return {"fase": n.hangar_fase, "t0": n.hangar_t0}
	return {}


func _ahora_servidor_ms() -> float:
	var red := get_node_or_null("/root/NetworkManager")
	var desfase: float = float(red.reloj_servidor_ms) if red != null else 0.0
	return Time.get_unix_time_from_system() * 1000.0 + desfase


# El nodo del hangar de una ciudad, o null. Lo pide""")
e.fin()

# ============================================================ ShipController
e = Ed('ShipController.gd')
e.R('''var landed_city_id: String = ""
''', '''var landed_city_id: String = ""
# El hangar: fase de la plataforma para esta nave y cuando empezo (ms del servidor); y si esta GUARDADA en el
# almacen, que es cuando no se dibuja.
var hangar_fase: String = ""
var hangar_t0: float = 0.0
var guardada: bool = false
var _oculta_por_hangar := false
''')
e.R('''	landed_city_id = str(data.get("landedCityId", ""))
''', '''	landed_city_id = str(data.get("landedCityId", ""))
	hangar_fase = str(data.get("hangarFase", ""))
	hangar_t0 = float(data.get("hangarT0", 0.0))
	guardada = bool(data.get("guardada", false))
	if guardada and not _oculta_por_hangar:
		_oculta_por_hangar = true
		visible = false
	elif not guardada and _oculta_por_hangar:
		_oculta_por_hangar = false
		visible = true
''')
e.fin()

# ============================================================ NetworkManager
e = Ed('NetworkManager.gd')
e.R('signal metro_result(info: Dictionary)\n', '''signal metro_result(info: Dictionary)
# El hangar: la respuesta a pedir mi nave, y el aviso de que no se puede aterrizar ahora.
signal hangar_result(info: Dictionary)
signal aterrizaje_denegado(info: Dictionary)
''')
e.R('''	elif msg_type == "s_world_state":
		var ships = data.get("ships", [])''', '''	elif msg_type == "s_hangar_result":
		emit_signal("hangar_result", data)
	elif msg_type == "s_land_denied":
		emit_signal("aterrizaje_denegado", data)
	elif msg_type == "s_world_state":
		if data.has("timestamp"):
			reloj_servidor_ms = float(data["timestamp"]) - Time.get_unix_time_from_system() * 1000.0
		var ships = data.get("ships", [])''')
e.R('func send_metro_estado() -> void:', '''func send_hangar_pedir() -> void:
	send_json({"type": "c_hangar_pedir"})


func send_metro_estado() -> void:''')
e.fin()

# ============================================================ MainManager
e = Ed('MainManager.gd')
e.R('''				elif s_data.get("isLanded", false):
					var donde: String = str(s_data.get("landedCity", ""))''', '''				elif s_data.get("guardada", false):
					hud_label.text = "🅿️ Tu nave está GUARDADA en el hangar | Pídela en el terminal (E) para despegar"
				elif s_data.get("isLanded", false) and str(s_data.get("hangarFase", "")) in ["espera", "baja", "hunde", "vuelve"]:
					hud_label.text = "⬇️ El hangar guarda tu nave..."
				elif s_data.get("isLanded", false):
					var donde: String = str(s_data.get("landedCity", ""))''')
e.R('''			if btn_laser:
				if is_firing:''', '''			if _aviso_ext_t > 0.0 and hud_label:
				hud_label.text = _aviso_ext

			if btn_laser:
				if is_firing:''')
e.R('var city_market: PanelContainer = null\n', '''var city_market: PanelContainer = null
# Un aviso que manda sobre el texto de estado unos segundos (p. ej. plataforma ocupada).
var _aviso_ext := ""
var _aviso_ext_t := 0.0
''')
e.fin()
s = e.s
open(base + 'MainManager.gd', 'w', encoding='utf-8', newline='').write(s)
print('ok')
