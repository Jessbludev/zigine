# ADR-002: Los dos zips son complementarios — plan de merge

**Estado:** vigente
**Fecha:** 2026-10-15
**Decisores:** Ingeniero Principal + Mavis

## Contexto

Se recibieron dos artefactos separados:

- `zigine-v0.2.zip` — engine base: VFS (PhysicsFS), VMA, OOP partido en
  `class/nullable/sealed/extend.zig`, drivers C++ de Vulkan/SDL, y binarios precompilados.
- `zigine-mcp-v0.4.1.zip` — MCP-Material: `src/gen/` (generador procedural), `tools/gen_main.zig`
  (CLI `zigine-gen`), `docs/` con ADR-001 y 4 SNAPSHOTs, y `examples/gen_demo/` con artefactos.

La descripción del engine ("vfs, vma, pool jobs, OOP style java, CPP drivers, SDL")
**más** la del MCP ("generador y aromatizador para texturas y modelos") describe la **unión**,
que no existe en ninguno de los dos zips por separado.

## Evidencia (medida, no inferida)

`comm` sobre los árboles de archivos y `wc -l` sobre las fuentes:

| Pieza | v0.2 | v0.4.1 |
|---|---|---|
| `src/asset/vfs.zig`, `cpp/drivers/vfs_driver.*` | sí | **no** |
| `src/render/vma.zig`, `cpp/drivers/vma_allocator.*` | sí | **no** |
| `src/core/{nullable,sealed,extend,class}.zig` | sí | **no** |
| `src/gen/**`, `tools/gen_main.zig`, `docs/`, `examples/gen_demo/` | **no** | sí |
| `zig-out/bin/{zigine_editor,rotating_cube}` | sí | **no** |
| `oop.zig` | 287 L | 287 L, **contenido divergente** |

`oop.zig` de v0.4.1 expone solo `DefineTrait` e `implStruct`; `Nullable`, `Sealed` y `extend`
viven en los archivos partidos que solo existen en v0.2. **El sistema OOP completo no está en
ningún zip.**

## Opciones

1. **Base v0.2 + overlay de v0.4.1.** Partir de v0.2 (VFS/VMA/OOP partido/bins) y copiar encima
   `src/gen/`, `tools/`, `docs/`, `examples/`. Reconciliar `build.zig` para que el paso `gen`
   conviva con los drivers, y resolver la divergencia de `oop.zig`.
2. **Base v0.4.1 + portar VFS/VMA desde v0.2.** Perdería los binarios precompilados, que son
   útiles para iterar sin compilar drivers.
3. **Trabajar solo con v0.4.1 para el generador**, y tratar VFS/VMA como trabajo futuro.
   Descartado: el motor se queda sin la mitad de sus sistemas declarados.

## Decisión

**Opción 1.** Motivo: preserva la única versión con los tres sistemas del engine completos y
con binarios utilizables, y añade el generador encima sin reescribirlo. El merge es aditivo en
un solo sentido (`src/gen/`, `tools/`, `docs/`, `examples/`), que es donde el riesgo es bajo.

## Consecuencias

**Positivas**
- Un solo árbol de trabajo donde la CLI compila contra el motor completo.
- Los SNAPSHOTs y ADR-001 quedan junto al código que describen.

**Negativas / Riesgos**
- `oop.zig` divergente: hay que decidir si v0.4.1 lo absorbe o si el estado real de la rama MCP es el
  que vale. **No resoluble sin preguntar al Ingeniero Principal** — afecta si el motor se puede
  compilar, no solo la estética del código.
- `build.zig` de v0.4.1 no referencia los drivers de VFS/VMA: el merge requiere editarlo, y un
  error ahí se manifiesta como link error, no como error de compilación legible.
- `tests/all_tests.zig` también divergen: hay que unificar la suite o se pierde cobertura de un
  lado.

## Qué falta para cerrar este ADR

- Decisión del Ingeniero Principal sobre la divergencia de `oop.zig`.
- `zig build test` verde **sobre el árbol mergeado** (hoy: verde en v0.2 con 23/23, en curso
  en v0.4.1).
- `zig build gen -- texture --size 256 --seed 42` produciendo salida, para confirmar que el
  generador sobrevive al merge.

**Revisar si:** el Ingeniero Principal indica que v0.4.1 sustituye a v0.2 (entonces el merge
cambia de forma), o si aparece un tercer artefacto que ya contenga la unión.
