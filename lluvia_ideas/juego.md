# OPEN VOID — lo que ya funciona en el juego (resumen para la IA)

Open Void es un MMO de naves espaciales y supervivencia/comercio en una galaxia infinita y procedural.
Cliente en Godot 4 (compilación propia en doble precisión), servidor en Node.js con multijugador real
(servidor en la nube, jugadores sobre todo de Argentina). Todo lo procedural sale de una SEMILLA y el
servidor y el cliente calculan lo mismo (paridad), así que el mundo es idéntico para todos sin guardarlo.
Los modelos 3D salen de scripts de Blender (kits de piezas con prefijo propio). Las voces son sintéticas
(F5-TTS local, en español e inglés). El juego está traducido al inglés. Tiene gamepad, teclas
reasignables, modo foto y un modo director para animáticas.
Regla: NADA de nombres, naves, criaturas ni estética de franquicias existentes (Star Wars, etc.).

## 1. Espacio y galaxia
- Galaxia infinita: mapa F4, sistemas generados al vuelo con formas distintas; el cielo (nebulosa, niebla,
  bruma) toma el color de los planetas del sistema.
- Salto hiperespacial "con palanca": se fija rumbo en el mapa, se apunta el morro a la estrella, se coge
  velocidad y la mano del piloto sube la palanca; túnel de hiperespacio en 3D.
- Gigantes gaseosos: refinerías flotantes, sifón de gas en las nubes, Helio-3 como combustible para saltos
  largos (8 años luz).
- Campos de asteroides: cinturón de 15-30 km y nubes de 2,2 km alrededor de cada yacimiento; 16 formas de
  asteroide con cráteres, minables.
- Piratas en el espacio y en el aire (emboscadas a baja altura, guaridas en bases del desierto).

## 2. La nave (Cendal Laborer, carguera) y su vuelo
- Vuelo realista: aerodinámica, viento y rachas, efecto suelo, hielo en el casco, averías que tuercen la nave,
  asistencia de vuelo activable. Ratón estilo simulador (gira más cuanto más lejos del centro). Cámara de
  persecución y cámara ventral de aterrizaje en la pantalla del piloto.
- Cabina con pantallas (MFD), IA de a bordo con voz y humor ácido (muchas variantes por frase), torre de
  control con voz de controladora, radio 24 h con locutor sereno e irónico.
- Sistemas de la nave como grafo de piezas y cables: escáner de averías, reparar a pie, cuadro eléctrico,
  astillero; el taller repara al 80 %; morir deja todo al 60 %.
- Estructura que se oye: crujidos, bataneo, caja de cambios, tren de aterrizaje, motores tocados por lado.
- Torretas dorsal y ventral manejadas por la IA de la nave; modo combate.
- Libreas: pinturas compradas en el astillero, franja pintable y matrícula por nave.
- Hangar multijugador con almacén por piloto.
- Pasajeros (completo): transporte de viajeros entre terminales con robots de orugas.

## 3. Planetas (aterrizables, 70-100 km; lunas 35-50 km)
- Relieve procedural, biomas, nubes volumétricas, cielo físico, agua con oleaje por viento y temporales.
- 23 comarcas por planeta con minerales propios.
- Clima con efecto: tormentas que dejan restos, ventiscas que ciegan el radar, parte meteorológico en la
  radio, temporales que meten prisa a los pueblos.
- Vegetación: 44 especies de árboles/arbustos estilizados; rocas procedurales.
- Maravillas naturales por planeta: arco de roca, geoda, árbol gigante, géiser, volcán.
- Cuevas con bestias.
- Caminos y caravanas: red de pistas por planeta y caravanas con horario determinista.
- Hitos y señales: miles de hitos por planeta (47 tipos), señales de radar, registrar/recoger, cuaderno
  con mapa.

## 4. Asentamientos
- Ciudades con hangares, subte compartido y trastos en las azoteas.
- Pueblos procedurales por bioma: desierto, nieve (bases polares), templado (bosque, costa, ladera),
  exótico (pantano de setas luminosas y palafitos) y puestos flotantes en el mar (islas hexagonales).
  Cada pueblo tiene cantina y tienda visitables con interior procedural.
- Bases del desierto con antiaéreos, guardias e interior colosal.
- Ruinas en tierra (48 piezas), terminales de viajeros.
- Cantina "La Última Vuelta": tele multicámara de las carreras, locutor, máquinas de apuestas y
  tragaperras.

## 5. A pie y vehículos
- Combate a pie con IA, zonas y compensación de latencia.
- Speeder S-03 (moto de la nave, 200 km/h): radar y mapa, prospección (cristales, sondeo, balizas),
  salvamento en tierra (restos, zulos); NPC en speeder de ambiente.
- Carreras de speeders: circuitos por planeta, carreras contra NPC, apuestas.
- Salvamento y "director" de incidentes: sucesos alrededor de pueblos y ruinas que acaban en tierra.
- Mochila accesible en cualquier sitio, planos que se aprenden.

## 6. Fauna (ya existe)
- Yermón: animal de manada del tamaño de un elefante, manadas por el planeta.
- Cavador de dunas: gusano acorazado de 7 m bajo la arena (áridos y cañones, grupos de 2-5), sale en el radar
  del speeder y guarda yacimientos.
- Estelero: ave de 4,6 m que acompaña a las naves en bandada.
- Tolmo: bestia de cueva de 10 m que lanza piedras.
- Las criaturas se hacen con modelo en Blender, rig con IK y animación procedural.

## 7. Economía y sociedad
- Lotes con calidad, taller de fabricación, gremios, mercado entre jugadores, andamiaje.
- Vivienda: casa en terreno allanado y obra pieza a pieza con rejilla de 3 m; muebles con mejoras.
- Ayudas a novatos: guía del primer día, avisos, hitos, protección y canal de ayuda.
- Multijugador "juntos": verse dentro de la nave, viajar de pasajero en la nave de otro.
- Wiki de materiales dentro del juego.
- Ajustes en vivo para administradores (~480 números) y editor admin.

## Descartado (no proponerlo otra vez)
- Cascada como maravilla natural. Textura de roca TrueTERRAIN. La fase 7 de pasajeros.
