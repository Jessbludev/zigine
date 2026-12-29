# ADR-004: Import de humanoides glTF con skinning, fuera del core

**Estado:** vigente
**Fecha:** 2026-10-16
**Decisores:** Ingeniero Principal + Mavis

## Contexto

El Ingeniero Principal necesita trabajar sobre humanoides. Se recibieron tres modelos **.gltf**
(JSON + `.bin`), no `.glb`, y **con rig real**. tinygltf queda **fuera del core** por decisión
explícita: es soporte, no núcleo. `glb_viewer` se conserva como herramienta de trabajo.

### Lo que dicen los assets (medido, no supuesto)

| | Ariana | Leticia | chica (nueva) |
|---|---|---|---|
| nodos | 119 | 181 | 17 |
| primitivas | 18 | 19 | 16 |
| triángulos | 17.110 | 21.034 | 133.236 |
| **skins** | 7 | 7 | **0** |
| **joints únicos (unión de skins)** | **82** | **132** | 0 |
| joints del skin mayor | 68 | **116** | — |
| materiales | 16 | 17 | 16 |
| texturas | 29 | 30 | 24 |
| **VRAM si se decodifica a RGBA8** | **52,3 MB** | **44,5 MB** | **112,3 MB** |
| animaciones | 0 | 0 | 0 |

El rig es Mixamo-style: `J_Bip_C_Hips`, `J_Sec_L_Bust1`, `J_Bip_L_Hand`, más un rig de pelo con
`HairJoint-<uuid>` (15 en Ariana). Nombres de bipedo y secundario, no genéricos.

Skin4 de Ariana son 68 joints porque incluye cuerpo **y** pelo. Leticia llega a 116.

### El número que manda

**chica se lleva 112,3 MB de VRAM para 133k triángulos.** Tiene 5 texturas de 2048×2048 (80 MB
solo). Ariana, con 17k triángulos, ya son 52 MB. Un escenario con diez personajes carga
**>1 GB solo en texturas**, sin geometría.

Con BC3/DXT5 (4:1) o ASTC 6×6, los tres bajan a 6–14 MB. La diferencia entre 112 MB y 14 MB no
es una optimización: es la diferencia entre que quepa y que no.

## Opciones

1. **glTF en el core.** El engine lee glTF directamente, tinygltf entra por C ABI.
2. **Importador en la herramienta, formato propio en el core.** `zigine-gen import` convierte
   glTF → formato del engine; el runtime no sabe qué es glTF.
3. **Runtime glTF completo** (parser en Zig dentro del core).

## Decisión

**Opción 2.** Motivos, en orden de peso:

- Es lo que pidió el Ingeniero Principal ("no es necesario agregarlo al core").
- El core ya tiene una frontera C ABI (`cpp/drivers`, `cpp/utils`) y un patrón exacto:
  `mesh_loader.cpp` envuelve tinyobjloader. Meter tinygltf ahí **sería** consistente, pero
  entonces el runtime carga una dependencia de 280 KB de cabecera C++ para algo que solo se
  necesita en tiempo de build.
- Un importador en build time permite **transcodificar texturas a formato de GPU**, que es
  imposible de hacer bien en runtime. Ver el número de arriba: es la razón principal.
- El runtime carga un formato optimizado, no uno que hay que interpretar.

## Consecuencias

**Positivas**
- El core no crece en dependencias; `zigine-gen` es donde vive el parsing.
- El `.zmesh` que se genera puede llevar texturas ya en BCn/ASTC.
- Se puede normalizar escala, fusionar materiales y descartar primitivas degeneradas en build time.

**Negativas / Riesgos**
- Hay **dos** formatos de asset en el proyecto (glTF de authoring, `.zmesh` de runtime). Un mapa
  de assets en `MAP.md` debe registrar ambos o se confunden.
- Si más adelante hay que recargar un rig sin recompilar, hace falta un `.zmesh` con skinning
  dinámico. **Hoy no es el caso:** no hay animaciones, así que el esqueleto es estático y puede
  ir horneado.
- El renumerado de joints al fusionar 7 skins es la parte con más riesgo de error silencioso: un
  índice mal remapeado produce deformación incorrecta, no un crash. **Va con test.**

### Detalles de formato que salen de los datos

- **JOINTS_0 como `u16`×4 (8 B)**, no `u8`: Leticia tiene 132 joints y `u8` aguanta hasta 255, pero
  deja 2× de margen justo. `u16` es lo que dice el spec y no cuesta nada a 82–132 joints.
- **WEIGHTS_0 como `u8`×4 normalizado (4 B)**: 4 bytes en vez de 16. Con 133k vértices, `f32`×4
  costaría 8,5 MB de más en GPU por solo este personaje.
- **Vertex pasa de 56 B a 68 B.** 56 B da 1,14 vértices por cache line de 64 B; 68 B empeora el
  fetch del vertex stage. Es un coste real y consciente, no un descuido: sin joints no hay
  personaje animado. Se acepta y se anota.
- **Múltiples skins → una sola tabla de joints.** 7 skins × hasta 116 joints, unión deduplicada:
  82 (Ariana) y 132 (Leticia). Los `JOINTS_0` de cada primitiva se renumeran al índice global.
- **16–17 materiales por personaje = 16–17 draw calls mínimo.** Materiales sin textura se
  fusionan; con textura, decidir atlas o no en el import.

## Qué falta para cerrar este ADR

- Formato `.zmesh` especificado (sección, versionado, y qué pasa si el core lo encuentra con
  versión futura).
- Test que verifique el renumerado de joints: deformar un personaje con una pose conocida y
  comprobar que reproduce la esperada. Un índice mal remapeado no da crash, da figura deformada.
- Decidir si el `.bin` de los `.gltf` (8–10 MB, con texturas dentro) se procesa con stb_image o
  con el decodificador que ya traiga el pipeline de texturas de MCP-Material.

**Revisar si:** llegan animaciones (entonces el esqueleto deja de poder hornearse y el `.zmesh`
necesita skinning en runtime), o si hay que recargar rigs en caliente.
