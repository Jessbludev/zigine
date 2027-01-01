#!/usr/bin/env bash
# fetch_vendored.sh — restaura las dependencias vendorizadas y las fixtures
# binarias que NO viajan en el repo (política: solo fuente; ver VERSION.md).
#
# Qué restaura (rutas relativas a la raíz del repo):
#   work/src/asset/hmf/vendor/   basisu transcoder + zstd (necesario para KTX2)
#   work/src/asset/hmf/testdata/ fixtures HMF/KTX2 de los tests del lector
#   work/gen_demo/terrain.*      assets generados del demo (regenerables: zig build gen)
#   viewer/out/*.png             renders de verificación del viewer
#
# Fuente: Jessbludev/TamilaEditor @ ccddeb1 (engine/zigine), mismas rutas y
# mismos bytes; cada archivo se verifica con sha256 antes de escribirse.
# Si prefieres no depender de la red: copia las mismas rutas desde un clon de
# TamilaEditor/engine/zigine.
#
# Uso (desde la raíz del repo):  tools/fetch_vendored.sh
set -euo pipefail

REF="ccddeb1f305bf8800644758c5e5534016638cec4"
BASE="https://raw.githubusercontent.com/Jessbludev/TamilaEditor/${REF}/engine/zigine"
# Hair.hmf solo existe en la rama feature/hmf-reader del repo zigine.
ALT_BASE="https://raw.githubusercontent.com/Jessbludev/zigine/bbdd4de82fb8b5a048339706ce13c16fe7e67f87bcc881def0290bb184f0ead0"

MANIFEST='
c75c4722573d3ec74dd8be36a687e8612315cf6f92a9b2003800389bf9c9ef62  viewer/out/Ariana_model.png
960b9695f72718ff4db1f03015a54644ec851b7ba862c424e6d50eb5868a2286  viewer/out/Leticia_model.png
76083731063bd3757a782e3f6dceaf102a30112c5dff93821e4fc07a5f42b0c7  viewer/out/chica_normalizada.png
cebdca91fd0df40e5bf11bb19c5db74ea91521e4de2f4f9b5173549cb3e0b0af  work/gen_demo/terrain.glb
edb5bcd86e34478ab3873c2a67763a0cef4e36c1af04690b286d40dea58f2a76  work/gen_demo/terrain.obj
1af9a3e46437558da1d8d54a7202a1473147207747ec619f2e7c106d11b9f009  work/src/asset/hmf/testdata/CesiumMan.hmf
8cb15a6a708e785c8f8ad1a6ff512ca8fd5ba5d877ba3557831209817b730ee6  work/src/asset/hmf/testdata/Hair.hmf
9a0c8184f0019a46d7b1d5f8c69678dad16920fdd887651f3ab0b47a300a2185  work/src/asset/hmf/testdata/LICENSE.txt
2db9a033d1863eb27f8e108f89859cadf2d902e1c2420471947ba221ffcad6f3  work/src/asset/hmf/testdata/RiggedFigure.hmf
b3673dc7728187fe9c83cb2da70eec88bb8d3a51b123a68ae0801779ee2189f1  work/src/asset/hmf/testdata/etc1s.ktx2
3dd722309401a63d2092c643003f3babbd6abd75626f9976db0ec8b78cfcb1d8  work/src/asset/hmf/testdata/uastc.ktx2
c71d239df91726fc519c6eb72d318ec65820627232b2f796219e87dcf35d0ab4  work/src/asset/hmf/vendor/basisu/LICENSE
f747782810775f3bc171c05d8399db86a3b232b3214d35bd7d9ad95b4a04a4db  work/src/asset/hmf/vendor/basisu/transcoder/basisu.h
163f459ca0712b0e7da4a4af95e9f11028417ab2d7507c7f2545c02595b3a7e6  work/src/asset/hmf/vendor/basisu/transcoder/basisu_astc_hdr_core.h
203c3335bc8a3136a726d6b246ab68413765628a765af005a5d822d72d231211  work/src/asset/hmf/vendor/basisu/transcoder/basisu_astc_helpers.h
98b04ad2594ba0f80ed86b9c54df6d06790df7c062b14cfb788eb2dd46ef37b3  work/src/asset/hmf/vendor/basisu/transcoder/basisu_containers.h
d37042f3ac8b9d5f25c9f09d444e79415d5970b85cb136bc3ba15f4c1be61f7d  work/src/asset/hmf/vendor/basisu/transcoder/basisu_containers_impl.h
6c5511c25fde9ebb1bd12e7f803d353b7d8e25481a542a88c4447719ef91cc1a  work/src/asset/hmf/vendor/basisu/transcoder/basisu_file_headers.h
edfcdf6733a4a80e03d78e13431be57ba9f465458c35b66e735deafdfe9e897b  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder.cpp
23eae10fd5c10d77f59b38530ac4dc473b63883fc73f0ac21c6ccec1d2e4b4cb  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder.h
4baaac7752526e74ee1875d512182762422edb77ee9572b9e44eadfe17a4183b  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder_internal.h
7dd41c648d3ed8e7d511eb4af865669c4dd50b8ecead62a68fca471138c46e1a  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder_tables_astc.inc
f41acb498be64349c48600e965664f4bec1161781169e3ec3411827c490ef4f8  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder_tables_astc_0_255.inc
4a510a20bffc3738d85d41e44633d44145931aa5734affb390c7836ec8b5dabb  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder_tables_atc_55.inc
94714b54f0c13c2f3ba5481fbfb40b974892048d59ab68419b369222f0a68075  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder_tables_atc_56.inc
4d713b839594f429d95f329d60f8ad495e932619111b5dfddffb688e3634b495  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder_tables_bc7_m5_alpha.inc
e6f63d3ebce0ac84d801ec54614b6a4eeda3be3e994f3abbfc732377cfe5a531  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder_tables_bc7_m5_color.inc
500e640b5e6858fd10194eb4845670eb36d3ef9dc117a017632c1104ba3eb9d5  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder_tables_dxt1_5.inc
3d203465f9097845eddb821943d312bf8cffb04d8f5ce09c18d4c6df40519ed3  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder_tables_dxt1_6.inc
780711642098a91239ee37b3f9110469ee1c7da8dd9e440a43c7ba70f992ff9d  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder_tables_pvrtc2_45.inc
250d389235c0213757266441f72aee37cbe138a3c2a3f58b590ed53d6fb746fa  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder_tables_pvrtc2_alpha_33.inc
9f8fa061e1f6e9ae1169b091b6040271a1baf1f426557e3635d73cc408ead81d  work/src/asset/hmf/vendor/basisu/transcoder/basisu_transcoder_uastc.h
2c1a7fa704df8f3a606f6fc010b8b5aaebf403f3aeec339a12048f1ba7331a0b  work/src/asset/hmf/vendor/basisu/zstd/LICENSE
a36537f79fa242b3237ed63a57c2edc142c79380dc5bbccd22dab64cbc0b5d5e  work/src/asset/hmf/vendor/basisu/zstd/zstd.h
6cf99d3c45daa17f1741e48305f97d365e2b7b56683b05f0d978684b39944645  work/src/asset/hmf/vendor/basisu/zstd/zstddeclib.c
'

ok=0; skipped=0; failed=0
while read -r sha path; do
  [ -z "$sha" ] && continue
  if [ -f "$path" ] && [ "$(sha256sum "$path" | cut -d' ' -f1)" = "$sha" ]; then
    skipped=$((skipped + 1)); continue
  fi
  mkdir -p "$(dirname "$path")"
  tmp="$(mktemp)"
  url="${BASE}/${path}"
  # Excepción: fixtures que viven en la rama hmf del repo zigine.
  case "$path" in
    work/src/asset/hmf/testdata/Hair.hmf) url="${ALT_BASE}/${path}" ;;
  esac
  if curl -fsSL --retry 3 -o "$tmp" "$url" \
     && [ "$(sha256sum "$tmp" | cut -d' ' -f1)" = "$sha" ]; then
    mv "$tmp" "$path"; ok=$((ok + 1))
  else
    rm -f "$tmp"; failed=$((failed + 1)); echo "FAIL: $path" >&2
  fi
done <<< "$MANIFEST"

echo "fetch_vendored: $ok descargados, $skipped ya presentes, $failed fallos"
[ "$failed" -eq 0 ]
