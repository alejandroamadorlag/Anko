# Anko

App de flashcards estilo Anki, de uso personal, para estudiar francés e inglés.

## Contexto del proyecto

- **Dueño:** Alejandro. Habla español; toda la interfaz de la app y toda la
  comunicación conmigo va en español.
- **Objetivo:** reemplazar Anki Mobile (de paga) con una app propia, instalada
  localmente. No hay planes de publicarla en el App Store.
- **Dispositivo destino:** iPhone 14 Pro Max con iOS 26.5.2.
- **Mac de desarrollo:** MacBook Pro M2 con 8 GB de RAM. Es poca memoria: evita
  levantar el Simulador si no es indispensable, y prefiere compilar sin arrancarlo.
- **Firma:** Apple ID gratuito (Personal Team). Las apps caducan a los 7 días;
  más adelante se resolverá con SideStore. No sugieras el programa de pago de
  Apple ($99/año) como si fuera obligatorio.

## Stack

- SwiftUI + SwiftData (proyecto creado con la plantilla de Xcode, storage SwiftData,
  **sin** CloudKit).
- Carpeta sincronizada de Xcode: los archivos `.swift` que crees dentro de la
  carpeta del target se agregan solos al proyecto. No hace falta tocar el
  `.pbxproj` a mano.
- Todo local. Sin cuentas, sin backend, sin analítica, sin red (salvo lo que
  requiera importar un archivo del sistema de archivos).

## Estado actual

**Hitos 1 y 2 implementados y probados en el iPhone real** (2026-07-23).

- **Hito 1 (base funcional): HECHO.** Decks, tarjetas a mano, sesión de estudio
  con SM-2. Archivos: `Models.swift`, `Scheduler.swift`, `ContentView.swift`,
  `DeckDetailView.swift`, `StudyView.swift`. `Item.swift` borrado.
- **Hito 2 (importar `.apkg`): base HECHA.** Lector de ZIP propio (`MiniZip.swift`,
  sin dependencias), lectura de SQLite con el API C de sqlite3 (`AnkiDatabase.swift`),
  limpieza de HTML (`HTMLCleaner.swift`), parser (`AnkiParser.swift`) e importador a
  SwiftData (`ApkgImporter.swift`). Importa desde dentro de la app (`.fileImporter`)
  y desde Archivos/Safari (tipo `.apkg` registrado en `Info.plist` en la raíz del
  repo). Pruebas sin Simulador en `Tests/` (`bash Tests/correr_pruebas.sh`).
  - **Render de plantillas HECHO:** las tarjetas se renderizan con la plantilla
    `qfmt`/`afmt` del tipo de nota (`AnkiTemplate.swift`), mostrando TODOS los
    campos, y se pintan como HTML+CSS en un `WKWebView` (`CardWebView.swift`), igual
    que Anki. Las imágenes del `.apkg` se incrustan como data: URIs. El texto plano
    de `front`/`back` se conserva para la lista y para tarjetas hechas a mano.
  - Limitaciones vigentes: solo SQLite sin comprimir (si es `.anki21b`/Zstandard
    falla con mensaje claro); plantillas nuevas en protobuf (esquema `notetypes`)
    aún no soportadas → esas caen al atajo campo 0/1; el audio (`[sound:]`) se quita.

- **Carpetas (jerarquía de decks) HECHO.** Los nombres tipo Anki
  "Français A1 :: Fruits" se muestran como carpeta "Français A1" con el mazo
  adentro. Se derivan del nombre (separador `::`), sin entidad Folder ni migración
  (`DeckPath.swift` = lógica de nombres pura y probada; `DeckTree.swift` arma el
  árbol; la lista usa `OutlineGroup`). Mantener presionado un mazo o carpeta abre
  "Cambiar nombre" (✏️) y "Borrar". Renombrar una carpeta reescribe ese nivel en
  todos sus mazos. El menú "＋" crea **Nuevo mazo** o **Nueva carpeta**; una carpeta
  vacía se persiste con `FolderMarker` (modelo aparte) para que se vea sin decks.
  Un mazo se puede **Mover a carpeta** (existente, raíz o nueva) desde su menú.
- **Ícono de la app HECHO.** `Assets.xcassets/AppIcon.appiconset` con variantes
  clara/oscura/tintada (cambia según el tema de iOS).
- **Sesión de estudio mejorada HECHO.** Barra de progreso + contador "actual/total"
  arriba; cada botón muestra cuándo reaparece la tarjeta. Para eso el planificador
  (`Scheduler.swift`) se **actualizó**: ya NO es el SM-2 congelado del Hito 1, ahora
  tiene pasos de aprendizaje (Otra vez 5 min → Difícil 10 min) e intervalos distintos
  por botón (Bien/Fácil gradúan a días). Sigue sin ser FSRS (eso es el Hito 3).
  `Scheduler.outcome(...)` es puro (no toca `Card`) y calcula el resultado; `apply`
  lo aplica y `preview` da el texto del botón.
- **Cooldowns que sí persisten + repaso libre HECHO.** La sesión (`StudyView`) ahora
  es de **una sola pasada**: cada tarjeta se ve una vez, se guarda su fecha real y
  sale de la sesión (antes se re-encolaba hasta graduarla, lo que pisaba los pasos
  de 5/10 min → por eso las difíciles no reaparecían). `StudyView` recibe
  `cartasIniciales` + `modo` (`ModoEstudio.programado`/`.libre`). El **repaso libre**
  (`DeckDetailView`, "Repaso libre": todas o N al azar) repasa sin tocar la
  programación. La pantalla final ofrece "Repasar pendientes (N)" si algún cooldown
  se cumplió durante la sesión.

Nota de entorno: en la Mac de Alejandro el simulador para compilar es **iPhone 17**
(la serie iPhone 16 no está instalada), aunque el dispositivo destino real sea el
iPhone 14 Pro Max.

---

## Hito 1 — Base funcional (HECHO)

Que la app sirva para estudiar aunque sea con tarjetas escritas a mano:

- Lista de decks; crear y borrar decks.
- Detalle de un deck: ver sus tarjetas, agregarlas y borrarlas a mano.
- Sesión de estudio: mostrar el anverso, voltear, calificar.
- Todo persiste entre sesiones con SwiftData.

Archivos sugeridos: `Models.swift`, `ContentView.swift` (reemplazar el de la
plantilla), `DeckDetailView.swift`, `StudyView.swift`, y ajustar `AnkoApp.swift`
para registrar el `ModelContainer` con `Deck` y `Card`.

`Item.swift` es de la plantilla y hay que borrarlo.

### Modelo de datos

```swift
@Model final class Deck {
    var name: String
    var createdAt: Date
    @Relationship(deleteRule: .cascade, inverse: \Card.deck) var cards: [Card]
}

@Model final class Card {
    var front: String
    var back: String
    var createdAt: Date
    var easeFactor: Double   // arranca en 2.5, mínimo 1.3
    var interval: Int        // días
    var repetitions: Int
    var dueDate: Date
    var lastReviewed: Date?  // nil = tarjeta nueva
    var deck: Deck?
}
```

### Programación (SM-2)

Cuatro calificaciones: Otra vez (0), Difícil (3), Bien (4), Fácil (5).
"Otra vez" reinicia `repetitions` y reprograma a un minuto; la tarjeta vuelve al
final de la cola de la sesión actual. El resto usa la fórmula clásica de SM-2.

Limitaciones aceptadas a propósito en este hito: no habrá límite diario de
tarjetas nuevas, ni pasos de aprendizaje (1 min → 10 min), y el intervalo no
varía entre Difícil/Bien/Fácil en el mismo repaso (solo cambia el factor de
facilidad). Eso se corrige en el Hito 3 al migrar a FSRS. No te adelantes.

---

## Hito 2 — Importar archivos `.apkg` (la función más importante de la app) (BASE HECHA)

Esta es la razón de ser del proyecto. Alejandro quiere pedir un mazo de
vocabulario, recibir un `.apkg`, descargarlo en el iPhone e importarlo en Anko.

### Formato del `.apkg`

Un `.apkg` es un archivo **ZIP**. Adentro trae:

- Un archivo `meta` que indica la versión del paquete.
- La colección, en alguna de estas variantes:
  - `collection.anki2` — SQLite plano (esquema viejo).
  - `collection.anki21` — SQLite plano (esquema más nuevo).
  - `collection.anki21b` — SQLite comprimido con **Zstandard**.
- Un archivo `media`: mapa de nombres. En exports viejos es JSON
  (`{"0": "audio.mp3", "1": "foto.jpg"}`); en los nuevos es protobuf.
- Los archivos de media guardados con nombres numéricos (`0`, `1`, `2`, …).

Tablas relevantes del SQLite:

- `notes`: `id`, `guid`, `mid` (id del tipo de nota), `tags`, `flds`.
  **`flds` trae todos los campos concatenados con el separador `0x1f`** (unidad de
  separación). Hay que partir por ese byte.
- `cards`: `id`, `nid` (nota), `did` (deck), `ord` (qué plantilla del tipo de nota),
  `type`, `queue`, `due`, `ivl`, `factor`, `reps`, `lapses`.
- `col`: fila única. En el esquema viejo trae los JSON de `models` (tipos de nota,
  con las plantillas `qfmt`/`afmt` y los nombres de los campos) y `decks`.
  En esquemas nuevos hay tablas `notetypes`, `fields`, `templates`, `decks` aparte.

### Estrategia sugerida

1. **Empieza por el caso común**: SQLite sin comprimir (`collection.anki21` y si no,
   `collection.anki2`). Deja Zstandard para después y, si te topas con
   `collection.anki21b`, falla con un mensaje claro en vez de romperte.
2. Para leer SQLite, **usa la API C de `sqlite3`, que ya viene en iOS** — no metas
   una dependencia si no hace falta. Para el ZIP sí conviene una: ZIPFoundation
   vía Swift Package Manager.
3. Resolver anverso y reverso: lo correcto es tomar la plantilla `qfmt`/`afmt` del
   tipo de nota y sustituir los `{{Campo}}` con los valores de `flds`. Un primer
   paso aceptable es usar el campo 0 como anverso y el 1 como reverso, pero deja
   claro en el código que es una simplificación.
4. Limpia el HTML de los campos (vienen con `<br>`, `<div>`, `&nbsp;`, etc.).
5. Preserva el **nombre del deck** del archivo para crear el `Deck` en Anko.
6. El progreso de estudio del archivo original puede ignorarse: al importar,
   las tarjetas entran como nuevas. Si es fácil mapear `ivl`/`factor`/`due` a
   nuestro modelo SM-2, mejor, pero no es obligatorio.
7. El media (imágenes/audio) puede quedar para el Hito 3. Si un campo trae
   `<img>` o `[sound:...]`, por ahora quítalo del texto.

### Integración con iOS

- Declarar el tipo de documento en el target para que Anko aparezca al abrir un
  `.apkg` desde Archivos, Safari o la hoja de compartir: un *Imported Type
  Identifier* con extensión `apkg` más la entrada correspondiente en
  `CFBundleDocumentTypes`.
- Importar también desde dentro de la app con `.fileImporter`.
- Al leer un archivo fuera del sandbox, usar
  `startAccessingSecurityScopedResource()` / `stopAccessingSecurityScopedResource()`.
- La importación puede tardar con mazos grandes: hazla fuera del hilo principal y
  muestra progreso. iOS mata la app si bloquea el arranque o la interfaz.

### Cómo probar sin depender del iPhone

No hay un `.apkg` de prueba en el repo. Genera uno tú mismo con un script de
Python (construye el ZIP y el SQLite a mano, o usa `genanki` si está disponible)
y guárdalo en una carpeta `TestData/`. Escribe pruebas del parser que corran sin
levantar el Simulador.

---

## Hito 3 — Pulido (después)

- Estadísticas: racha, tarjetas por día, distribución de intervalos.
- Media: imágenes y audio en las tarjetas.
- Límite diario de tarjetas nuevas y pasos de aprendizaje.
- Migrar de SM-2 a **FSRS**.
- Exportar a `.apkg` (opcional).

---

## Cómo trabajar conmigo

- Explica en español y sin dar por hecho que sé de Swift o de iOS. Soy nuevo en esto.
- Compila tú mismo y arregla tus propios errores antes de pedirme nada. Ejemplo:
  ```
  xcodebuild -project Anko.xcodeproj -scheme Anko \
    -destination 'platform=iOS Simulator,name=iPhone 16' build
  ```
  (compila sin arrancar el Simulador; agrega `-allowProvisioningUpdates` si la
  firma se queja).
- Avanza de a un pedazo entendible a la vez y dime qué cambiaste y por qué.
- Cuando algo dependa de mí (darle ▶️ en Xcode, confiar en el perfil de
  desarrollador, probar la app con el dedo, conseguir un `.apkg` real), dímelo
  claramente en lugar de asumirlo.
- Si una decisión tiene un costo o una limitación real, dímelo de frente. Prefiero
  saberlo antes que descubrirlo después.
