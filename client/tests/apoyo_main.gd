extends Node

# El minimo que ShipController le pide a /root/Main para el radar.
# Montar el MainManager entero -que construye interfaz, se conecta y
# arranca sonido- para dos comprobaciones de geometria seria pagar de
# mas, y ademas ataria el banco a que hubiera un servidor levantado.
var active_ships: Dictionary = {}
