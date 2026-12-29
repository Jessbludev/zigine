# Catálogo de transformaciones Big-O

Cada entrada: la señal en el código, el Big-O antes/después, el coste que introduce y
lo que puede romper. Están ordenadas por (ganancia)/(coste de comprobación).

## 1. Búsqueda lineal dentro de un bucle → O(n²) → O(n)

- **Señal**: `contains(`, `find(`, `position(`, `index_of(` dentro de un `for`.
- **Fix**: `HashMap`/`BTreeMap` por clave, o índice invertido.
- **Coste**: memoria extra y rehashing; el acceso pasa de O(n) a O(1) esperado.
- **Rompe**: nada funcional, pero el índice debe invalidarse cuando cambia el origen.
- **En este proyecto**: `TreeIndex::find_by_name` (Rust) recorre todos los archivos por
  pulsación; `TreeIndex::by_ext` ya es la versión indexada del mismo patrón.

## 2. `sort` dentro de un bucle → O(n log n · m) → O(n + m)

- **Señal**: `sort_by`, `sort_unstable`, `std::sort` dentro de un bucle.
- **Fix**: ordenar una vez y agrupar (counting sort / radix / bucketing por clave).
- **Coste**: memoria O(n) para los cubos.
- **Rompe**: el orden estable; si el orden importa, usa sort estable por clave.
- **En este proyecto**: `TreeIndex::build` ordena `by_ext` una vez por extensión — bien
  hecho; el patrón a vigilar es repetirlo por frame en el navegador de assets.

## 3. `erase`/`insert` en un vector dentro de un bucle → O(n) por iteración → O(1)

- **Signal**: `Vec::remove`, `erase`, `insert` en la posición variable, `drain`.
- **Fix**: swap-remove + mapa índice→posición.
- **Coste**: se pierde el orden (si el orden es requisito, usa *order-statistic tree*).
- **Rompe**: iteradores invalidated; recorre en orden inverso.
- **Referencia**: `sf::ParticleSoA::kill` (ShaderForge) ya usa swap-remove O(1).

## 4. `clone()` / copia de colección dentro de un bucle → O(n) copia por iteración → O(1) prestamo

- **Señal**: `.clone()`, `.to_owned()`, `memcpy`, `std::copy` sobre colecciones.
- **Fix**: referencias prestadas, `Rc`/`Arc` cuando el valor se comparte, mover en vez de copiar.
- **Coste**: recuento de referencias y posible invalidación si se clona mientras se muta.

## 5. Concatenación de strings en un bucle → O(n²) → O(n)

- **Señal**: `s += ...`, `push_str`, `format!` repetido.
- **Fix**: builder o lista de trozos join al final.
- **Rompe**: ninguno; es la transformation más segura de esta lista.

## 6. Asignación por iteración → O(1) pero presión de allocator

- **Señal**: `vec![...]`, `Vec::new()`, `collect()`, `to_vec()` dentro de un bucle.
- **Fix**: reservar capacidad antes del bucle, arena o pool.
- **Coste**: memoria reservada de más.
- **Por qué importa**: en un hot path la分配 no cuesta O(1) en la práctica — cuesta
  fragmentación, cache misses y pausas del allocator.

## 7. Recorrido de estructura con punteros → O(n) con mala localidad → O(n) contiguo

- **Señal**: listas enlazadas, `Vec<Vec<T>>`, acceso por índice a datos dispersos.
- **Fix**: arrays planos (SoA) e índices planos; en C++/Zig, SIMD 8/16 lanes.
- **Coste**: reindexado al cambiar la topología.
- **Referencia**: `ParticleSoA` y `SpatialHash` de ShaderForge ya son SoA con hash espacial.

## 8. Reordenación o reconstrucción por frame → O(n log n) por frame → O(1) con dirty flag

- **Señal**: `sort`, `rebuild`, `reindex` dentro del bucle de render o de update.
- **Fix**: cachear el resultado y marcarlo sucio solo cuando cambian los datos.
- **Coste**: complexity of invalidation — hay que acertar dónde marcar.

## 9. Glob / búsqueda por patrón → O(files · patterns) → O(files + matches)

- **Señal**: por cada archivo, se evalúa el patrón completo.
- **Fix**: compilar el patrón una vez (trie, regex compilada, autómata) y/o índice por
  extensión + prefijo.
- **Coste**: compilación O(d) amortizada por consulta, que es despreciable frente a files.
- **El caso caro es el comodín `**`**: si el matcher prueba todos los puntos de corte y en
  cada uno reevalúa el resto del patrón, el coste es **combinatorio en el número de `**`**
  (Θ(C(l+k, k)) con l = profundidad de la ruta y k = número de `**`).
- **Arreglo de dos punteros**: compila el patrón a segmentos (`Literal` / `Wild` /
  `DoubleStar`) y casa con un solo par puntero + reanudación, igual que el algoritmo
  `star`/`mark` de los glob de shell: `**` consume una tirada **contigua** de segmentos de
  la ruta y **nunca re-particiona el patrón**. Resultado: **O(d + l) por archivo**, plano en
  k. Es preferible a memoizar los estados fallidos (O(d·l²)) cuando el matcher se puede
  escribir como dos punteros.
- **Rompe**: el matcher anterior puede aceptar patrones que el nuevo rechaza (o al revés).
  Verifica por diferencia sobre todas las combinaciones patrón/ruta, no con ejemplos sueltos.

## 10. Colisión de vecinos → O(n²) → O(n · k)

- **Señal**: comparación de cada partícula con todas las demás.
- **Fix**: hash espacial o grid; k constante.
- **Referencia**: `SpatialHash` de ShaderForge, celda 1D con 27 celdas vecinas.

## 11. Culling / consulta espacial → O(n) lineal → O(log n) con BVH

- **Señal**: recorrido completo de la escena por frame para descartar lo que no se ve.
- **Fix**: BVH o grid, construido en O(n log n) y consultado en O(log n).
- **Rompe**: la reconstrucción cuando la escena cambia; el coste de construcción se
  paga en el frame de la edición.

## 12. Compresión delta / comparación por pares → O(n²) → O(n) con hash de chunks

- **Señal**: comparar cada asset con cada asset para encontrar deltas.
- **Fix**: hash por chunk (BLAKE3, CDC gear hash) y comparación por hash.
- **En este proyecto**: `tamila-b3` y el chunking CDC de `tamila-compressor` ya son la
  base de esto; el O(n²) aparece si se comparan chunks por contenido en vez de por hash.

## 13. Caché LRU con lista → O(n) por acierto → O(1)

- **Señal**: `order.iter().position(...)` para localizar la clave en una deque.
- **Fix**: lista doblemente enlazada intrusiva + `HashMap` clave→nodo.
- **Coste**: un nodo extra por entrada; memcmp del valor pasa a ser O(1) amortizado.
- **En este proyecto**: `ChunkCache::get` (Rust) tiene exactamente este patrón.
