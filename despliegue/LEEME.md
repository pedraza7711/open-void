# Servidor en un VPS detrás de Cloudflare

Así queda montado:

```
jugador ──wss://juego.tudominio.com──► Cloudflare ──túnel de salida──► cloudflared ─► 127.0.0.1:8080 (node server.js)
                                      (anti-DDoS)                     └──── VPS en São Paulo, sin puertos abiertos ─────┘
```

Nadie ve la IP de la máquina, y aunque la averiguara no hay ningún puerto del juego abierto. Lo único que se paga es el dominio, unos 10 €/año.

---

## Ahora mismo: detrás de Cloudflare (desde el 06/11/2026)
- Dominio `openvoid.download` (comprado en Cloudflare Registrar). Túnel `naves` → `juego.openvoid.download` → `http://localhost:8080`.
- Los jugadores entran por `servidor="https://juego.openvoid.download"` (ya va en `build/OpenVoid.zip`). Todo viaja cifrado (`https`/`wss`).
- En el VPS, cloudflared corre como servicio (`systemctl status cloudflared`). El juego escucha solo en 127.0.0.1:8080 y `ufw` solo deja pasar el SSH.
- La entrada directa por la IP (23/10 a 06/11) está retirada. El drop-in viejo está guardado en `/opt/naves/copias/directo.conf.retirado`, y el zip con la IP en `build/OpenVoid_ip_directa_2026-10-31.zip`.
- **Las descargas de la beta (.pck) salen de Cloudflare R2**, no del túnel: cubo `openvoid-descargas` con el dominio `descargas.openvoid.download`. El manifest lo sigue sirviendo el VPS, pero sus `url` apuntan a R2. Las llaves de R2 están en `C:\Users\pedra\.ssh\r2_openvoid.json`, fuera del proyecto. `subir_servidor.ps1 -Actualizaciones` las detecta, sube a R2 con `r2\subir_r2.js --limpiar` (que borra del cubo lo que ya no se usa) y al VPS solo manda el manifest y la huella. A mano: `node despliegue\r2\subir_r2.js` y luego subir el manifest por scp.
- La IP del VPS ya la conocían los testers; el 06/11 se decidió mantenerla (ver `maquina.txt`, que no se publica).

## 1. Dominio en Cloudflare
1. Crea una cuenta gratis en Cloudflare y añade tu dominio. Lo puedes comprar en el propio Cloudflare (Registrar) o en cualquier otro registrador.
2. Si lo compraste fuera, cambia los DNS del dominio a los dos que te da Cloudflare y espera a que lo dé por **Activo**.

## 2. La máquina: LightNode en São Paulo (contratada el 23/10/2026)
- 2 vCPU compartidas, 4 GB de RAM, 50 GB de disco, Ubuntu 24.04. IP en `maquina.txt` (no se publica), usuario `root`.
- La clave SSH está en `C:\Users\pedra\.ssh\lightnode`; la pública se pegó en LightNode. `despliegue\maquina.txt` y `despliegue\llave.txt` ya la apuntan, así que los comandos de abajo no necesitan `-Maquina` ni `-Llave`.
- Ya instalado: Node 24, el usuario `naves` (sin privilegios; es quien corre el juego), el servicio `naves`, cloudflared y el cortafuegos `ufw` (solo deja pasar el SSH).
- Medido sin jugadores: unos 370 MB de RAM y el 65–70 % de un núcleo, que es lo que gasta la simulación de los sistemas cargados.
- Oracle Always Free se descartó: no tenía máquinas libres en São Paulo, y pasar a Pay As You Go retenía 100 $ en la tarjeta. `instalar_servidor.sh` sirve igual para Oracle o para cualquier Ubuntu.

## 3. El túnel en Cloudflare
1. En el panel de Cloudflare: **Zero Trust → Networks → Tunnels → Create a tunnel → Cloudflared**. Ponle de nombre `naves`.
2. Te enseña un comando con un **token** muy largo (`eyJ...`). Copia solo el token.
3. En **Public Hostname** añade:
   - Subdominio `juego`, tu dominio.
   - *Service*: `HTTP` → `localhost:8080`.

   Los WebSocket ya vienen activados; no hay que tocar nada más.

## 4. Subirlo desde casa (PowerShell, en `E:\naves mmo`)
La primera vez se instala todo y se sube también la partida (`-Datos`) y la beta (`-Actualizaciones`):

```bash
powershell -ExecutionPolicy Bypass -File despliegue\subir_servidor.ps1 -Instalar -Token eyJ... -Datos -Actualizaciones
```

La máquina y la clave salen de `despliegue\maquina.txt` (`root@IP`) y de `despliegue\llave.txt`. El 23/10 ya se hizo `-Instalar -Datos`, sin token y sin la beta. Falta repetir `-Instalar -Token eyJ...` cuando el túnel esté creado, y subir la beta con `-Actualizaciones`.

Después, según lo que cambies:

| Qué cambió | Comando |
|---|---|
| Código del servidor | `subir_servidor.ps1` (no toca la partida de la nube) |
| Nueva beta (`publicar_beta.bat`) | `subir_servidor.ps1 -Actualizaciones` |
| Quieres pisar la partida de la nube con la de casa | `subir_servidor.ps1 -Datos` (antes guarda una copia allí, en `/opt/naves/copias/`) |

> **Ojo con `-Datos`:** desde que la nube está en marcha, **la partida buena es la de la nube**. La de casa se queda vieja. Usa `-Datos` solo para la mudanza inicial o para volver atrás a propósito.

Ver el log en vivo: `ssh -i C:\Users\pedra\.ssh\lightnode root@<IP del VPS> journalctl -u naves -f`

## 5. Los jugadores
- En el `lanzador.cfg` que va junto a `OpenVoid.exe`, pon `servidor="https://juego.tudominio.com"`. El lanzador baja las actualizaciones por https y arranca el juego con `wss://`.
- A los testers antiguos basta con mandarles ese `lanzador.cfg` nuevo.

## 6. Cerrar puertas
- **Router de casa:** quita la redirección del puerto 8080. La IP que conocían los testers deja de servir para nada.
- **VPS:** no abras nada. `ufw` solo deja pasar el 22 (SSH), y el juego escucha únicamente en 127.0.0.1.
- **SSH solo con clave** (desde el 23/10): `/etc/ssh/sshd_config.d/00-solo-clave.conf` desactiva las contraseñas, así que los bots que las prueban no tienen nada que acertar. Guarda una copia de `C:\Users\pedra\.ssh\lightnode`. Si la pierdes, entra por la consola web de LightNode con la contraseña de root.

## 7. Lo que se queda en casa
- **Voz F5 (radio, IA de la nave, torre):** necesita la gráfica de casa. **`iniciar_voz_vps.bat`** arranca F5 si no está en marcha (como hacía `iniciar_servidor.bat`) y se lo presta al VPS por SSH (`ssh -R 8000`), reconectando solo si se corta. Mientras su ventana esté abierta, el servidor del VPS tiene voz; sin ella, la radio suena solo con música.
- **Mando de eventos:** desde el 23/10 también está en el VPS, como servicio `naves-admin` que escucha solo en 127.0.0.1:8090. `subir_servidor.ps1` lo sube siempre junto con el servidor.
  - Para abrir el del VPS (la partida de verdad): **`abrir_admin_vps.bat`**. Trae el mando por SSH a `http://127.0.0.1:8190` y, mientras la ventana siga abierta, presta al VPS la voz F5 (8000) y el llama-server de casa (`LLAMA_PUERTO`, 8080 por defecto) para la IA del mando.
  - `iniciar_admin.bat` (el 8090 de casa) sigue trabajando sobre la partida de tu PC.

## Límites de protección (`server/proteccion.js`)
Se cambian en `/etc/systemd/system/naves.service` con líneas `Environment=...`. Después: `sudo systemctl daemon-reload && sudo systemctl restart naves`.

| Variable | Por defecto | Qué hace |
|---|---|---|
| `NAVES_CONEX_POR_IP` | 6 | conexiones abiertas a la vez desde una IP (una casa con varios jugadores comparte IP) |
| `NAVES_CONEX_NUEVAS_MIN` | 30 | conexiones nuevas por minuto y por IP |
| `NAVES_MSG_POR_S` / `NAVES_MSG_RAFAGA` | 200 / 400 | mensajes por segundo; lo que sobra se tira |
| `NAVES_TIRADOS_PARA_ECHAR` | 2000 | mensajes tirados en 10 s a partir de los cuales se echa al cliente |
| `NAVES_MAX_MENSAJE` | 2 MB | tamaño máximo de un mensaje del cliente |
| `NAVES_LATIDO_S` | 30 | ping a cada cliente; quien no contesta a dos seguidos, fuera |

La IP real del jugador sale de la cabecera `CF-Connecting-IP`, y solo se tiene en cuenta si la conexión llega de la propia máquina (de cloudflared). Las conexiones locales sin esa cabecera, como los bancos de pruebas o tu juego en casa, no tienen límites.

## Copias de la partida (automáticas, desde el 06/11/2026)
- `copias_partida.sh`, en el VPS en `/opt/naves/`, lo lanzan dos temporizadores:
  - `naves-copias.timer`: **cada hora**, todo `data/` menos los `.mp3` (~190 KB).
  - `naves-copias-completa.timer`: **los domingos a las 05:30 UTC**, todo `data/` con las voces (~200 MB).
- **En el VPS:** `/opt/naves/copias/partida/`, con las últimas 48 horarias y 2 completas.
- **Fuera, en R2:** cubo privado `openvoid-copias`. Guarda `hora/` 48 h, `dia/` 60 días (la de las 04 UTC) y `completa/` 35 días. Su llave está en `/etc/naves/r2_copias.conf` (solo root) y solo sirve para ese cubo: no puede tocar las descargas.
- **Hacer una copia ya:** `systemctl start naves-copias` (o `naves-copias-completa`). **Ver las copias:** `ls /opt/naves/copias/partida`, o en el panel de Cloudflare → R2 → openvoid-copias.
- **Restaurar:**
  1. `systemctl stop naves`
  2. `mv /opt/naves/server/data /opt/naves/server/data.mala`
  3. `tar -xzf /opt/naves/copias/partida/<copia>.tgz -C /opt/naves/server`
  4. `chown -R naves:naves /opt/naves/server/data`
  5. `systemctl start naves`

  Si la copia es ligera, antes de arrancar copia también las voces: `cp -rn /opt/naves/server/data.mala/{radio,ia_nave,torre} /opt/naves/server/data/`. Si no, se vuelven a generar.
