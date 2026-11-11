# Escribe los .import de las texturas de las maravillas (client/assets/maravillas) ANTES de que Godot
# las importe: comprimidas para la grafica y con mipmaps. Sin esto Godot las trata como imagenes 2D
# sin comprimir (una de 4096 son 64 MB de memoria de video).
#   python tools/maravillas_import.py   y despues   godot --headless --path client --import
import os
import sys

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "client", "assets", "maravillas")

PLANTILLA = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/maravillas/{nombre}"

[params]

compress/mode=2
compress/high_quality={hq}
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=2
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""


def main():
    forzar = "--forzar" in sys.argv
    hechos = 0
    for f in sorted(os.listdir(DIR)):
        if not (f.endswith(".png") or f.endswith(".jpg")):
            continue
        ruta = os.path.join(DIR, f + ".import")
        if os.path.exists(ruta) and not forzar:
            continue
        # La normal, en BC7 (las normales de objeto se estropean en BC1); el color basta con BC1.
        hq = "true" if "_normal" in f else "false"
        with open(ruta, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(PLANTILLA.format(nombre=f, hq=hq))
        hechos += 1
    print("import escritos:", hechos)


main()
