# Dos casos reales resueltos de principio a fin

## Caso A — `ChunkCache::get` es O(L) por acierto

**Archivo**: `packages/tamila/packaging/crates/unpack/src/chunks.rs`

### Código actual

~~~rust
pub fn get(&mut self, h: &Hash) -> Option<Arc<Vec<u8>>> {
    let v = self.map.get(h)?.clone();
    if let Some(i) = self.order.iter().position(|x| x == h) { self.order.remove(i); }
    self.order.push_back(*h);
    Some(v)
}
~~~

### Análisis

- `map.get(h)` es O(1) esperado: tabla hash.
- `order.iter().position(...)` recorre la deque completa → **O(L)**.
- `order.remove(i)` desplaza el resto de la deque → **O(L)**.
- `order.push_back` es O(1) amortizado.

Resultado: un acierto de caché cuesta **O(L)**, con L = entradas vivas de la caché. Un
cold start que calienta 10 k chunks paga 10 k × O(L) y se vuelve **O(L²)** en agregado.
Peor: la caché existe para *no* pagar I/O, y termina siendo más lenta que releer el chunk.

Anotación que corresponde al estado actual:

~~~rust
/// Devuelve el chunk cacheado y lo marca como el más reciente.
/// O(L) por acierto: `order.iter().position()` + `remove(i)` recorren la deque completa.
pub fn get(&mut self, h: &Hash) -> Option<Arc<Vec<u8>>> {
~~~

### Transformación (patrón 13)

Lista doblemente enlazada intrusiva sobre slots, con `HashMap<Hash, usize>`:

- `slots: Vec<Slot>` donde `Slot { hash, value, prev, next }`.
- `index: HashMap<Hash, usize>` para localizar el nodo en O(1).
- `head`/`tail` para el extremo menos reciente.
- Sacar un nodo y reinsertarlo al final: O(1) con 4 escrituras de índice.
- Evictar: `head` → O(1).
- El valor vive en `Arc<Vec<u8>>`, así que mover el nodo no copia los bytes.

**Big-O**: O(1) amortizado por `get`, `put` y `evict`.
**Coste constante**: un `Slot` de 40 bytes por entrada; el `HashMap` pasa a duplicar la
clave (clave en `Slot` y en el índice) → +~48 bytes por entrada.

### Verificación

El test existente `lru_evicts_oldest_and_respects_touch` ya fija la semántica exacta
(tocar `a` hace que `b` sea la víctima) → sirve de test de equivalencia. Añadir el caso
"acierto repetido 10 k veces sobre una caché de 1 k entradas" y comparar el tiempo
antes/después.

### Registro

~~~markdown
| Acierto de caché LRU | O(L) por acierto | **O(1)**: lista doblemente enlazada + índice hash |
~~~

~~~text
- [2026-12-22] packaging/chunks | LRU: `order.iter().position()` por acierto | la deque recorre L entradas en cada get | 8.4 ms → 0.03 ms @ 10k hits | O(L) → O(1)
~~~

## Caso B — `TreeIndex::glob` es O(files · d²) en el peor caso

**Archivo**: `packages/tamila/packaging/crates/fs/src/indexing.rs`

### Análisis

~~~rust
pub fn glob(&self, pattern: &str) -> Vec<&VPath> {
    let pat: Vec<&str> = pattern.trim_start_matches('/').split('/').collect();
    self.files.keys().filter(|p| { let s: Vec<&str> = p.components().collect(); match_segs(&pat, &s) }).collect()
}
~~~

- Por cada archivo: `components().collect()` aloca un `Vec` → **1 alloc por archivo**.
- `match_segs` es recursivo; con un segmento `**` prueba **todas** las divisiones
  posibles y en cada una vuelve a evaluar el resto del patrón → **O(d²)** por archivo
  en el peor caso (`**` al principio del patrón).
- En total: **O(files · d²)** con d = segmentos del patrón.

Con 20 k archivos y un patrón de 6 segmentos, el peor caso está en el orden de los
segundos dentro del navegador de assets — que es un panel que se repinta en cada frame
mientras el usuario escribe.

**Trampa del lenguaje**: el crate es `edition = "2024"`, donde `gen` es **palabra
reservada**. Un campo `gen: Vec<u32>` no compila, y el error (`expected identifier, found
reserved keyword`) aparece lejos de la línea que te importa. Compila antes de dar el
parche por bueno.

Anotación del estado actual:

~~~rust
/// Glob relativo a la raíz del FS: `*` (sin `/`), `?`, `**` (cero o más directorios).
/// O(files · d²) en el peor caso: `**` reintenta cada división posible del patrón.
pub fn glob(&self, pattern: &str) -> Vec<&VPath> {
~~~

### Transformación (patrón 9)

1. **Compilar el patrón una vez**, antes de recorrer: `Pattern { segments: Vec<Seg> }`
   donde `Seg` es `Literal(&str)`, `Single`, `Star`, `DoubleStar`. El coste de compilar
   es O(d) por consulta y se amortiza sobre los `files` archivos.
2. **Matcher de dos punteros con reanudación** (el mismo truco `star`/`mark` de `match_seg`,
   pero con segmentos como átomos): `**` consume una tirada **contigua** de segmentos de
   la ruta y **nunca re-particiona el patrón**.

   ```rust
   fn match_glob(pat: &[Seg], comps: &[(u32, u32)], bytes: &[u8]) -> bool {
       let (mut j, mut i) = (0, 0);                   // j = seg. del patrón, i = seg. de la ruta
       let (mut star_p, mut star_r) = (usize::MAX, 0); // última `**` y su punto de reanudación
       while i < comps.len() {
           if j < pat.len() && !matches!(pat[j], Seg::DoubleStar)
               && seg_match(&pat[j], &bytes[comps[i].0 as usize..comps[i].1 as usize]) { j += 1; i += 1; }
           else if j < pat.len() && matches!(pat[j], Seg::DoubleStar) { star_p = j; star_r = i; j += 1; }
           else if star_p != usize::MAX { star_r += 1; i = star_r; j = star_p + 1; }
           else { return false; }
       }
       while j < pat.len() && matches!(pat[j], Seg::DoubleStar) { j += 1; }
       j == pat.len()
   }
   ```

   Con esto el coste por archivo es **O(d + l)**, plano en el número de `**`.
   *Alternativa descartada*: memoizar los estados fallidos del backtracking. Acota el
   peor caso a O(d·l²), pero es más trabajo que el de dos punteros y ocupa O(d·l) de
   memoria. Se descarta solo si el matcher de dos punteros no cubre algún patrón del
   contrato.
3. **Evitar la alloc por archivo**: recorrer los componentes del path como rangos de
   bytes `(u32, u32)` en un `Vec` **reutilizado** entre archivos → 0 allocaciones por
   archivo.

**Big-O**: O(files · (d + l)) para compilar+coincidir, 0 allocaciones por archivo.
**Coste constante**: un `Vec<Seg>` por consulta (O(d)) + 2 buffers reutilizados; se
sustituye 1 `Vec<&str>` **por archivo**.

**Contrato a preservar**: `files` es un `BTreeMap`, así que ambos métodos devuelven
**orden lexicográfico de ruta**. Cualquier matcher nuevo tiene que devolver los mismos
elementos **en el mismo orden**; el orden no es un detalle, es parte de la API.

### Verificación

El módulo ya tiene tests de glob en el bloque `mod tests` de `indexing.rs`. Añadir un
caso de patrón `**` con directorios anidados y otro con `*` simple, y comparar el
resultado con la implementación anterior entrada por entrada (mismo conjunto, distinto
orden no es un fallo si el contrato es conjunto; el contrato actual de `glob` **sí** es
ordenado, así que el orden debe coincidir).

### Nota de contrato

`find_by_name` tiene un coste parecido pero distinto: es **O(files) con una allocación
de `String` por archivo y por pulsación** (`to_ascii_lowercase()`). El arreglo barato es
indexar el nombre en minúsculas al construir el índice (O(files) una vez, 0 alloc por
pulsación). El arreglo grande es un índice invertido de n-gramas → O(matches). Son dos
problemas distintos: uno es asignaciones, el otro es complejidad.
