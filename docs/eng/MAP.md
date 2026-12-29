# Mapa — Zigine (motor + MCP-Material)

Índice vivo. **Una fila por sistema.** Si necesitas más de ~200 líneas aquí, el detalle
pertenece a `DECISIONS/` o `LOG/`, no aquí.

Fecha de mapeo: 2026-10-19 · Toolchain: Zig 0.17.1 (descargado y verificado por sha256)
Fuentes: `zigine-v0.2.zip` + `zigine-mcp-v0.4.1.zip` + tech doc v0.1.0 + `docs/` del repo MCP
+ `Zigine_v0.5.2.zip` (migración 0.17) + sesión 2026-10-19 (0.17.1 + Big-O + push a github.com/Jessbludev/zigine).

> **Nota de procedencia:** el tech doc describe el engine **v0.1.0**, el zip del engine dice
> **v0.2** y el MCP dice **v0.4.1**. El doc va por detrás del código. Cuando el doc y el
> código discrepan, **manda el código** y se corrige el doc.

## 0. Convenciones vigentes

| Tema | Dónde | Skill |
|---|---|---|
| Complejidad Big-O de operaciones de coste | `docs/eng/BIGO.md` + anotaciones `// O(...)` en el código | `.agent/skills/tamila-bigo/` |
| Presupuesto de frame y decisiones de motor | `docs/eng/MAP.md` (este archivo) | `.agent/SKILL.md` (aaa-3d-engineer) |
| Arnés de medición | `work/src/bench/bigo_bench.zig` → `zig build bench` (ReleaseFast, p50/p99) | ADR-006/007 |

---

## 1. Estado real de los dos zips (complementarios, NO alternativas)

Ningún zip está completo. La herramienta que describes es la **unión de los dos**:

| Pieza | Vive en | Falta en |
|---|---|---|
| VFS (`vfs.zig` + `vfs_driver.cpp`) | v0.2 | v0.4.1 |
| VMA (`vma.zig` + `vma_allocator.cpp`) | v0.2 | v0.4.1 |
| OOP partido: `class/nullable/sealed/extend.zig` | v0.2 | v0.4.1 |
| `src/gen/` (generador) + `tools/gen_main.zig` | v0.4.1 | v0.2 |
| `docs/` ADR + SNAPSHOTs | v0.4.1 | v0.2 |
| Prebuilt `zig-out/bin/*` | v0.2 | v0.4.1 |
| `oop.zig` (v0.2: 287 L) + `zigine.zig` + `build.zig` + `tests/` | difieren entre ambos | — |

**Acción pendiente:** un tercer árbol de trabajo = v0.2 como base (tiene VFS/VMA/OOP partido)
+ `src/gen/`, `tools/`, `docs/`, `examples/gen_demo/` encima de v0.4.1, y reconciliar
`build.zig` para que el paso `gen` coexista con los drivers. **Esto es lo primero; sin esto no
hay CLI que compilar.**

---

## 2. Mapa de sistemas

Rutas relativas a `work/` (el arbol mergeado). Columnas: sistema, archivo, responsabilidad
unica, dueno, presupuesto, invariante.

| Sistema | Archivo | Responsabilidad unica | Dueno | Presupuesto | Invariante |
|---|---|---|---|---|---|
| root | `work/src/zigine.zig` | Re-exports publicos del modulo | Mavis | 0.1 ms por import | todo lo publico sale de aqui |
| oop | `work/src/core/oop.zig` | Trait, vtable en comptime e interfaz | base v0.2 | 1 indireccion por llamada | vtable construida en comptime |
| oop-kotlin | `work/src/core/nullable.zig` | Nullable(T) estilo Kotlin | base v0.2 | 0 bytes de runtime | unwrap() hace panic en null |
| oop-sealed | `work/src/core/sealed.zig` | Sealed + when() exhaustivo | base v0.2 | 0 bytes de runtime | falta una variante = error de compilacion |
| oop-extend | `work/src/core/extend.zig` | Extension functions | base v0.2 | 0 bytes de runtime | no modifica el tipo original |
| memory | `work/src/core/memory.zig` | Scoped / Frame / Pool allocators | base v0.2 | 0 aloc en hot path | sin aloc implicita |
| result | `work/src/core/result.zig` | Error sets explicitos | base v0.2 | 0 bytes | — |
| math-vec | `work/src/math/vec.zig` | Vec2/3/4 sobre @Vector | base v0.2 | 168 lineas | SIMD nativo |
| math-mat | `work/src/math/mat.zig` | Mat4, perspective, look_at | base v0.2 | 236 lineas | columna-major |
| math-quat | `work/src/math/quat.zig` | Quat y slerp | base v0.2 | 145 lineas | — |
| aabb | `work/src/math/aabb.zig` | Bounds, merge, intersects | base v0.2 | 79 lineas | base del culling |
| color | `work/src/math/color.zig` | Color roundtrip | base v0.2 | 77 lineas | — |
| math-transform | `work/src/math/transform.zig` | TRS canonico | base v0.2 | 49 lineas | fuente unica de verdad |
| job-pool | `work/src/job/pool.zig` | Thread pool con work-stealing Chase-Lev | base v0.2 | 354 lineas | init() y start() separados: punteros estables |
| job-counter | `work/src/job/counter.zig` | Contador atomico de jobs | base v0.2 | 87 lineas | atomico |
| vfs | `work/src/asset/vfs.zig` | Montar ZIP/7z/PAK o stdio | base v0.2 | 1 lectura por startup | fallback a stdio sin PhysicsFS |
| vfs-driver | `work/cpp/drivers/vfs_driver.cpp` | Envoltura C ABI de PhysicsFS | base v0.2 | 1 mount por volumen | __has_include decide PhysicsFS o stdio |
| vma | `work/src/render/vma.zig` | Asignacion de VkBuffer y VkImage | base v0.2 | 4 tiers de memoria | gpu_only / cpu_only / cpu_to_gpu / gpu_to_cpu |
| vma-impl | `work/cpp/drivers/vma_allocator.cpp` | VMA C API tras C ABI | base v0.2 | 0 aloc en render loop | suballocacion y defrag a cargo de VMA |
| vulkan-driver | `work/cpp/drivers/vulkan_driver.cpp` | Instance, device, swapchain, pipeline | base v0.2 | 417 lineas C++ | stub si no hay headers de Vulkan |
| sdl-driver | `work/cpp/drivers/sdl_driver.cpp` | Ventana e input | base v0.2 | 188 lineas C++ | headless stub si no hay SDL3 |
| frame-graph | `work/src/render/frame_graph.zig` | DAG de passes, sort topologico, buckets | base v0.2 | 300 lineas | detecta ciclos |
| renderer | `work/src/render/renderer.zig` | begin/end frame | base v0.2 | 94 lineas | — |
| render-pipeline | `work/src/render/pipeline.zig` | Creacion de pipelines | base v0.2 | 103 lineas | — |
| render-buffer | `work/src/render/buffer.zig` | Buffers de Vulkan | base v0.2 | 53 lineas | — |
| render-image | `work/src/render/image.zig` | Imagenes de Vulkan | base v0.2 | 60 lineas | — |
| render-shader | `work/src/render/shader.zig` | Compilacion y carga de SPIR-V | base v0.2 | 54 lineas | — |
| render-device | `work/src/render/device.zig` | Seleccion de device | base v0.2 | 44 lineas | — |
| render-swapchain | `work/src/render/swapchain.zig` | Swapchain | base v0.2 | 50 lineas | — |
| render-backend | `work/src/render/backend.zig` | Abstraccion de backend | base v0.2 | 117 lineas | — |
| scene-graph | `work/src/scene/scene.zig` | Grafo de escena | base v0.2 | 70 lineas | una razon para cambiar por fichero |
| scene-node | `work/src/scene/node.zig` | Nodo de escena | base v0.2 | 59 lineas | — |
| scene-mesh | `work/src/scene/mesh.zig` | Vertex de 56 B y Mesh | base v0.2 | 56 B por vertice | ver V9: hot/cold split pendiente |
| scene-camera | `work/src/scene/camera.zig` | Camara | base v0.2 | 62 lineas | — |
| scene-transform | `work/src/scene/transform.zig` | Re-export de math/transform | base v0.2 | 3 lineas | stub duplicado: ver deuda |
| asset-pipeline | `work/src/asset/pipeline.zig` | Cache de assets con interner | base v0.2 | 92 lineas | lookup O(1) por interning |
| image-loader | `work/src/asset/image_loader.zig` | stb_image | base v0.2 | 91 lineas Zig | stub = color solido |
| mesh-loader | `work/src/asset/mesh_loader.zig` | tinyobjloader, solo OBJ | base v0.2 | 53 lineas | stub = cubo primitivo |
| editor-ui | `work/src/editor/ui.zig` | Immediate-mode UI | base v0.2 | 253 lineas | — |
| editor-inspector | `work/src/editor/inspector.zig` | Panel de propiedades | base v0.2 | 48 lineas | — |
| gen-nodes | `work/src/gen/texture/nodes.zig` | fbm2, perlin2, to01 | MCP v0.4.1 | 50 lineas | mismo seed, mismo resultado |
| gen-texture | `work/src/gen/texture/generator.zig` | Albedo y normal procedurales + writePng | MCP v0.4.1 | 1 hilo, 64x64 -> 16.516 B de PNG | PNG stored, sin comprimir |
| gen-heightmap | `work/src/gen/mesh/heightmap.zig` | Heightmap a Mesh y writeObj | MCP v0.4.1 | 1 hilo, 2304 verts en 48x48 | indices en multiplos de 3 |
| gen-gltf | `work/src/gen/export/gltf.zig` | Exporta GLB y glTF | MCP v0.4.1 | 323 lineas | solo exporta: no importa |
| gen-noise | `work/src/gen/noise/fastnoise.zig` | FastNoiseLite | MCP v0.4.1 | 1983 lineas, 1 @Vector | determinista por seed |
| gen-mod | `work/src/gen/mod.zig` | Fachada y trait GeneratorNode | MCP v0.4.1 | 124 lineas | une textura y terreno tras un trait |
| gen-test-root | `work/src/gen_test_root.zig` | Raiz de test de src/gen | Mavis | 13 tests | existe para que los tests de gen se ejecuten |
| gen-cli | `work/tools/gen_main.zig` | CLI zigine-gen | MCP v0.4.1 | 2 subcomandos | texture y terrain |
| tests-engine | `work/tests/all_tests.zig` | Suite del engine y seam con gen | base v0.2 | 27 tests | incluye 3 tests del seam engine-gen |
| build | `work/build.zig` | Compilacion y pasos de build | base v0.2 | 11 pasos | paso gen con raiz en src/zigine.zig |

## 3. Hechos verificados (medidos, no inferidos)

Todos con Zig 0.16.0 real instalado, no por lectura de codigo.

| # | Hecho | Como se verifico | Impacto |
|---|---|---|---|
| V1 | **Ningun zip esta completo** | `comm` sobre arboles de archivos | bloqueaba el CLI; resuelto con el merge |
| V2 | **`src/gen/` no usa el job pool** | 0 refs a `ThreadPool` en los 7 ficheros de `gen/` | contradice ADR-001 ("aprovecha job pool + SIMD") |
| V3 | **El generador es single-threaded** | doble `while` anidado en `generator.zig` y `heightmap.zig` | escala lineal sin paralelismo; a 4K son 16.7M px |
| V4 | **`writePng` no comprime** (zlib stored blocks) | lectura del codigo + tamano medido: 64x64 -> 16.516 B | 256x2 daria ~262 KB frente a los 42.719 B del demo |
| V5 | **El demo lo produjo Python, no Zig** | V4 lo implica; el README dice "Regenerar (Python)" | la "equivalencia con Zig" estaba afirmada, no verificada. **Ya verificada**: ver V11 |
| V6 | **No hay import de GLB** | solo existe `loadObj`; `gltf.zig` solo escribe | los 3 modelos `.glb` no entran al pipeline tal cual |
| V7 | **Tus 3 modelos no tienen texturas** | 0 `images` / 0 `textures` en los 3 GLB | PBR/texturas es trabajo desde cero, no "mejorar" |
| V8 | **`chica_estudiante` tiene 16 materiales** | parseo del GLB | 16 materiales sin textura = coste sin ganancia visual |
| V9 | **`Vertex` = 56 B** | 16+16+8+16 | 1.14 vertices por cache line de 64 B |
| V10 | **`src/scene/transform.zig` son 3 L** | `wc -l` | stub que re-exporta `math/transform.zig` |
| **V11** | **La salida de Zig es correcta** | PNG 64x64 y GLB 48x48 decodificados con python: CRC de cada chunk OK, filtro 0 por fila, `alpha=255` en 4096/4096 px, `B` medio del normal = 253.6, GLB `length` declarado == real, bounds coherentes | **el generador produce lo que el REPORT promete** |
| **V12** | **`src/gen/` no compilaba en 0.16: 13 errores** | `zig build test` sobre v0.4.1 | 6 clases: frontera de modulo, `var`->`const`, `i0` sombreado, `std.fs.cwd()` inexistente, `@truncate` solo con signo, `ArrayList.init` |
| **V13** | **La migracion a 0.16 estaba a medias** | `gltf.zig:91` usaba la API *nueva* mientras el resto usaba la pre-0.16 | razon por la que el modulo se quedo a medias |
| **V14** | **7 tests del generador nunca se ejecutaron** | suite de v0.4.1 reporta 23/23 identica a v0.2 | la suite daba verde con el generador sin compilar |
| **V15** | **Las referencias `test {}` no cruzan modulos** | probe: `zigine = @import("zigine")` analyses 1 test | motivo por el que V14 pasara desapercibido |
| **V16** | **Migración a 0.17.0 completa sin pérdida de tests** | `zig build test --summary all` con 0.17.0 | 49/49 PASS en 0.16.0 -> 49/49 PASS en 0.17.0 (27 engine + 22 gen) |
| **V17** | **Pool tenía 4 bugs pre-existentes** | revisión durante migración | doble decremento del counter en queue-lleno, race en Wakeup (set/reset), tests del propio pool.zig no compilaban (API vieja de JobSlot), 2 paths sin cobertura (queue lleno, shutdown con trabajo pendiente) |
| **V18** | **`gen/import/` estaba aislado sin punto de entrada público** | grep de exports | `zmesh` y `joint_table` no se exponían desde `gen/mod.zig`; añadidos exports `SkinnedVertex`, `ImportedMesh`, `JointIndex`, `NodeMap`, `buildJointTable`, `verifyJointBijection` |
| **V19** | **`scene/transform.zig` exportaba `mat4_identity` como Transform** | lectura del stub | `mat4_identity = Transform.identity` era un Transform, no un Mat4; nombre engañoso corregido |

## 4. Deuda conocida (abierta a propósito)

| Deuda | Por qué se difiere | Revisar |
|---|---|---|
| `scene/transform.zig` vs `math/transform.zig` | ambos existen; el de scene es un stub | cuando alguien importe el equivocado |
| `fastnoise.zig` = 1983 L sin vectorizar | funciona y es determinista; 1 solo `@Vector` | cuando el tiempo de generación de 4K sea un problema |
| Sin import GLB/GLTF | el scope era "generar y exportar", no round-trip | antes de tocar los modelos existentes |
| Semilla de `oop.zig` divergente entre v0.2 y v0.4.1 | reconciliar en el merge | **bloqueante del merge** |

---

## 5. Fuente de verdad por subsistema

Para no releer 7.4k líneas de Zig:

| Pregunta | Dónde está la respuesta | Archivo |
|---|---|---|
| ¿Cómo genero una textura? | `TextureConfig` + `generate()` | `src/gen/texture/generator.zig:10-34` |
| ¿Cómo genero terreno? | `HeightmapConfig` + `generateTerrainMesh()` | `src/gen/mesh/heightmap.zig:16-30,154` |
| ¿Cómo exporto GLB? | `writeGlb(path, mesh, opts)` | `src/gen/export/gltf.zig:29` |
| ¿Cómo uso el trait? | `DefineTrait` / `implStruct` / `toGeneratorNode` | `src/gen/mod.zig:39-124` |
| ¿Cómo lanzo el job pool? | `init()` luego `start()` (en ese orden) | `src/job/pool.zig:155,179` |
| ¿Cómo monto un PAK? | `vfs.mount(path, "/", .prepend/.append)` | `src/asset/vfs.zig` (solo v0.2) |
| ¿Cómo aloco en GPU? | `Allocator.create` → `createBuffer` | `src/render/vma.zig` (solo v0.2) |
