extends RefCounted

# ============================================================
#  POSE SENTADA: lo comun a todo el que va sentado
#
#  Las piezas de la pose del piloto (PilotoSentado.gd) que valen para
#  cualquier cuerpo sentado: los viajeros en sus asientos de pasaje
#  (ViajeroSentado.gd) las usan igual. Todo en ejes del esqueleto (poses
#  globales de hueso), sin estado: cada uno se cachea sus indices.
#
#    - dos_huesos: cinematica inversa analitica de brazo o pierna;
#    - agarra: orienta la mano (dedos y canto del indice) y cierra los dedos;
#    - cierra / mezcla / marco: los ayudantes de lo anterior.
#
#  DE DONDE SALE LA POSE: la toma "Sentarse" (captura CMU 143_18)
#  congelada en POSE_FIJA, con la cadera de la toma en CADERA_TOMA; el
#  respaldo echado RECLINA grados. Ver la cabecera de PilotoSentado.
# ============================================================

# La cadera de la toma, medida (tests/_mide_sentado.gd), en ejes del
# personaje y metros de modelo.
const CADERA_TOMA := Vector3(0.0, 0.579, 0.012)
# El fotograma de "Sentarse" en que se congela (s).
const POSE_FIJA := 0.25
const DEDOS_LISTA := ["Index", "Middle", "Ring", "Little"]


## La toma "Sentarse" quieta en su fotograma (el bucle es un actor
## meciendose). Hay que repetirlo si el avatar cambia de cuerpo.
static func congela(animador: AnimationPlayer) -> void:
	if animador and animador.active and animador.has_animation("Sentarse"):
		animador.play("Sentarse")
		animador.seek(POSE_FIJA, true)
		animador.active = false


## Dos huesos (a -> b -> c): lleva c a `t` doblando b hacia `polo`. Solo
## gira (la torsion de la animacion se queda).
static func dos_huesos(esq: Skeleton3D, a: int, b: int, c: int, t: Vector3, polo: Vector3) -> void:
	if a < 0 or b < 0 or c < 0:
		return
	var pa := esq.get_bone_global_pose(a).origin
	var pb := esq.get_bone_global_pose(b).origin
	var pc := esq.get_bone_global_pose(c).origin
	var l1 := pa.distance_to(pb)
	var l2 := pb.distance_to(pc)
	var v := t - pa
	if v.length() < 1e-5:
		return
	var d := clampf(v.length(), absf(l1 - l2) + 1e-3, l1 + l2 - 1e-3)
	var dir := v.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var p := polo - dir * dir.dot(polo)
	if p.length() < 1e-5:
		p = (pb - pa) - dir * dir.dot(pb - pa)
	p = p.normalized()
	var medio := pa + dir * (l1 * cos_a) + p * (l1 * sqrt(1.0 - cos_a * cos_a))

	var ga := esq.get_bone_global_pose(a)
	ga.basis = Basis(Quaternion((pb - pa).normalized(), (medio - pa).normalized())) * ga.basis
	esq.set_bone_global_pose(a, ga)
	var gb := esq.get_bone_global_pose(b)
	var pc2 := esq.get_bone_global_pose(c).origin
	var fin := pa + dir * d
	gb.basis = Basis(Quaternion((pc2 - gb.origin).normalized(), (fin - gb.origin).normalized())) * gb.basis
	esq.set_bone_global_pose(b, gb)


## Orienta la mano `pre` ("Left"/"Right") con los dedos hacia `dir` y el
## canto del indice hacia `canto`, y cierra los dedos (grados por falange:
## proximal, intermedia, distal). Con las listas vacias solo la orienta
## (los cierres se acumulan: no se pueden dar dos veces).
static func agarra(esq: Skeleton3D, pre: String, dir: Vector3, canto: Vector3,
		dedos: Array, cierre_indice: Array, pulgar: Array) -> void:
	var mano := esq.find_bone(pre + "Hand")
	var medio := esq.find_bone(pre + "MiddleProximal")
	var indice := esq.find_bone(pre + "IndexProximal")
	var menique := esq.find_bone(pre + "LittleProximal")
	if mano < 0 or medio < 0 or indice < 0 or menique < 0:
		return
	var gm := esq.get_bone_global_pose(mano)
	var ahora := marco(esq.get_bone_global_pose(medio).origin - gm.origin,
		esq.get_bone_global_pose(indice).origin - esq.get_bone_global_pose(menique).origin)
	var quiero := marco(dir, canto)
	gm.basis = (quiero * ahora.inverse()) * gm.basis
	esq.set_bone_global_pose(mano, gm)
	if dedos.is_empty():
		return
	for dedo in DEDOS_LISTA:
		cierra(esq, [pre + dedo + "Proximal", pre + dedo + "Intermediate", pre + dedo + "Distal"],
			cierre_indice if dedo == "Index" else dedos)
	cierra(esq, [pre + "ThumbMetacarpal", pre + "ThumbProximal", pre + "ThumbDistal"], pulgar)


## Cada falange se dobla sobre SU eje X local, que en este esqueleto es la
## linea de los nudillos (medido: X . canto = +-0,93..1,00 en las dos manos)
## y gira hacia la palma con angulo negativo. No vale un eje calculado
## contra la palma: al cerrarse, la distal pasa de largo la perpendicular,
## el eje cambia de sentido y el dedo se tuerce de lado.
static func cierra(esq: Skeleton3D, huesos: Array, grados: Array) -> void:
	for i in huesos.size():
		var h := esq.find_bone(huesos[i])
		if h < 0:
			continue
		esq.set_bone_pose_rotation(h, esq.get_bone_pose_rotation(h)
			* Quaternion(Vector3.RIGHT, deg_to_rad(-grados[i])))


static func mezcla(de: Array, a: Array, w: float) -> Array:
	var r := []
	for i in de.size():
		r.append(lerpf(de[i], a[i], w))
	return r


## Base ortonormal a partir de una direccion principal y una secundaria.
static func marco(principal: Vector3, secundaria: Vector3) -> Basis:
	var y := principal.normalized()
	var x := secundaria - y * y.dot(secundaria)
	x = x.normalized()
	return Basis(x, y, x.cross(y))


## Gira los huesos de la columna (un tercio cada uno) con `q`, en ejes del esqueleto.
static func reparte_columna(esq: Skeleton3D, q: Quaternion) -> void:
	var tercio := Quaternion.IDENTITY.slerp(q, 1.0 / 3.0)
	for nombre in ["Spine", "Chest", "UpperChest"]:
		var h := esq.find_bone(nombre)
		if h >= 0:
			var g := esq.get_bone_global_pose(h)
			g.basis = Basis(tercio) * g.basis
			esq.set_bone_global_pose(h, g)
