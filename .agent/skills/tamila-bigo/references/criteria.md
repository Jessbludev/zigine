# Qué cuenta como "requiere optimización"

## Presupuestos por subsistema

| Subsistema | Ruta | Presupuesto | Objetivo |
|---|---|---|---|
| Viewport / render | por frame | 16.67 ms a 60 fps | ≤ 6 ms de render en el editor |
| Panels ImGui (15 paneles) | por frame | 4 ms el frame completo del editor | ≤ 1 ms por panel |
| Timeline / curvas | por frame | 16.67 ms | O(1) por cambio de playhead |
| Animación / skinning | por frame | O(bones) por esqueleto | sin reasignación por frame |
| Físicas (Jolt, fixed step) | por paso fijo | 16.67 ms a 60 Hz | determinista |
| Audio (SPSC) | por bloque | O(1) por bloque | sin bloqueo en el hilo de audio |
| Importación / bake | una vez | minutos aceptables | Throughput > latencia |
| VFS / packaging | runtime | O(bytes) al descomprimir | |
| Red / protocolo / MCP | por mensaje | < 10 ms de latencia | |
| Búsqueda en el navegador de assets | por pulsación | < 16 ms (1 frame) | |

Presupuesto de referencia: 60 fps = 16.67 ms, 30 fps = 33.3 ms, 120 fps = 8.33 ms.
El presupuesto se define en la máquina del usuario, no en la de desarrollo.

## Señales estructurales

Estas fuerzan revisión aunque todavía no se sepa el presupuesto:

- Búsqueda lineal (contains, find, position, index_of) dentro de un bucle → O(n²) disfrazado.
- sort dentro de un bucle → O(n log n) por iteración.
- erase/insert/remove sobre un vector dentro de un bucle → desplazamiento O(n) por iteración.
- clone() o una copia de colección completa dentro de un bucle.
- Concatenación de strings dentro de un bucle → O(n²) en ropes.
- collect()/to_vec()/Vec::new() dentro de un bucle → una allocación por iteración.
- Reordenación, ordenamiento o reconstrucción de índices por frame cuando el dato no cambia.
- Recorrido completo de una estructura grande por frame sin nada que la invalide (falta de dirty flag).

## Cuándo NO optimizar

- **Cold path**: indexar, importar, bakear, empaquetar. El usuario espera; el coste se paga una vez.
- **Carga fija**: el resultado no depende de N (un O(1) no necesita "mejora").
- **El presupuesto lo cubre**: si la función cuesta 0.02 ms de un frame de 16.67 ms, tocarla es riesgo sin retorno.
- **El problema no es el algoritmo**: si la escena no cabe en el presupuesto, el arreglo es de diseño de contenido o de calidad visual, no de Big-O.

## La función señalada no es necesariamente el culpable

Cuando el usuario dice "el buscador se congela" y señala una función, el coste puede estar
aguas arriba (un reindexado completo por pulsación) o aguas abajo (un `stat` por archivo
dentro de la función). Antes de optimizar la función señalada, **mide la ruta completa**.

Caso real del proyecto: el filtrado del navegador de assets era blamed sobre `glob` y
`find_by_name`, pero `TreeIndex::build` llamaba a `fs.metadata()` por archivo, y ese
`metadata()` resolvía la ruta componente a componente: **118 000 `lstat` por reindexado**
(171 ms) frente a 20 000 (71 ms) con un `stat` por archivo. 2,4× menos syscalls por
eliminar una llamada, sin tocar ningún matcher.

## Big-O tiene tres dimensiones

Medir solo instrucciones en RAM esconde el coste real. Registra las tres:

| Dimensión | Cómo se mide | Ejemplo |
|---|---|---|
| **Instrucciones** | p50/p99 de la función | 4.3 ms → 0.37 ms por pulsación |
| **Asignaciones** | número de `malloc`/`free` por llamada | 20 001 → 1 alloc por pulsación |
| **I/O** | syscalls y bytes transferidos por llamada | 118 000 → 20 000 `lstat` |

Una función puede no cambiar su Big-O en instrucciones y aun así ser el problema: lo que
cambia es la constante. Y una función con Big-O lineal puede ser intrínsecamente cara si
cada paso hace una syscall.

## Regla de decisión

Si el trabajo pasa el filtro de "hot path" y su coste medido no es despreciable frente a su
presupuesto, entonces la pregunta no es "¿es O(n²)?" sino "¿cuánto de los ms del frame se
va aquí?". La notación ordena las candidatas; los milisegundos eligen la siguiente.
