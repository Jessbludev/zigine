# Big-O — Zigine

Registro de complejidad declarada, medida y acotada por el skill `tamila-bigo`
(instalado en `.agent/skills/tamila-bigo/`). Convención de anotación:
`references/conventions.md` — cabecera "BIG O por frame:" por módulo + línea
`// O(...)` por función.

## v0.5.4 — Migración 0.17.1 + adopción de Big-O (2026-10-19)

Mediciones: `zig build bench` (ReleaseFast, 200 muestras, p50/p99),
plataforma x86_64-linux (sandbox). Presupuesto de referencia: 60 fps = 16.67 ms.

| Operación | Archivo:línea | O(declarado) | p50 @ N | p99 @ N | Veredicto |
|---|---|---|---|---|---|
| pool.push/pop/steal | `work/src/job/pool.zig:76,90,104` | O(1) | — (agrupado en scheduleBatch) | — | dentro de presupuesto |
| pool.scheduleBatch+wait | `work/src/job/pool.zig:262` | O(B), B = jobs | 4.481 ms @ 10k jobs | 32.7 ms @ 10k (incluye init+start+deinit por muestra) | dentro de presupuesto |
| framegraph.topologicalSort | `work/src/render/frame_graph.zig:108` | O(P²·W̄·R̄) | 0.010 ms @ P=64 / 0.036 ms @ P=128 | 0.043 ms | dentro de presupuesto; escalado ×3.6 al duplicar P confirma el cuadrático |
| framegraph.parallelBuckets | `work/src/render/frame_graph.zig:187` | O(P³·W̄·R̄) peor caso | — (hipótesis: domina el sort interno) | — | anotado, no medido aparte |
| scene.node(id) | `work/src/scene/scene.zig:54` | O(N), N = nodos | 0.042 ms @ 1k / 0.458 ms @ 10k (build+lookup) | 0.529 ms | lineal; dentro de presupuesto; índice id→slot si N > ~10⁴ |
| interner.intern | `work/src/core/string.zig:75` | O(L) esperado, L = bytes de clave | 1.726 ms @ 10k claves | 1.942 ms | cold path (carga de assets); OK |
| math dot+mat4mul | `work/src/math/vec.zig`, `mat.zig` | O(1) por op | 1.121 ms @ 1e6 ops (≈1.1 ns/op) | 1.186 ms | dentro de presupuesto |
| vfs.mount/read | `work/src/asset/vfs.zig` | mount O(1); read O(bytes) | — (cold path, I/O-bound) | — | anotado, no medido (sin PhysicsFS vendido el mount es stdio) |
| editor ui widget | `work/src/editor/ui.zig` | O(1) por widget, O(W) draw list | — (hipótesis: µs con W < 50) | — | anotado |

Cambios de complejidad aplicados en esta versión: **ninguno** — la convención se
adopta declarando lo que ya hay; los hot paths medidos están dentro de
presupuesto, así que documentar no es optimizar (skill, paso 2). Las
candidatas detectadas quedan como deuda con señal de revisión (ver `DEBT.md`).

## Señales estructurales detectadas por bigo-scan y su disposición

| Hallazgo del scanner | Disposición |
|---|---|
| `append(` en bucles de `frame_graph.zig` (5 hallazgos "string_build_in_loop") | Falso positivo del regex: `ArrayList.append` es amortizado O(1), no concatenación de ropes. Sin acción. |
| `@memcpy` por fila en `generator.zig:160` ("clone_in_loop") | Cold path (PNG una vez por textura); el `@memcpy` por fila es el pipeline correcto: O(píxeles) total. Sin acción. |
| `scene.node()` búsqueda lineal | Anotado O(N) + deuda con señal: índice id→slot si N crece. |
| `topologicalSort` cuadrático (bucles writer×reader anidados) | Anotado O(P²·W̄·R̄) + medido dentro de presupuesto (0.036 ms @ P=128). Deuda: índice por recurso si P > ~64. |

## Cómo reproducir las mediciones

```
zig 0.17.1
cd work && zig build bench     # ReleaseFast forzado en build.zig (paso bench)
```

Arnés: `work/src/bench/bigo_bench.zig` — calentamiento ×3, 200 muestras,
`std.Io.Timestamp.now(io, .boot)` + `std.mem.doNotOptimizeAway`,
p50/p99 sobre muestras ordenadas (API de Zig 0.17.1, ver
`.agent/skills/tamila-bigo/references/measurement.md`).
