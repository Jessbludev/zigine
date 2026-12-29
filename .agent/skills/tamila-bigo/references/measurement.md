# Cómo medir sin engañarse

Una medición de Big-O que miente es peor que no medir. Los tres errores típicos:
optimizar el código medido (el compilador se lo come), medir en el hardware equivocado
y reportar solo la media (que esconde el p99, que es lo que el usuario siente).

## Reglas fijas

1. **N explícito** en toda medición: "0.42 ms @ 10k elementos". Sin N el número no significa nada.
2. **ReleaseFast / release** para medir. En debug todo es 10–50× más lento y las conclusiones no se transfieren.
3. **Calentamiento antes de medir**: la primera pasada paga caches-cold y page faults.
4. **Percentiles, no solo media**: p50 y p99. El p99 es lo que el usuario percibe como tirón.
5. **Anti-optimización**: el resultado tiene que ser observable por el compilador.
6. **La caja más lenta del rango**: el presupuesto se define en la máquina del usuario.

## Zig 0.17.1 (verificado en esta máquina)

API real de 0.17.1 — `std.time.Timer` ya no existe:

```zig
const t0 = std.Io.Timestamp.now(io, .boot);   // .boot = monotónico desde el arranque
const r  = operacion();
const t1 = std.Io.Timestamp.now(io, .boot);
const ns = t0.durationTo(t1).nanoseconds;       // i96, nanosegundos
std.mem.doNotOptimizeAway(r);                  // impide que el compilador elimine la llamada
```

- `std.Io.Clock` tiene las variantes `real`, `awake`, `boot`, `cpu_process`, `cpu_thread`.
  Para medir **duración** usa `.boot` (monotónico); `.real` salta con el ajuste de reloj del sistema.
- El `io` se obtiene de `std.process.Init`: `pub fn main(init: std.process.Init)` → `init.io`, `init.gpa`, `init.arena`.
  Para E/S concurrente usa `std.Io.Threaded.init(gpa, .{}).io()`.
- `std.mem.doNotOptimizeAway` es el equivalente de `black_box`.

Arnés completo, compilado y ejecutado en este repositorio (`core/bench/bigo_bench.zig`):

```zig
fn measure(io: std.Io, samples: []i64, ctx: anytype,
           comptime op: fn (@TypeOf(ctx)) u64) !Stats {
    for (0..3) |_| std.mem.doNotOptimizeAway(op(ctx));   // calentamiento
    for (0..samples.len) |i| {
        const t0 = std.Io.Timestamp.now(io, .boot);
        const r = op(ctx);
        const t1 = std.Io.Timestamp.now(io, .boot);
        std.mem.doNotOptimizeAway(r);
        samples[i] = @intCast(t0.durationTo(t1).nanoseconds);
    }
    std.mem.sort(i64, samples, {}, std.sort.asc(i64));
    return .{ .p50_ns = percentile(samples, 0.50), .p99_ns = percentile(samples, 0.99) };
}
```

Salida real de ese arnés (N = 100 000, 200 iteraciones, ReleaseFast):

```
linearScan O(n)    N=100000   p50=     0.060 ms   p99=     0.087 ms   min=     0.057 ms
hashLookup O(1)    N=100000   p50=     0.000 ms   p99=     0.000 ms   min=     0.000 ms
speedup p50 (n=100000): 2127.8x
```

Léelo bien: el O(n) sobre un array contiguo y vectorizado cuesta 60 µs, no 100 ms. **El
Big-O ordena las candidatas; los milisegundos eligen la siguiente.** Una O(n) de 60 µs
en un frame de 16,67 ms no es un problema, aunque "suene" a O(n).

## Rust

```rust
use std::hint::black_box;
use std::time::Instant;

let t0 = Instant::now();
let r = operacion();
let t1 = Instant::now();
black_box(r);
let ns = t1.duration_since(t0).as_nanos() as u64;
```

- `std::hint::black_box` es el equivalente de `doNotOptimizeAway`.
- Mide con `--release`; en debug los bounds checks y la falta de inlining invalidan la comparación.
- Para datos comparables entre versiones, `criterion` es lo habitual; si no hay dependencia
  externa, el arnés manual con p50/p99 es suficiente y no añade nada al proyecto.

## C++ (ShaderForge)

```cpp
#include <chrono>
const auto t0 = std::chrono::steady_clock::now();
const auto r  = operacion();
const auto t1 = std::chrono::steady_clock::now();
asm volatile("" : : "r,m"(r) : "memory");   // barrera de compilador
const auto ns = std::chrono::duration_cast<std::chrono::nanoseconds>(t1 - t0).count();
```

- `steady_clock`, nunca `system_clock`: el segundo salta con el ajuste de NTP.
- La barrera `asm volatile` evita que el compilador elimine la llamada; `volatile` solo no
  basta.
- Compila el bench con `-O2`/`-O3` y con las mismas flags que el motor; un bench en
  `-O0` mide el compilador, no tu código.

## Qué hacer cuando la función es demasiado rápida para medir

Si una llamada tarda menos que la resolución del reloj (típico < 100 ns), mide **N
iteraciones dentro de una llamada** y divide:

```zig
const t0 = std.Io.Timestamp.now(io, .boot);
for (0..iters) |i| std.mem.doNotOptimizeAway(op(i));
const t1 = std.Io.Timestamp.now(io, .boot);
const per_call = (t0.durationTo(t1).nanoseconds) / iters;
```

Con `iters` suficientemente grande, el ruido de la medición se divide por igual y el
resultado por llamada es estable.

## Qué reportar

    función | archivo:línea | N | plataforma | p50 antes→después | p99 antes→después | O(antes) → O(ahora)

Si no pudiste medir, escribe "hipótesis" en la columna y di qué medirías. Es una
respuesta aceptable; inventar el número no.
