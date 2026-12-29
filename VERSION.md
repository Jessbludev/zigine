# Zigine — estado 2026-10-19

## Que hay aqui

| Ruta | Que es |
|---|---|
| `work/` | **Arbol mergeado de trabajo**: v0.2 (oficial, con VFS/VMA/OOP partido) + overlay de `src/gen/`, `tools/`, `docs/` de mcp-v0.4.1. Es donde se compila y se mide. |
| `docs/eng/` | Ledger: `MAP.md`, `LOG/2026-10.md`, `DECISIONS/`, `DEBT.md`, `BIGO.md` |
| `agentes/` | Bitácora del agente `aaa-3d-engineer` (puente al ledger canónico) |
| `assets/normalized/` | glTF normalizados (arreglo de samplers y mimeType) + informe |
| `viewer/` | `glb_preview.c` + binario + renders |
| `tools/` | Descompresión de los zips originales, tal cual se recibieron |

## Estado verificado

```
zig 0.17.1  zig build test --summary all  ->  49/49 PASS   (27 engine+seam, 22 gen)
zig 0.17.1  zig build                       ->  3 binarios: zigine_editor, rotating_cube, zigine-gen
zig 0.17.1  zig build bench                 ->  p50/p99 medidos, ver docs/eng/BIGO.md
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
- `examples/gen_demo/` sigue siendo la salida de Python de referencia, no de Zig.
- **Modelos base (humanoides) no incluidos** en este ciclo: la migración a 0.17 se
  hizo para estabilizar la base antes de incorporarlos.
- **Binarios y renders no subidos al repo** (png/jpg/glb/obj): regenerables con
  `zig build gen` y el viewer; el repo lleva solo fuente.
