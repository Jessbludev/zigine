# Deuda técnica — Zigine

Lo que decidimos **no** arreglar ahora. Con dueño y señal de revisión.
Deuda sin "Revisar" no es deuda, es entropía.

| Deuda | Por qué se difiere | Dueño | Revisar |
|---|---|---|---|
| `writePng` comprime con zlib stored (sin comprimir) | Funciona y es valido; a 64x64 da 16.516 B, pero a 256^2 serian ~262 KB frente a los 42.719 B del demo de referencia | Mavis | cuando el pipeline genere texturas de 1K o mas, o cuando el tamano de build supere el presupuesto de instalacion |
| `src/gen/` single-threaded pese al job pool de 354 lineas con work-stealing | El job pool existe y funciona; el generador no lo usa. No es un bug, es trabajo no hecho | Mavis | cuando generar 2K+ pase de ser interactivo, o cuando haya un segundo consumidor del pool |
| `fastnoise.zig`: 1983 lineas con un solo `@Vector` | Es determinista y correcto; vectorizarlo es una refactorizacion con riesgo de cambiar resultados | Mavis | cuando el tiempo de generacion de terreno alto sea un cuello de botella medido |
| Sin import de GLB/gltf | El alcance de MCP-Material era generar y exportar, no round-trip. Bloquea trabajar sobre los 3 modelos existentes | Mavis | antes de tocar `chica_estudiante.glb`, `mancion_model.glb` o `shotgun_model.glb` |
| Los 3 modelos no tienen texturas (0 images) | Hecho de los assets, no del engine | Ingeniero Principal | cuando se decida el pipeline de texturizado de esos 3 modelos |
| `chica_estudiante.glb`: 16 materiales, ninguno con textura | 16 raster bins sin ganancia visual; fusionar por familia es el arreglo | Mavis | cuando ese modelo entre en una escena de juego |
| `Vertex` de 56 B (16+16+8+16) | 1.14 vertices por cache line de 64 B. Un split hot/cold (position+normal frente al resto) mejoraria el fetch del vertex stage | Mavis | cuando se mida el coste del vertex fetch en una escena densa |
| `examples/gen_demo/` sigue siendo salida de Python, no de Zig | No se regeneró para no pisar los artefactos de referencia del repo | Mavis | cuando se quiera que el demo refleje el generador real; el SNAPSHOT deberia decirlo |
| Test `writePng creates a non-empty file` fallo 1 vez con `FileNotFound` en ejecucion standalone, y no se reprodujo | Observado una vez, no reproducido en 3 ejecuciones posteriores ni bajo `zig build test`. Sin causa establecida: podria ser estado residual de `tmp_test_tex` o planificacion de `Io.Threaded` | Mavis | si reaparece, mirar si `Io.Threaded` encola la escritura y el test abre el fichero antes de drenar |
| Los tests de `fastnoise` (tests 10-13 del artefacto de gen) tardan ~32 s | Son exhaustivos a proposito: recorren todas las combinaciones de noise x fractal. La suite de `gen` completa son 32 s, de los cuales ~31.9 son estos 4 | Mavis | si `zig build test` pasa a correr en CI con presupuesto de tiempo |
| El tech doc sigue describiendo v0.1.0 | Va dos versiones por detras del codigo y no menciona VFS, VMA ni el generador | Mavis | cuando se decida reescribirlo; mientras tanto el codigo manda |

## Deuda cerrada en 2026-10-19 (sesión migración 0.17)

| Deuda (anterior) | Resuelta cómo | ADR |
|---|---|---|
| `src/scene/transform.zig` (3 L) re-exporta `math/transform.zig` | Mantiene el re-export; corregido `mat4_identity` que apuntaba a `Transform.identity` (Transform, no Mat4); añadidos re-exports explícitos `mat4_trs`, `mat4_transform_point`, `mat4_translate`, `mat4_scale`, `mat4_mul` | ADR-005 |
| Semilla de `oop.zig` divergente entre v0.2 y v0.4.1 | Ya reconciliada en el merge v0.5.2 (confirmada por 49/49 PASS) | ADR-002 |
| Tests del propio `pool.zig` no compilaban (API vieja de JobSlot) | Tests reescritos con `slotFromIface(iface, null)` | ADR-005 |
| Doble decremento del counter en `scheduleBatch` cuando queue lleno | `runJob` es la única fuente de verdad del decremento; quitado `counter.decrement()` del path de fallback | ADR-005 |
| Race en `Wakeup` (set entre wait y reset pierde señal) | `resetIfStillClear()` usa `@cmpxchgStrong` en lugar de `@atomicStore` incondicional | ADR-005 |
| `src/_probe2.zig` test runner suelto sin referencia en build | Eliminado | ADR-005 |
| `gen/import/` aislado sin punto de entrada público | `gen/mod.zig` ahora expone `import`, `joint_table`, y los tipos `SkinnedVertex`, `ImportedMesh`, `JointIndex`, `NodeMap` + funciones `buildJointTable`, `verifyJointBijection` | ADR-005 |

## Deuda añadida 2026-10-19 (sesión Big-O)

| Deuda | Por qué se difiere | Dueño | Revisar |
|---|---|---|---|
| `scene.node(id)` es O(N) por lookup (búsqueda lineal) | Medido dentro de presupuesto: 0.458 ms @ 10k nodos (build+lookup) de 16.67 ms; el lookup puro es una fracción de eso. Cambiarlo a índice id→slot es trivial pero innecesario hasta que N creza | Mavis | cuando una escena real supera ~10⁴ nodos con lookups por frame |
| `frame_graph.topologicalSort` es O(P²·W̄·R̄) + `orderedRemove(0)` O(P) | Medido dentro de presupuesto: 0.036 ms @ P=128. Un frame graph real rara vez pasa de ~20 passes; el cuadrático no duele hasta P grande | Mavis | cuando el grafo supere ~64 passes, o cuando el sort corra más de una vez por frame |
| `parallelBuckets` O(P³·W̄·R̄) peor caso, no medido aparte | Domina el `topologicalSort` que llama; anotado como hipótesis, el sort medido acota el orden de magnitud | Mavis | al medirlo si el grafo pasa de ~32 passes |
| Anotación Big-O ausente en `job.zig` y drivers C++ | Cold paths / helpers fuera del hot path; la convención exige anotar solo hot paths para no crear ruido | Mavis | si un driver entra en un hot path medible |
