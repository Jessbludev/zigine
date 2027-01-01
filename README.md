# Zigine

Motor de juego minimalista orientado a optimización: **Zig 0.17.1** para el core,
**C++** para drivers (Vulkan/SDL3/VFS/VMA) y utilidades de assets. OOP estilo
Java (class/interface/extends/override) + seguridad de tipos estilo Kotlin
(Nullable, Sealed + `when()` exhaustivo, extension functions) sobre la
metaprogramación comptime de Zig.

## Estructura

| Ruta | Qué es |
|---|---|
| `work/` | **Árbol de compilación** (build.zig, src/, cpp/, shaders/, tests/, tools/) |
| `work/src/asset/hmf/` | Lector **HMF1** (humanoides) con color por vértice (COLR v1) + transcodificador **KTX2** |
| `docs/eng/` | Ledger de ingeniería: `MAP.md`, `LOG/`, `DECISIONS/` (ADR), `DEBT.md`, `BIGO.md` |
| `.agent/` | Skills del agente: `aaa-3d-engineer` + `tamila-bigo` (notación Big-O) |
| `agentes/` | Bitácora del agente (puente al ledger canónico) |
| `assets/` | glTF normalizados + scripts de verificación + imágenes de referencia |
| `tools/` | Aurellia-viewer (visualizador C++ de GLB) + `fetch_vendored.sh` |
| `viewer/` | glb_preview.c + renders de verificación |

## Build & test

```bash
# Primera vez tras clonar: restaura el vendor basisu/zstd (KTX2) y las fixtures
# binarias HMF/KTX2. El repo lleva solo fuente (ver VERSION.md).
tools/fetch_vendored.sh

# Toolchain: Zig 0.17.1 (sha256 verificada contra ziglang.org)
cd work
zig build test --summary all   # 55/55 tests (27 engine + 22 gen + 5 HMF + 1 KTX2)
zig build                      # zigine_editor + rotating_cube + zigine-gen
zig build bench                # Big-O bench: ReleaseFast, p50/p99 (docs/eng/BIGO.md)
                               # (fuente work/src/bench/bigo_bench.zig pendiente de recuperar)
zig build gen -- texture --size 64 --seed 7 --out out/
zig build gen -- terrain --res 48 --seed 7 --out out/terrain.glb
```

## Convenciones vigentes

- **Coste por operación**: notación Big-O anotada en el código (`// O(...)`) y
  cabecera `BIG O por frame:` por módulo hot; registro en `docs/eng/BIGO.md`.
- **Barrido automático**: `node .agent/skills/tamila-bigo/scripts/bigo-scan.mjs --root work --mode all`.
- **Decisiones**: un ADR por decisión en `docs/eng/DECISIONS/`.
- **Deuda**: `docs/eng/DEBT.md` con dueño y señal de revisión.

## Estado verificado (2027-01-02)

- Zig **0.17.1**: 55/55 tests, build limpio desde cero, 3 binarios + smoke OK.
- Consolidación del árbol completo (subida original parcial) + fusión HMF:
  lector HMF1 de la rama `feature/hmf-reader` (COLR v1) sobre la copia de
  `TamilaEditor/engine/zigine` (KTX2 + vendor), verificado con build y tests.
- Hot paths medidos (`zig build bench`): pool 4.48 ms @ 10k jobs,
  topologicalSort 0.036 ms @ P=128, scene 0.46 ms @ 10k nodos — todo dentro
  del presupuesto de 16.67 ms (60 fps).

## Licencia

MIT. El repositorio original contiene `LICENSE`.
