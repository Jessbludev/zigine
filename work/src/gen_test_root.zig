//! src/gen_test_root.zig — raiz de test dedicada para `src/gen/`.
//!
//! Por que existe: `tests/all_tests.zig` importa `zigine` como *modulo de dependencia*, y los
//! bloques `test` de los ficheros de un modulo importado no llegan a analizarse. Con solo
//! `pub const gen` en zigine.zig, la suite reportaba 23/23 y daba por bueno un generador cuyos
//! 7 tests no se ejecutaban nunca. Un `test { _ = @import(...) }` dentro de mod.zig tampoco
//! basta: hace falta que la *raiz* del artefacto de test lo reference directamente.
//!
//! Este fichero vive en `src/` (no en `tests/`) para que `gen/mod.zig` pueda seguir
//! importando `../core/oop.zig` y `../../scene/mesh.zig` sin salirse del modulo.

test {
    _ = @import("gen/mod.zig");
    _ = @import("gen/texture/generator_test.zig");
    _ = @import("gen/import/import_test.zig");
}
