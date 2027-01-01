# Zigine — estado 2027-01-02

## Que hay aqui

| Ruta | Que es |
|---|---|
| `work/` | **Arbol mergeado de trabajo**: v0.2 (oficial, con VFS/VMA/OOP partido) + overlay de `src/gen/`, `tools/`, `docs/` de mcp-v0.4.1 + `src/asset/hmf/`. Es donde se compila y se mide. |
| `work/src/asset/hmf/` | Lector HMF1 (humanoides) con color por vértice (COLR v1) y transcodificador KTX2 (vendor basisu/zstd vía `tools/fetch_vendored.sh`). |
| `docs/eng/` | Ledger: `MAP.md`, `LOG/2026-10.md`, `DECISIONS/`, `DEBT.md`, `BIGO.md` |
| `agentes/` | Bitácora del agente `aaa-3d-engineer` (puente al ledger canónico) |
| `assets/normalized/` | glTF normalizados (arreglo de samplers y mimeType) + informe |
| `viewer/` | `glb_preview.c` + binario + renders |
| `tools/` | Aurellia-viewer + `fetch_vendored.sh` (restaura vendor y fixtures binarias) |

## Estado verificado

```
zig 0.17.1  zig build test --summary all  ->  55/55 PASS   (27 engine, 22 gen, 5 HMF, 1 KTX2)
zig 0.17.1  zig build                       ->  3 binarios: zigine_editor, rotating_cube, zigine-gen
zig 0.17.1  zig build bench                 ->  p50/p99 medidos, ver docs/eng/BIGO.md
                                             (fuente src/bench/bigo_bench.zig pendiente de recuperar)
zig 0.17.1  zig build gen -- texture ...    ->  PNG generado, CRC verificado
zig 0.17.1  zig build gen -- terrain ...    ->  GLB generado, estructura válida
```

## Arbol de merge (ADR-002)

Los dos zips son **complementarios, ninguno completo**:

- `zigine-v0.2` = engine oficial. Trae VFS (PhysicsFS), VMA, OOP partido en
  `core/{nullable,sealed,extend,class}.zig`, drivers C++ de Vulkan/SDL, y binarios
  precompilados. **Falta** `src/gen/`.
- `mcp-v0.4.1` = variacion del generador. Trae `src/gen/`, `tools/gen_main.zig`, `docs/`.
  **Falta** VFS, VMA y el OOP partido.

`work/` = v0.2 como base + el overlay encima, con `build.zig` reconciliado.

## Consolidacion 2027-01-02

La subida original a este repo fue **parcial**: solo llego `work/src/**` y los
`build.zig*`; quedaron fuera `work/cpp/`, `work/src/gen/`, `work/examples/`,
`work/shaders/`, `work/tests/`, `work/tools/`, `work/docs/`, `agentes/`,
`assets/`, `tools/` y `viewer/`. La copia completa estaba en
`TamilaEditor/engine/zigine`; este arbol la consolida y ademas fusiona el lector
HMF de la rama `feature/hmf-reader` (COLR v1) con el soporte KTX2 de aquella copia.

## Toolchain

Zig **0.17.1** (descargado, sha256 verificado contra ziglang.org). Requiere `apt install`
de `libgl1-mesa-dev libxrandr-dev libxi-dev libxcursor-dev libxinerama-dev libxkbcommon-dev`
y `xvfb` para el viewer. Headers de Vulkan **ausentes**: el driver va por stub.

## Decisiones vigentes

| ADR | De que va |
|---|---|
| ADR-002 | Por que los dos zips hay que fusionarlos |
| ADR-003 | Migracion de `src/gen/` a la API de ficheros de Zig 0.16 |
| ADR-004 | Import de humanoides con skinning, **fuera del core** |
| ADR-005 | Migración a Zig 0.17.0 (2026-10-19) |
| ADR-006 | Migración a Zig 0.17.1, compatibilidad verificada (2026-10-19) |
| ADR-007 | Adopción de la notación Big-O (skill tamila-bigo) |

## Lo que NO esta

- **Ningun `.zmesh` generado todavia**: el formato y la tabla de joints existen y estan
  testeados, pero falta el lector de glTF que llena la estructura.
- tinygltf v2.9.7 esta en `/tmp/gltfdeps/` (fuera del repo). El build publicado **no expone
  datos de accessor**: hay que escribir la capa accessor -> vertice (~150 lineas).
- `work/src/bench/bigo_bench.zig` **no se recupero** de la subida original: las
  mediciones p50/p99 siguen en `docs/eng/BIGO.md`, pero el arnes hay que reescribirlo.
- **Vendor y fixtures binarias no van en el repo** (política: solo fuente):
  `work/src/asset/hmf/vendor/` (basisu + zstd), las fixtures HMF/KTX2 de
  `work/src/asset/hmf/testdata/`, `work/gen_demo/terrain.*` y los renders de
  `viewer/out/` se restauran con `tools/fetch_vendored.sh` (sha256 verificado).
  Alternativa sin red: copiar las mismas rutas desde un clon de `TamilaEditor`.
