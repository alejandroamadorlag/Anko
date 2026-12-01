# Anko

App de flashcards para iOS (SwiftUI + SwiftData) con repetición espaciada, pensada
para estudiar idiomas. Su característica principal es **importar mazos `.apkg` de
Anki** y mostrarlos con el mismo formato (plantillas, colores e imágenes).

## Funciones

- **Mazos y carpetas**: organiza los mazos en carpetas (jerarquía estilo Anki con
  `::`), crear/renombrar/mover/borrar.
- **Importar `.apkg`**: lector de ZIP propio (sin dependencias) + lectura del SQLite
  de Anki. Renderiza las tarjetas con su plantilla `qfmt`/`afmt` en un `WKWebView`,
  e incrusta las imágenes del paquete.
- **Estudio**: sesión con barra de progreso, contador, y botones que muestran cuándo
  reaparecerá la tarjeta. Planificador tipo SM-2 con pasos de aprendizaje.
- **Repaso libre**: repasar cualquier tarjeta sin afectar la programación.

Todo es local: sin cuentas, sin backend, sin red (salvo abrir un archivo del
sistema).

## Compilar

Proyecto de Xcode estándar. Abre `Anko.xcodeproj` y compila sobre un iPhone o el
Simulador. También:

```bash
xcodebuild -project Anko.xcodeproj -scheme Anko \
  -destination 'platform=iOS Simulator,name=iPhone 17' build
```

## Pruebas (sin Simulador)

La lógica de parseo (ZIP, SQLite, plantillas, HTML, nombres de carpetas) se prueba
compilando con `swiftc` en la Mac, sin arrancar el Simulador:

```bash
bash Tests/correr_pruebas.sh
```

El script genera mazos `.apkg` de prueba sintéticos con Python y verifica el parser.

## Estado

Funciones base completas (mazos, importación, estudio, carpetas). Pendiente:
estadísticas, audio, y migrar el planificador a FSRS. Ver `CLAUDE.md` para el
detalle de arquitectura y decisiones.

## Licencia

MIT — ver [LICENSE](LICENSE).
