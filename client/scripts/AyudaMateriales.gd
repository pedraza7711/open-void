extends RefCounted

# ============================================================
#  WIKI DE MATERIALES (la usa AyudaJuego.gd, tema «📚 Wiki de materiales»)
#
#  Una ficha por cosa que se usa para fabricar, o que se confunde con
#  ello: qué es, dónde se busca, cómo se saca, quién lo paga mejor y para
#  qué sirve. El buscador mira el nombre, la categoría, las claves y el
#  texto, sin acentos ni mayúsculas.
#
#  LOS DATOS SALEN DEL SERVIDOR. Si cambia alguno, cámbialo aquí también:
#    precios y ciudades     server/economy.js (ORE_BASE_PRICE, CITY_ROLES)
#    biomas                 server/juego/bucle.js (currentBiome) y yacimientos.js
#    mar y profundidad      server/yacimientos.js (POR_PROFUNDIDAD), mar.js
#    peces                  server/peces.js
#    gas                    server/gas.js
#    asteroides y piratas   server/server.js (SOLAR_SYSTEMS), galaxia.js (MENAS_*)
#    atributos              server/lotes.js (RANGOS)
#    recetas y planos       server/taller.js (PLANOS, MUEBLES)
#    botín                  server/objetos.js (TABLAS_BOTIN)
#
#  Formato del texto: el mismo de AyudaJuego._formatea («campo | valor»
#  hace tabla, «* » viñeta, «##» apartado, {T} tecla). [[Nombre]] enlaza
#  una ficha, un apartado o un tema por su nombre ([[Nombre|texto]] con otro
#  texto); los materiales se enlazan solos la primera vez (AyudaJuego, ENLACES).
# ============================================================

# Las materias primas que el servidor sabe encontrar (server/novato.js, BUSCABLES):
# su ficha lleva «🧭 Buscar el más cercano».
const BUSCABLES := ["Feldespato", "Corindón", "Piroxeno", "Agua Pesada", "Salmuera", "Cristal Abisal",
	"Clatrato de Gas", "Sardina Estelar", "Atún de Plata", "Bacalao Polar", "Calamar Abisal", "Hidrógeno", "Helio-3"]

const CATEGORIAS := ["Guía", "Mineral", "Mar", "Gas", "Pesca", "Caja refinada", "Componente",
	"Pieza de nave", "Consumible", "Mueble", "Plano", "Botín"]

const FICHAS := [
# ------------------------------------------------------------ GUÍA
{"n": "Cómo empezar a fabricar", "c": "Guía", "k": "taller fabricar craftear crafteo empezar almacen casa N K",
"t": """
Todo se fabrica en el [[Taller de fabricación|taller de tu casa]] ({N}, a pie junto a ella). El taller solo coge lo que está [b]en casa[/b], no lo de la bodega de la nave.
* [b]1. Consigue el material[/b]: minando, pescando o sorbiendo gas. Busca abajo cada uno.
* [b]2. Llévalo a casa[/b]: posa la nave cerca, bájate y pulsa {K} para pasar el mineral de la bodega al [b]almacén de casa[/b].
* [b]3. (Opcional) Refínalo[/b] en la refinería de la nave. Las cajas refinadas se guardan en el almacén con {E} y en el taller cuentan como 5 unidades.
* [b]4. Fabrica[/b]: primero [b]componentes[/b] (placa, bobina, inyector, celda, filtro) y con ellos [b]piezas[/b], [b]consumibles[/b] o [b]muebles[/b].
!Cada receta no pide un mineral concreto sino un [b]grupo[/b] (Metal, Conductor, Combustible, Cristal u Orgánico). Busca [[Grupos de material]].
"""},
{"n": "Grupos de material", "c": "Guía", "k": "metal conductor combustible energia cristal organico ranura receta grupo",
"t": """
Las recetas piden un [b]grupo[/b]: vale cualquier material del grupo, y el que elijas decide la calidad.
Metal | [[Feldespato]], [[Corindón]], [[Piroxeno]]
Conductor | [[Corindón]], [[Salmuera]], [[Cristal Abisal]]
Combustible / Energía | [[Agua Pesada]], [[Clatrato de Gas]], [[Hidrógeno]], [[Helio-3]]
Cristal | [[Cristal Abisal]], [[Salmuera]], [[Agua Pesada]]
Orgánico | [[Sardina Estelar]], [[Atún de Plata]], [[Bacalao Polar]], [[Calamar Abisal]]
!Para empezar: [b]Corindón[/b] vale como Metal y como Conductor, y [b]Agua Pesada[/b] como Combustible y como Cristal. Con esos dos ya haces los cinco componentes.
"""},
{"n": "Calidad, lotes y atributos", "c": "Guía", "k": "calidad lote atributos pureza dureza conductividad energia estabilidad sondeo excepcional",
"t": """
Cada unidad de material es de un [b]lote[/b] con nombre propio (lo ves en el almacén y en el taller). Un lote tiene cinco atributos, del 1 al 1000:
Pureza | La calidad general: cuenta en casi todo
Dureza | Cascos, blindaje y placas
Conductividad | Láser, escudo y electrónica
Energía | Motor, combustible y células
Estabilidad | Lo que aguanta una pieza antes de gastarse
* La calidad de lo que fabricas sale de los atributos de lo que le echas. Mejor lote, mejor pieza.
* Un lote dura de 6 a 21 días y se agota; luego sale otro distinto. Cada sistema tiene sus lotes, así que el mismo mineral puede ser mejor en otro sitio.
* El [b]sondeo[/b] con el speeder revela el lote de un yacimiento antes de minarlo. La radio anuncia los lotes [b]excepcionales[/b].
* Al vender, el mineral (suelto o en caja) se paga entre ×0,7 y ×1,3 según su pureza.
"""},
{"n": "Dónde se vende cada cosa", "c": "Guía", "k": "vender precio ciudad refineria astillero puerto avanzada gasera mercado",
"t": """
Cada planeta tiene ciudades con un papel, y cada papel paga [b]×1,7[/b] lo suyo y poco por otras cosas. El papel sale en el mercado al posarte.
Refinería | Feldespato, Corindón, Salmuera, Hidrógeno, Bacalao Polar
Astillero | Piroxeno, Cristal Abisal, Helio-3, Atún de Plata
Avanzada | Agua Pesada, Clatrato de Gas, Sardina Estelar, Calamar Abisal
Puerto | Todo a ×1,15: nunca lo mejor, pero siempre se puede
Refinería de gas | Solo el gas (en los gigantes gaseosos), lo demás muy barato
!Fíjate en las noticias: una [b]escasez[/b] paga muy por encima de lo normal en esa ciudad.
"""},

# ------------------------------------------------------------ MINERALES
{"n": "Feldespato", "c": "Mineral", "k": "metal roca asteroide montaña cumbre basalto comun barato dureza",
"t": """
Qué es | El metal más común y barato. Duro, pero poco puro
Dónde | [b]Montañas[/b]: las cumbres altas de cualquier planeta de roca (bioma «Montañoso»)
Dónde (espacio) | Asteroides de muchos sistemas seguros (seguridad 0,5 o más). No todos tienen rocas minables (el de inicio, no); el cinturón que se ve en el cielo es decorado
Cómo | Posado sobre la montaña ({L}) o con un asteroide fijado: {F1} (láser minero)
Se vende | Refinería ×1,7 (precio base 8). El astillero lo paga poco
Sirve para | Grupo [b]Metal[/b]: placas, bobinas, inyectores y muebles
Atributo fuerte | Dureza
* Con {R} encuentras los yacimientos «Veta Madre», «Filón» o «Cresta de Feldespato»: dan mucho más que picar en cualquier sitio.
* También en las [[Comarcas de roca]] de [b]pedregal[/b] y de [b]coladas de basalto[/b]: allí sale Feldespato a cualquier altura.
* Alrededor de esos yacimientos asoman [b]cristales[/b] de Feldespato que se recogen con el [[Speeder: cristales|speeder]].
* También lo traen las vetas nuevas que anuncia la radio (los piratas no lo llevan).
* Refinado: [[Feldespato refinado]].
"""},
{"n": "Corindón", "c": "Mineral", "k": "metal conductor roca asteroide desierto meseta crater conductividad",
"t": """
Qué es | Metal que además conduce bien. El comodín para empezar
Dónde | [b]Desiertos y mesetas[/b]: la altura media de cualquier planeta de roca (bioma «Desértico»). Es el bioma más extenso
Dónde (espacio) | Asteroides de muchos sistemas, seguros y peligrosos
Cómo | Posado en el desierto o con un asteroide fijado: {F1}
Se vende | Refinería ×1,7 (precio base 14). La avanzada lo paga poco
Sirve para | Grupos [b]Metal[/b] y [b]Conductor[/b]: placas, bobinas, celdas, muebles
Atributo fuerte | Conductividad
* Yacimientos ricos: «Grieta Profunda», «Hondonada» o «Afloramiento de Corindón» ({R} para encontrarlos). Alrededor, cristales para el speeder.
* También en las [[Comarcas de roca]] de [b]dunas rojas[/b], [b]estratos[/b] de los cañones y [b]llanuras de ceniza[/b].
* Refinado: [[Corindón refinado]].
"""},
{"n": "Piroxeno", "c": "Mineral", "k": "metal raro caro volcan lava cuenca asteroide pirata pureza estabilidad",
"t": """
Qué es | El metal raro y el mineral más caro (precio base 35). Bueno en todo
Dónde | [b]Cuencas bajas junto a la lava[/b] (bioma «Volcánico») de cualquier planeta de roca
Dónde (espacio) | Asteroides de los sistemas peligrosos (seguridad menor de 0,5); en los seguros, alguna roca rara
Cómo | Posado en la cuenca o con un asteroide fijado: {F1}
Se vende | Astillero ×1,7
Sirve para | Grupo [b]Metal[/b], el de mejor calidad: piezas que duran más
Atributo fuerte | Pureza, Dureza y Estabilidad altas
* Yacimientos ricos: «Veta Rica», «Chimenea» o «Colada de Piroxeno».
* También en las [[Comarcas de roca]] de los volcánicos: [b]campos de lava[/b] y [b]campos de azufre[/b].
* Lo sueltan muchos piratas al caer. Sus restos se minan con el láser.
* Refinado: [[Piroxeno refinado]].
"""},
{"n": "Agua Pesada", "c": "Mineral", "k": "hielo polo glacial casquete combustible cristal energia asteroide peligroso avanzada",
"t": """
Qué es | Hielo de agua pesada. Combustible y cristal a la vez
Dónde | [b]Los polos[/b] de cualquier planeta de roca (bioma «Glacial»: casquete de hielo, lejos del ecuador)
Dónde (espacio) | Asteroides de muchos sistemas peligrosos (seguridad menor de 0,5)
Cómo | Posado sobre el hielo o con un asteroide fijado: {F1}
Se vende | Avanzada ×1,7 (precio base 22). La refinería la paga poco
Sirve para | Grupos [b]Combustible[/b] y [b]Cristal[/b]: inyectores, celdas, filtros, muebles
Atributo fuerte | Energía
* Yacimientos ricos: «Bolsa de Agua Pesada», «Glaciar Fósil» o «Lente de Hielo Pesado». Alrededor, cristales para el speeder.
* También en las [[Comarcas de roca]] de los helados: [b]hielo azul[/b] y [b]campos de géiseres[/b], aunque no estén en el polo.
* También la sueltan algunos piratas al caer (drones y cruceros).
* Refinada: [[Agua Pesada refinada]].
"""},

{"n": "Comarcas de roca", "c": "Mineral", "k": "comarca bioma salar geiser hielo azul lava azufre basalto pedregal ceniza dunas estratos cristales",
"t": """
Los planetas tienen [b]comarcas[/b]: regiones de unos 20 km con su propio suelo, plantas y aire (taiga, oasis, pantano...). El HUD dice en cuál estás. Las de [b]roca[/b] traen su propio mineral: allí da igual la altura o la latitud.
Salar (áridos) | [[Salmuera]]
Hielo azul, campo de géiseres (helados) | [[Agua Pesada]]
Campo de lava, campo de azufre (volcánicos) | [[Piroxeno]]
Pedregal, coladas de basalto | [[Feldespato]]
Dunas rojas, estratos, llanura de ceniza | [[Corindón]]
Campo de cristales (exóticos) | [[Cristal Abisal]]
* Posado en la comarca, {F1} pica su mineral. Sus yacimientos ricos se buscan con {R} como los demás.
* Las comarcas de plantas (pradera, taiga, oasis, selva luminosa...) no tienen mineral propio: dan el del bioma de roca de debajo.
"""},

# ------------------------------------------------------------ MAR
{"n": "Yacimientos del mar", "c": "Mar", "k": "submarino oceano amarizar profundidad bajio plataforma fosa mar mineria",
"t": """
Tres materiales salen [b]del fondo del mar[/b] (dos de ellos también de alguna [[Comarcas de roca|comarca]] en tierra). No se ven: hay que buscarlos con el escáner.
* [b]Dónde[/b]: planetas con océano de agua (no los volcánicos, que tienen lava). Cada planeta con mar tiene 2 yacimientos submarinos a la vez.
* [b]Cómo encontrarlos[/b]: vuela sobre el mar y pulsa {R}; te dice hacia dónde y a cuántos km. Un pitido doble: ya estás encima.
* [b]Cómo sacarlos[/b]: [b]amariza[/b] encima ({L} sobre el agua: la nave flota) y pulsa {F1}. No hace falta ningún módulo especial.
* El yacimiento ocupa unos 350 m alrededor de su centro. Fuera de ese círculo el mar no da nada.
* Cada uno tiene de 60 a 120 unidades. Al agotarse, sale otro en otro sitio a los pocos minutos.
Poco hondo (bajío) | [[Salmuera]]
Medio (plataforma) | [[Cristal Abisal]]
Muy hondo (fosa) | [[Clatrato de Gas]]
!Mientras estás amarizado, la nave rellena el combustible gratis.
"""},
{"n": "Salmuera", "c": "Mar", "k": "sal litio bajio poco profundo mar submarino conductor cristal refineria",
"t": """
Qué es | Agua muy salada con litio. Conduce y sirve de cristal
Dónde | [b]Fondo del mar poco hondo[/b] (bajíos, cerca de la costa).
Cómo | {R} para localizar el yacimiento («Lente de Salmuera de Litio», «Poza de Salmuera», «Bajío Salino»), amariza encima y {F1}
Se vende | Refinería ×1,7 (precio base 12). El astillero la paga poco
Sirve para | Grupos [b]Conductor[/b] y [b]Cristal[/b]: bobinas, celdas, filtros, muebles
Atributo fuerte | Conductividad
* En tierra: los [b]salares[/b] de los planetas áridos (una [[Comarcas de roca|comarca de roca]]). Posado en el salar, {F1}; con {R}, «Costra de Salmuera», «Salar de Litio» o «Laguna de Salmuera».
* Refinada: [[Sales de litio]].
* Más detalles en [[Yacimientos del mar]].
"""},
{"n": "Cristal Abisal", "c": "Mar", "k": "cristal plataforma mar submarino profundidad media conductor pureza astillero",
"t": """
Qué es | Cristal que crece en el fondo marino. El mejor conductor y el más puro
Dónde | [b]Fondo del mar a media profundidad[/b] (la plataforma, más lejos de la costa que la salmuera)
Cómo | {R} para localizar el yacimiento («Arrecife», «Lecho» o «Pradera de Cristal Abisal»), amariza encima y {F1}
Se vende | Astillero ×1,7 (precio base 24). La avanzada lo paga poco
Sirve para | Grupos [b]Conductor[/b] y [b]Cristal[/b]: las mejores bobinas, celdas y filtros (láser y escudo de calidad)
Atributo fuerte | Pureza y Conductividad, las más altas del juego
* En tierra: los [b]campos de cristales[/b] de los planetas exóticos (una [[Comarcas de roca|comarca de roca]]): «Geoda de Cristal Abisal» o «Campo de Cristales Abisales». De noche brillan en violeta.
* Refinado: [[Cristal Abisal tallado]].
* Más detalles en [[Yacimientos del mar]].
"""},
{"n": "Clatrato de Gas", "c": "Mar", "k": "clatrato fosa abismo mar profundo combustible energia avanzada",
"t": """
Qué es | Hielo que guarda gas dentro. Combustible muy potente
Dónde | [b]Las fosas[/b]: el fondo más hondo del mar, lejos de la costa
Cómo | {R} para localizar el yacimiento («Bolsa de Clatrato», «Fumarola de Clatrato», «Campo de Clatrato de Gas»), amariza encima y {F1}
Se vende | Avanzada ×1,7 (precio base 30). La refinería lo paga poco
Sirve para | Grupo [b]Combustible[/b]: inyectores y celdas de mucha energía (motor, células)
Atributo fuerte | Energía muy alta
* Refinado: [[Clatrato estabilizado]].
"""},

# ------------------------------------------------------------ GAS
{"n": "Hidrógeno", "c": "Gas", "k": "gas gigante gaseoso nubes sifon combustible energia refineria barato",
"t": """
Qué es | Gas ligero de las capas altas de los gigantes gaseosos. Barato
Dónde | [b]Gigantes gaseosos[/b], entre 40 y 700 m por debajo de la capa de nubes. En el mapa galáctico ({F4}) los sistemas con gigante gaseoso llevan un [b]aro de nubes achatado[/b] junto a la estrella
Cómo | Módulo [b]Sifón de gas[/b] (TALLER de la refinería de gas) y bajar [b]despacio[/b] entre las nubes (a menos de 70 m/s). La pantalla GAS te dice la profundidad
Se vende | Refinería ×1,7 (precio base 9) y en la refinería de gas, allí mismo
Sirve para | Grupo [b]Combustible[/b]: inyectores y celdas
Atributo fuerte | Energía
* No se refina: no hay caja de hidrógeno.
* Más detalles en [[Gigantes gaseosos]].
"""},
{"n": "Helio-3", "c": "Gas", "k": "helio gas gigante gaseoso profundo presion sifon casco salto energia astillero",
"t": """
Qué es | El gas valioso del fondo de los gigantes gaseosos. La mejor energía del juego
Dónde | [b]Gigantes gaseosos[/b], desde 700 m por debajo de las nubes hasta el fondo (1600 m)
Cómo | Con el [b]Sifón de gas[/b], bajando despacio. Sale la mitad de rápido que el hidrógeno
Cuidado | Desde 450 m la presión daña el casco. El módulo [b]Casco de presión[/b] te deja bajar 350 m más por nivel
Se vende | Astillero ×1,7 (precio base 32)
Sirve para | Grupo [b]Combustible[/b]: inyectores y celdas de máxima energía. Además, quemado en el salto galáctico te deja saltar el doble de lejos
Atributo fuerte | Energía (700 a 1000)
* No se refina.
"""},

# ------------------------------------------------------------ PESCA
{"n": "Pesca: cómo se pesca", "c": "Pesca", "k": "pescar red arrastre banco peces sonar pairo organico",
"t": """
El pescado es el material [b]Orgánico[/b]: botiquines, parches de traje y muebles de dormitorio, plantas o enfermería.
* Necesitas el módulo [b]Red de arrastre[/b] (TALLER del puerto o de la avanzada).
* Busca un banco: aletas y espuma en el agua, puntos en el radar y la pantalla SONAR, que se abre sola cerca.
* [b]Al arrastre[/b]: pasa por encima a menos de 25 m del agua y entre 15 y 45 m/s.
* [b]Al pairo[/b]: amarizado sobre el banco y casi parado (4 m/s o menos). Más lento.
* La especie depende de [b]lo hondo[/b] que está el mar y de [b]lo cerca del polo[/b].
* El pescado no se refina. Más en [[Mar: pesca, nado y salvamento]].
"""},
{"n": "Sardina Estelar", "c": "Pesca", "k": "pez pescado sardina bajio costa organico barato avanzada",
"t": """
Qué es | Pez pequeño de bancos enormes. El orgánico barato
Dónde | [b]Cerca de la costa[/b], en aguas poco hondas, del ecuador hasta media latitud (no en mares polares)
Cómo | Red de arrastre (ver [[Pesca: cómo se pesca|Pesca]]). Bancos de 60 a 100 peces
Se vende | Avanzada ×1,7 (precio base 6). La refinería la paga poco
Sirve para | Grupo [b]Orgánico[/b]
"""},
{"n": "Atún de Plata", "c": "Pesca", "k": "pez pescado atun templado ecuador organico astillero",
"t": """
Qué es | Pez rápido de mar abierto
Dónde | Aguas [b]de media a bastante hondas[/b], en las zonas cálidas y templadas (lejos de los polos)
Cómo | Red de arrastre. Bancos de 30 a 60
Se vende | Astillero ×1,7 (precio base 16). La avanzada lo paga poco
Sirve para | Grupo [b]Orgánico[/b]
"""},
{"n": "Bacalao Polar", "c": "Pesca", "k": "pez pescado bacalao frio polo organico refineria",
"t": """
Qué es | Pez de aguas frías
Dónde | [b]Mares fríos[/b]: de media latitud hacia los polos, a cualquier profundidad
Cómo | Red de arrastre. Bancos de 30 a 50
Se vende | Refinería ×1,7 (precio base 20). El astillero lo paga poco
Sirve para | Grupo [b]Orgánico[/b], de buena energía
"""},
{"n": "Calamar Abisal", "c": "Pesca", "k": "pez pescado calamar fosa abismo profundo caro organico avanzada",
"t": """
Qué es | El pescado más caro y el mejor orgánico. Escaso y lento
Dónde | [b]Las fosas[/b], lo más hondo del mar, en cualquier latitud
Cómo | Red de arrastre. Bancos pequeños, de 15 a 30
Se vende | Avanzada ×1,7 (precio base 28). La refinería lo paga poco
Sirve para | Grupo [b]Orgánico[/b], el de más pureza: los mejores botiquines
"""},

# ------------------------------------------------------------ CAJAS REFINADAS
{"n": "Refinar: cajas de mineral", "c": "Caja refinada", "k": "refineria refinar caja refinado palanca bodega almacen",
"t": """
La [b]refinería de tu nave[/b] (en la bodega, palanca con {E}) prensa [b]5 unidades[/b] de mineral en una caja metálica.
* Valen más que el mineral suelto y se venden con el botón [b]Vender cajas[/b] del mercado.
* Se guardan en el [b]almacén de casa[/b] ({E} con la caja en brazos) y el taller las acepta: cada caja cuenta como 5 unidades de su lote.
* Se refinan los siete de roca y mar. El [b]gas[/b] y el [b]pescado[/b] no.
* Más en [[Refinería y cajas]].
"""},
{"n": "Feldespato refinado", "c": "Caja refinada", "k": "caja refinada feldespato metal", "t": """
Qué es | Caja de 5 unidades de [[Feldespato]] prensado (96 kg)
Cómo | Refinería de la nave con Feldespato en la bodega
Sirve para | Lo mismo que el Feldespato (Metal), y se vende mejor
"""},
{"n": "Corindón refinado", "c": "Caja refinada", "k": "caja refinada corindon metal conductor", "t": """
Qué es | Caja de 5 unidades de [[Corindón]] (104 kg)
Cómo | Refinería de la nave con Corindón en la bodega
Sirve para | Metal o Conductor, como el Corindón
"""},
{"n": "Piroxeno refinado", "c": "Caja refinada", "k": "caja refinada piroxeno metal", "t": """
Qué es | Caja de 5 unidades de [[Piroxeno]] (118 kg)
Cómo | Refinería de la nave con Piroxeno en la bodega
Sirve para | Metal de alta calidad
"""},
{"n": "Agua Pesada refinada", "c": "Caja refinada", "k": "caja refinada agua pesada combustible cristal", "t": """
Qué es | Caja de 5 unidades de [[Agua Pesada]] (88 kg)
Cómo | Refinería de la nave con Agua Pesada en la bodega
Sirve para | Combustible o Cristal
"""},
{"n": "Sales de litio", "c": "Caja refinada", "k": "caja refinada salmuera litio sales conductor", "t": """
Qué es | Caja de 5 unidades de [[Salmuera]] refinada (84 kg)
Cómo | Refinería de la nave con Salmuera en la bodega
Sirve para | Conductor o Cristal
"""},
{"n": "Cristal Abisal tallado", "c": "Caja refinada", "k": "caja refinada cristal abisal tallado", "t": """
Qué es | Caja de 5 unidades de [[Cristal Abisal]] (110 kg)
Cómo | Refinería de la nave con Cristal Abisal en la bodega
Sirve para | Conductor o Cristal de primera
"""},
{"n": "Clatrato estabilizado", "c": "Caja refinada", "k": "caja refinada clatrato combustible", "t": """
Qué es | Caja de 5 unidades de [[Clatrato de Gas]] (92 kg)
Cómo | Refinería de la nave con Clatrato en la bodega
Sirve para | Combustible
"""},

# ------------------------------------------------------------ COMPONENTES
{"n": "Placa de casco", "c": "Componente", "k": "componente placa casco metal blindaje reparar",
"t": """
Qué es | Plancha metálica. El componente más usado
Receta | 10 de [b]Metal[/b] ([[Feldespato]], [[Corindón]] o [[Piroxeno]])
Plano | Lo sabes desde el principio
Sirve para | Láser, motor, blindaje (3), depósito (2), casco de presión (3), parches de traje y [[Averías y reparaciones a bordo|reparar averías]]
Mide | Dureza y Estabilidad
* También se compra a otros pilotos en el [b]Gremio y mercado[/b] de las ciudades. Los gremios de refinería, astillero y avanzada la encargan.
"""},
{"n": "Bobina conductora", "c": "Componente", "k": "componente bobina conductor laser escudo",
"t": """
Qué es | Bobinado eléctrico
Receta | 10 de [b]Conductor[/b] ([[Corindón]], [[Salmuera]] o [[Cristal Abisal]]) + 5 de [b]Metal[/b]
Plano | Lo sabes desde el principio
Sirve para | Láser de minería (2) y escudo (2)
Mide | Conductividad y Estabilidad
"""},
{"n": "Inyector", "c": "Componente", "k": "componente inyector combustible motor deposito celula",
"t": """
Qué es | Inyector de combustible
Receta | 10 de [b]Combustible[/b] ([[Agua Pesada]], [[Clatrato de Gas|Clatrato]], [[Hidrógeno]] o [[Helio-3]]) + 5 de [b]Metal[/b]
Plano | Lo sabes desde el principio
Sirve para | Motor de crucero (2), depósito y células de combustible
Mide | Energía y Estabilidad
"""},
{"n": "Celda de energía", "c": "Componente", "k": "componente celda energia escudo municion celula",
"t": """
Qué es | Batería
Receta | 10 de [b]Energía[/b] (Agua Pesada, Clatrato, Hidrógeno o Helio-3) + 5 de [b]Conductor[/b]
Plano | Lo sabes desde el principio
Sirve para | Escudo, células de combustible y células de energía (munición)
Mide | Energía y Conductividad
"""},
{"n": "Filtro", "c": "Componente", "k": "componente filtro cristal pureza laser botiquin",
"t": """
Qué es | Filtro de cristal
Receta | 10 de [b]Cristal[/b] ([[Cristal Abisal]], [[Salmuera]] o [[Agua Pesada]])
Plano | Lo sabes desde el principio
Sirve para | Láser de minería, casco de presión y botiquines
Mide | Pureza y Estabilidad
"""},

# ------------------------------------------------------------ PIEZAS
{"n": "Láser de minería (pieza)", "c": "Pieza de nave", "k": "pieza laser mineria fabricar",
"t": """
Receta | 2 [[Bobina conductora|Bobinas]] + 1 [[Placa de casco|Placa]] + 1 [[Filtro]]
Hace | Mina más rápido que el láser de tienda (mejor cuanto más calidad)
Plano | Botín raro (estaciones, bases, pecios) o regalo del gremio. Ver [[Planos]]
"""},
{"n": "Motor de crucero (pieza)", "c": "Pieza de nave", "k": "pieza motor crucero fabricar velocidad",
"t": """
Receta | 2 [[Inyector|Inyectores]] + 1 [[Placa de casco|Placa]]
Hace | Más velocidad de crucero
Plano | Botín raro o regalo del gremio
"""},
{"n": "Blindaje reforzado (pieza)", "c": "Pieza de nave", "k": "pieza blindaje fabricar combate",
"t": """
Receta | 3 [[Placa de casco|Placas]]
Hace | Más blindaje
Plano | Botín raro o regalo del gremio
"""},
{"n": "Escudo ampliado (pieza)", "c": "Pieza de nave", "k": "pieza escudo fabricar combate",
"t": """
Receta | 2 [[Bobina conductora|Bobinas]] + 1 [[Celda de energía|Celda]]
Hace | Más escudo
Plano | Botín raro o regalo del gremio
"""},
{"n": "Depósito ampliado (pieza)", "c": "Pieza de nave", "k": "pieza deposito combustible fabricar saltos",
"t": """
Receta | 2 [[Placa de casco|Placas]] + 1 [[Inyector]]
Hace | Más combustible: más saltos seguidos
Plano | Botín raro o regalo del gremio
"""},
{"n": "Casco de presión (pieza)", "c": "Pieza de nave", "k": "pieza casco presion gaseoso helio fabricar",
"t": """
Receta | 3 [[Placa de casco|Placas]] + 1 [[Filtro]]
Hace | Bajar más hondo en los gigantes gaseosos (a por [[Helio-3]])
Plano | Botín raro o regalo del gremio
"""},
{"n": "Cómo funcionan las piezas", "c": "Pieza de nave", "k": "pieza desgaste aguante reparar montar serie mercado vender npc",
"t": """
* Una pieza fabricada [b]se monta[/b] en la nave y suma a su módulo más que el de tienda (cuanto más calidad, más).
* No confundir con los sistemas de a bordo (reactor, cuadro, motores…), que se rompen con los golpes: mira [[Averías y reparaciones a bordo]].
* [b]Se gasta[/b]: tiene horas de aguante (de su Estabilidad). Por debajo del 25 % rinde menos; a cero se avería. Se repara con un componente, y cada reparación le quita un poco de aguante.
* Un buen prototipo se fija como plano y se fabrican [b]copias en serie[/b] (algo peores).
* Lo que te sobre: véndelo a otros pilotos en el [b]Gremio y mercado[/b] o a la ciudad (paga el 40 %).
"""},

# ------------------------------------------------------------ CONSUMIBLES
{"n": "Células de combustible", "c": "Consumible", "k": "celula combustible repostar mochila consumible",
"t": """
Qué es | Recarga de combustible de la mochila
Receta | 1 [[Celda de energía|Celda]] + 1 [[Inyector]] (salen de 1 a 4 según la calidad)
Plano | Botín raro o gremio
También | En las cajas de botín, los [b]alijos[/b] de la costa y los [b]zulos[/b] enterrados
"""},
{"n": "Células de energía", "c": "Consumible", "k": "celula energia municion arma balas",
"t": """
Qué es | La munición de las armas de mano
Receta | 1 [[Celda de energía|Celda]] (salen de 20 a 60)
Plano | Botín raro o gremio
También | Muy comunes en las cajas de botín de estaciones, bases y pecios
"""},
{"n": "Botiquines", "c": "Consumible", "k": "botiquin curar vida medico organico pescado",
"t": """
Qué es | Cura a pie ({Q} en combate)
Receta | 10 de [b]Orgánico[/b] (pescado) + 1 [[Filtro]] (salen de 1 a 4)
Plano | Lo sabes desde el principio
También | En las cajas de botín
"""},
{"n": "Parches de traje", "c": "Consumible", "k": "parche traje sellado estacion organico",
"t": """
Qué es | Sella el traje en las salas sin aire de las estaciones abandonadas: se gasta uno solo al entrar en el vacío
Receta | 1 [[Placa de casco|Placa]] + 5 de [b]Orgánico[/b] (salen de 1 a 4)
Plano | Botín raro o gremio
También | En las cajas de botín
"""},

# ------------------------------------------------------------ MUEBLES
{"n": "Muebles fabricados", "c": "Mueble", "k": "mueble decoracion casa nave mejora fabricar modelo",
"t": """
Hay un plano por familia de muebles. Al fabricar eliges el [b]modelo[/b], y la cantidad de material depende de su tamaño (de 2 a 40 unidades en total). Colocados dan una [b]mejora[/b]; los de tienda no.
Iluminación | Conductor y Cristal
Tecnología | Conductor y Metal
Droides (casa y nave) | Metal, Conductor y Combustible
Almacenaje · Bodega de nave | Solo Metal
Dormitorio y baño · Camarote | Orgánico y Metal
Salón | Metal y Orgánico
Cocina (casa y nave) | Metal y Cristal
Taller y escritorio · Ocio y gimnasio | Metal y Conductor
Plantas y jardín | Orgánico y Cristal
Adornos · Trofeos · Arte | Metal y Cristal
Puente de mando | Conductor y Metal
Enfermería | Orgánico y Cristal
Ambiente de a bordo | Orgánico, Conductor y Cristal
* Se empieza sabiendo [b]Iluminación[/b]. Los planos de casa salen en las [b]estaciones abandonadas[/b]; los de nave, en las [b]bases del desierto[/b]; en los [b]pecios[/b], de todo.
* Qué mejora da cada familia: [[Casa y decoración]].
"""},

# ------------------------------------------------------------ PLANOS
{"n": "Planos", "c": "Plano", "k": "plano receta aprender desbloquear gremio botin estacion base pecio",
"t": """
Un plano es la receta: sin él no puedes fabricar esa cosa. Sale como objeto en la mochila: úsalo ahí y se aprende para siempre (si ya lo sabes, puedes venderlo).
Desde el principio | Los cinco componentes, Botiquines y Muebles de Iluminación
Piezas y consumibles | Cajas [b]raras[/b] de botín de estaciones abandonadas, bases del desierto y pecios
Muebles de casa | Cajas raras de las [b]estaciones abandonadas[/b]
Muebles de nave | Cajas raras de las [b]bases del desierto[/b]
Pecios | De todo un poco
Gremio | Tu [b]primer encargo[/b] cumplido, o entregar 0,20 por encima de la calidad pedida, regala un plano que no se vende en tiendas
* Las estaciones de nivel alto sacan más cosas por caja.
* Más en [[Estaciones abandonadas]], [[Bases del desierto]] y [[Mar: pesca, nado y salvamento|Mar]] (pecios).
"""},

# ------------------------------------------------------------ BOTÍN
{"n": "Botín que no sirve para fabricar", "c": "Botín", "k": "chatarra placa cable superconductor modulo navegacion nucleo datos reliquia militar vender",
"t": """
Estos objetos de las cajas de botín [b]solo se venden[/b]: desde la mochila o, mejor, al chatarrero de la tienda de los [[Pueblos|pueblos]], que paga más por el botín. El taller no los usa.
Placa de chatarra | Cajas comunes. Vale 35
Cable superconductor | Cajas comunes. Vale 70
Módulo de navegación | Cajas raras. Vale 260
Núcleo de datos | Cajas raras y premio al terminar una estación. Vale 420
Reliquia militar | Cajas raras y los jefes. Vale 900
!No confundas la [b]Placa de chatarra[/b] con la [[Placa de casco]]: la de casco se fabrica en el taller.
"""},

# ------------------------------------------------------------ OTRAS FUENTES
{"n": "Speeder: cristales", "c": "Mineral", "k": "speeder cristales afloramiento parrilla prospeccion sondeo baliza",
"t": """
Alrededor de cada yacimiento [b]de tierra[/b] (de 120 a 750 m del centro) asoman racimos de cristal del mismo mineral.
* Pasa al lado montado en el speeder: se recogen solos en la parrilla (hasta 40 unidades, de 4 a 9 por racimo).
* Al guardar el speeder ({J}) pasan a la bodega de la nave. Vuelven a salir a los 10 minutos.
* El [b]sondeo[/b] (casi parado dentro de la zona) te paga un informe, revela el lote y deja una baliza para volver.
* Los yacimientos del mar no tienen cristales.
"""},
{"n": "Otras formas de conseguir mineral", "c": "Mineral", "k": "pirata restos batalla veta nueva socorro comercio intercambio otro piloto",
"t": """
Piratas | Al caer dejan [b]restos con mineral[/b] que se minan con {F1}. Cada uno suelta el suyo
Vetas nuevas | La radio y las noticias anuncian «veta abundante de…»: asteroides nuevos junto a un planeta
Nave a la deriva | Señal de socorro: una nave con mineral a bordo que se mina como un asteroide
Batallas | Las naves caídas dejan restos con carga que se pueden minar
Otros pilotos | Intercambio directo (/comerciar Nombre): mineral, cajas, objetos y créditos
* Las vetas nuevas, los socorros y las batallas solo dan minerales de roca: Feldespato, Corindón, Agua Pesada y Piroxeno.
"""},
]


# --- Búsqueda ---

const _TILDES := {"á": "a", "é": "e", "í": "i", "ó": "o", "ú": "u", "ü": "u", "ñ": "n"}


static func normaliza(s: String) -> String:
	var r := s.to_lower()
	for k in _TILDES:
		r = r.replace(k, _TILDES[k])
	return r


# Las fichas que contienen TODAS las palabras buscadas (en el nombre, la
# categoría, las claves o el texto). Las que lo tienen en el nombre van antes.
static func busca(consulta: String) -> Array:
	var palabras := normaliza(consulta).split(" ", false)
	if palabras.is_empty():
		return FICHAS.duplicate()
	var en_nombre: Array = []
	var resto: Array = []
	var traducir := Idioma.actual != Idioma.BASE
	for f in FICHAS:
		var nombre := normaliza(str(f["n"]))
		var todo := " ".join([nombre, normaliza(str(f["c"])), normaliza(str(f["k"])), normaliza(str(f["t"]))])
		# En otro idioma se busca tambien en el nombre y el texto traducidos.
		if traducir:
			nombre += " " + normaliza(Idioma.t(str(f["n"])))
			var lineas := PackedStringArray()
			for l in str(f["t"]).split("\n"):
				lineas.append(Idioma.t(l.strip_edges()))
			todo += " " + nombre + " " + normaliza(Idioma.t(str(f["c"]))) + " " + normaliza(" ".join(lineas))
		var vale := true
		for p in palabras:
			if not todo.contains(p):
				vale = false
				break
		if not vale:
			continue
		var por_nombre := true
		for p in palabras:
			if not nombre.contains(p):
				por_nombre = false
				break
		(en_nombre if por_nombre else resto).append(f)
	return en_nombre + resto


# La ficha cuyo nombre es exactamente ese (para los enlaces), o {}.
static func ficha(nombre: String) -> Dictionary:
	var n := normaliza(nombre)
	for f in FICHAS:
		if normaliza(str(f["n"])) == n or normaliza(Idioma.t(str(f["n"]))) == n:
			return f
	return {}
