---
name: tamila-bigo
description: |
  Audita y aplica notación Big-O a las funciones y algoritmos de Zigine (core en Zig,
  drivers en C++) para que toda ruta caliente tenga complejidad declarada, medida y
  acotada. Úsala al escribir o modificar una función que pueda acabar en un hot path
  (render, frame graph, job pool, escena, animación, importación de assets, VFS/packaging),
  al auditar un módulo buscando O(n²), asignaciones dentro de bucles o reordenamientos
  por frame, o cuando pidan "notación Big O", "complejidad", "cuánto escala esto",
  "optimiza esta función", "hot path", "frame budget" o "revisión de rendimiento" en
  este proyecto. NO la uses para documentar APIs sin coste, para métricas de negocio,
  ni para código de un solo uso fuera de la ruta de ejecución del engine.
---

# Big-O para Zigine

Adaptación del skill `tamila-bigo` (original para Tamila Engine Editor) al motor Zigine.
Las referencias (convenciones, criterios, patrones, medición, casos resueltos) son las
originales y aplican tal cual; solo cambian las rutas del ledger y los hot paths.

## Mapeo de rutas (Tamila → Zigine)

| Original (Tamila) | Aquí (Zigine) |
|---|---|
| `docs/BIGO.md` | `docs/eng/BIGO.md` |
| `docs/LOG/YYYY-MM.md` | `docs/eng/LOG/YYYY-MM.md` |
| `MAP.md` / índice | `docs/eng/MAP.md` |
| ShaderForge (C++) | `cpp/drivers/` + `cpp/utils/` (C++) |
| paquetes Rust | (no hay) |
| `core/` Zig | `work/src/` Zig |

## Inputs to collect

Fija estos cuatro antes de tocar código. Si el contexto ya los aporta (MAP.md, el
presupuesto del modo, el enunciado de la tarea), no preguntes: dilos en una línea y sigue.

- **Presupuesto del modo** — fps objetivo (30/60/120) y de ahí los ms por frame. Sin esto, "optimizar" no tiene criterio de éxito.
- **Ruta de ejecución** — ¿la función corre por frame, por interacción de UI, o una sola vez (importación, bake, indexado)? La misma complejidad es aceptable en un cold path y inaceptable en un hot path.
- **Volumen N** — con qué tamaño real de datos se ejecuta (jobs, nodos, passes, vértices, assets). Un O(1) cambia de significado cuando N crece.
- **Plataforma** — el presupuesto se define en la máquina del usuario, no en la de desarrollo.

## Hot paths declarados de Zigine

| Subsistema | Archivo | Ruta |
|---|---|---|
| Job pool | `work/src/job/pool.zig` | push/pop/steal por job; scheduleBatch por lote |
| Frame graph | `work/src/render/frame_graph.zig` | topologicalSort + parallelBuckets por frame |
| Math SIMD | `work/src/math/*.zig` | O(1) por op; en hot loops del render |
| Scene graph | `work/src/scene/scene.zig` | lookup de nodos por frame |
| Asset interner | `work/src/core/string.zig` | lookup por asset cargado |
| Editor UI | `work/src/editor/ui.zig` | rebuild del draw list por frame |
| Generador | `work/src/gen/**` | cold path (texturas/terreno una vez) |
| VFS | `work/src/asset/vfs.zig` | montaje una vez; lectura O(bytes) |

## Procedure

(idéntico al original; ver `references/`)

1. **Localiza por el mapa** — `docs/eng/MAP.md` primero; tres archivos por tarea.
2. **Decide si requiere optimización** — `references/criteria.md` (presupuesto por subsistema + señales estructurales).
3. **Mide antes de tocar** — p50/p99 con N explícito, ReleaseFast. API de Zig 0.17.1 en `references/measurement.md`: `std.Io.Timestamp.now(io, .boot)` + `std.mem.doNotOptimizeAway`.
4. **Anota la complejidad** — `references/conventions.md`: bloque "BIG O por frame:" en cabecera de módulo + línea `// O(...)` por función (>~4 líneas de cuerpo).
5. **Elige la transformación de menor coste de comprobación** — `references/patterns.md`, ordenadas por (ganancia)/(coste de comprobación).
6. **Verifica que compila y que la equivalencia se mantiene** — suite completa + test de equivalencia si cambia un resultado.
7. **Registra** — fila en `docs/eng/BIGO.md`, línea en `docs/eng/LOG/YYYY-MM.md`, MAP.md si cambió presupuesto/responsabilidad.

## Output contract

1. **Tabla de complejidad** — función | archivo:línea | O(antes) | O(ahora) | ms antes→después | veredicto.
2. **Diff** de los cambios con la anotación en cada función modificada.
3. **Medición** — números reales con N y plataforma; sin medir, la columna dice "hipótesis".
4. **Registro** — fila en `docs/eng/BIGO.md` y línea de log.

## Barrido automático

    node .agent/skills/tamila-bigo/scripts/bigo-scan.mjs --root work --mode all

## Relación con otras skills

- `aaa-3d-engineer` (`.agent/SKILL.md`): presupuesto de frame y decisiones de motor. Esta skill: complejidad algorítmica y coste por operación. Cuando apliquen las dos, primero el presupuesto (aaa), después la complejidad (esta).
