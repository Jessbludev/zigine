# Convenciones de anotación de complejidad

El proyecto ya tiene la convención en ShaderForge/docs/BIGO.md y en las cabeceras de
include/sf/**. Esta skill la extiende a Zig, Rust y C++ sin cambiar su forma.

## 1. Cabecera de módulo

Todo archivo con hot path lleva un bloque al principio, justo debajo de la línea //! o
#pragma once / comentario de módulo:

    // BIG O por frame:
    //   Simulación      : O(N) con N = partículas vivas; N ≤ 8192 por defecto.
    //   Kill            : O(1) swap-remove (sin memmove de O(N)).
    //   Build hash      : O(N) espacial, una vez por frame.
    //   Colisión vecina : O(N·k), k constante con hash espacial.
    // Memoria: reserva fija O(capacidad) → cero mallocs en runtime.

Reglas:

- **Una línea por operación del módulo**, no por archivo. "Qué hace este archivo" no es "qué cuesta".
- **Toda variable de la notación se define en la línea que la usa.** O(L·C̄) es ilegible si no dice que C̄ = clusters tocados por luz.
- **Los límites explícitos se escriben.** K ≤ 32 es la diferencia entre un O(n) controlado y un O(n) que crece.
- **Si nada en el módulo es hot path**, la cabecera no se escribe. Anotar todo crea ruido que después nadie lee.

## 2. Línea por función

En la línea justo encima de la firma (o al final de la línea de firma):

    // O(N) — 0.42 ms @ 10k elementos

- O(...) con la variable en el mismo caso que usa el módulo (N, L, K, V, E).
- Los productos se escriben O(L·C̄), las sumas O(N + M), los logaritmos O(N log N) (sin punto).
- La medición es opcional pero recomendada en hot path: — 0.42 ms @ 10k.
- Si la función es trivial pero no trivialmente obvia (dot, rsqrt), la anotación lleva el porqué: // O(1): 1 mul + 1 hadd.
- **Un módulo con cabecera "BIG O" exige línea en cada función con más de ~4 líneas de cuerpo.** Las de una línea se agrupan en la cabecera.

## 3. Idiomas

**Zig** — el comentario va en la línea anterior a fn, con /// si además es doc comment público:

    /// Recorre las rutas y resuelve el glob. O(files · d) con d = segmentos del patrón.
    /// O(files · d²) en el peor caso de "**" (d² por reintento por división).
    pub fn glob(self: *TreeIndex, pattern: []const u8) ![]VPath {

**Rust** — /// si es público (se renderiza en rustdoc), // si es interno:

    /// Devuelve el chunk cacheado y lo marca como reciente.
    /// O(L) por acierto: `order.iter().position()` recorre la deque completa.
    /// O(1) por acierto con lista doblemente enlazada + índice por hash.
    pub fn get(&mut self, h: &Hash) -> Option<Arc<Vec<u8>>> {

**C++** — // sobre la firma, con el mismo formato de sf_math.h:

    // dot O(1): 1 mul + 1 hadd
    inline float dot(const Vec3& a, const Vec3& b) {

## 4. Registro en docs/BIGO.md

Una sección por versión, con la misma forma que ShaderForge/docs/BIGO.md:

    ## v0.3 — Índice de assets y caché de chunks

    | Operación | Antes | Ahora |
    |---|---|
    | Acierto de caché LRU | O(L) por acierto | **O(1)**: lista doblemente enlazada + índice hash |
    | Glob sobre 20 k archivos | O(files · d²) | **O(files · d)**: "**" deja de reintentar por división |
    | Búsqueda por nombre | O(files) + 1 alloc/archivo | **O(files)** sin alloc: nombre en minúsculas indexado |

- La columna "Ahora" describe el Big-O nuevo **y** cómo se consigue, no solo la letra.
- Si el Big-O no cambia pero el coste sí, la fila lo dice igual: el objetivo del registro es el coste, no la notación.

## 5. Línea de log

Dónde vive: `docs/LOG/YYYY-MM.md`, un shard por mes, append-only.

Formato fijo, una línea, greppable:

    - [2026-12-22] fs/chunks | LRU: `order.iter().position()` por acierto | la deque recorre L entradas en cada get | 8.4 ms → 0.03 ms @ 10k hits | O(L) → O(1)

[fecha] sistema | qué | por qué | antes→después | resultado. Una línea que no
responde "¿cuánto costó y con qué volumen?" no está terminada.
