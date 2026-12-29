# ADR-007: Adopción de la notación Big-O para operaciones de coste

**Estado:** vigente
**Fecha:** 2026-10-19
**Decisores:** Mavis (agente `tamila-bigo`, adaptado sobre la marcha al proyecto)

## Contexto

El usuario pidió adaptar el skill `tamila-bigo` (original del Tamila Engine
Editor) a este proyecto y aplicar notación Big-O a las operaciones de coste.
Hasta ahora el MAP declaraba presupuestos por sistema pero ninguna complejidad
estaba anotada ni medida.

## Adaptación del skill

Skill instalado en `.agent/skills/tamila-bigo/` (SKILL.md adaptado + 5
references originales + `scripts/bigo-scan.mjs`). Cambios de adaptación:

- Ledger de Big-O en `docs/eng/BIGO.md` (no `docs/BIGO.md`): el ledger
  canónico de Zigine vive en `docs/eng/`.
- Los hot paths declarados son los de Zigine (job pool, frame graph, scene,
  interner, math SIMD, editor UI, VFS) — no los de Tamila.
- El barrido `bigo-scan.mjs --root work` corre sobre el árbol real.

## Decisión

1. **Convención**: cabecera `// BIG O por frame:` por módulo hot + línea
   `// O(...)` por función con >~4 líneas de cuerpo (conventions.md del skill).
2. **Medición**: arnés `work/src/bench/bigo_bench.zig` con la API de 0.17.1
   (`Io.Timestamp.now(io, .boot)` + `doNotOptimizeAway`), p50/p99 sobre 200
   muestras, ReleaseFast forzado en el paso `bench` del build.zig.
3. **Registro**: `docs/eng/BIGO.md` con tabla operación | O | p50/p99 @ N |
   veredicto; línea de log por cambio; MAP actualizado.
4. **Criterio**: "documentar no es optimizar" — los hot paths medidos dentro
   de presupuesto (todo lo medido está < 5 ms de 16.67 ms) quedan anotados y
   registrados, no reescritos.

## Módulos anotados (hot paths)

`job/pool.zig`, `job/counter.zig`, `render/frame_graph.zig`, `scene/scene.zig`,
`scene/camera.zig`, `scene/node.zig`, `scene/mesh.zig`, `core/string.zig`
(Interner), `core/memory.zig`, `math/vec.zig`, `editor/ui.zig`, `asset/vfs.zig`.

## Consecuencias

- **Positivas**: toda ruta caliente tiene complejidad declarada y medida con
  N explícito; el scanner permite auditoría continua; los falsos positivos
  del regex están documentados (no se "corrigen" lo que no está roto).
- **Negativas**: coste de mantenimiento — cada función nueva en un módulo con
  cabecera BIG O exige su línea O(...). El bigo-scan arrojará deuda de
  anotación en `job.zig` (cold helper) y C++ drivers a propósito: anotar
  todo crea ruido.

## Revisar si

- Un hot path medido sale de presupuesto (entonces es trabajo de
  optimización real, ciclo completo del skill).
- `scene.node()` con N > ~10⁴ por frame (deuda con señal en DEBT.md).
- `topologicalSort` con P > ~64 passes (deuda con señal en DEBT.md).
