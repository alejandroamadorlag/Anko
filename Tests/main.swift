//
//  harness.swift
//  Pruebas del parser de .apkg SIN Simulador.
//
//  Se compila con swiftc junto a los archivos puros del parser (MiniZip,
//  AnkiDatabase, HTMLCleaner, AnkiParser). Ver Tests/correr_pruebas.sh.
//

import Foundation

var fallos = 0
func check(_ cond: Bool, _ msg: String) {
    if cond {
        print("  ✅ \(msg)")
    } else {
        print("  ❌ \(msg)")
        fallos += 1
    }
}

let testData = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
func archivo(_ n: String) -> URL { testData.appendingPathComponent(n) }

print("== HTMLCleaner ==")
check(HTMLCleaner.clean("gracias<br>thanks") == "gracias\nthanks", "<br> → salto de línea")
check(HTMLCleaner.clean("chien &amp; chat") == "chien & chat", "&amp; → &")
check(HTMLCleaner.clean("perro [sound:bark.mp3] y <img src=x.png> gato") == "perro y gato",
      "quita [sound:] e <img>")
check(HTMLCleaner.clean("<div>hola</div><div>mundo</div>") == "hola\nmundo", "<div> → líneas")
check(HTMLCleaner.clean("caf&#233;") == "café", "entidad numérica &#233;")

print("== basic.apkg (esquema viejo, col.decks JSON) ==")
do {
    let decks = try AnkiParser.parse(apkgURL: archivo("basic.apkg"))
    check(decks.count == 1, "un deck")
    let d = decks[0]
    check(d.name == "Francés", "nombre del deck es 'Francés' (dio: \(d.name))")
    check(d.cards.count == 3, "tres tarjetas (dio: \(d.cards.count))")
    check(d.cards.contains { $0.front == "bonjour" && $0.back == "hola" }, "bonjour → hola")
    check(d.cards.contains { $0.front == "merci" && $0.back == "gracias\nthanks" }, "merci → gracias\\nthanks")
    check(d.cards.contains { $0.front == "chien & chat" && $0.back == "perro y gato" },
          "HTML/media limpiado en la tercera")
} catch {
    check(false, "no debía lanzar error: \(error)")
}

print("== newschema.apkg (tabla decks aparte) ==")
do {
    let decks = try AnkiParser.parse(apkgURL: archivo("newschema.apkg"))
    check(decks.count == 1 && decks[0].name == "English", "deck 'English' desde tabla decks")
    check(decks[0].cards.count == 2, "dos tarjetas")
} catch {
    check(false, "no debía lanzar error: \(error)")
}

print("== zstd.apkg (debe fallar claro) ==")
do {
    _ = try AnkiParser.parse(apkgURL: archivo("zstd.apkg"))
    check(false, "debía lanzar zstdUnsupported")
} catch let e as ApkgError {
    if case .zstdUnsupported = e { check(true, "lanza zstdUnsupported") }
    else { check(false, "error equivocado: \(e)") }
} catch {
    check(false, "error equivocado: \(error)")
}

print("== noesapkg.bin (no es ZIP) ==")
do {
    _ = try AnkiParser.parse(apkgURL: archivo("noesapkg.bin"))
    check(false, "debía lanzar notAZip")
} catch let e as ApkgError {
    if case .notAZip = e { check(true, "lanza notAZip") }
    else { check(false, "error equivocado: \(e)") }
} catch {
    check(false, "error equivocado: \(error)")
}

print("== DeckPath (carpetas por nombre) ==")
check(DeckPath.components("Français A1 :: Fruits 🍎") == ["Français A1", "Fruits 🍎"],
      "parte por :: y quita espacios")
check(DeckPath.components("Solo") == ["Solo"], "nombre sin carpeta = un nivel")
check(DeckPath.matches("Français A1 :: Fruits", folderPrefix: ["Français A1"]),
      "deck pertenece a la carpeta")
check(!DeckPath.matches("Anglais :: Fruits", folderPrefix: ["Français A1"]),
      "deck de otra carpeta no pertenece")
check(DeckPath.renamingComponent(in: "Français A1 :: Fruits", at: 0, to: "Francés A1")
      == "Francés A1::Fruits", "renombrar la carpeta (nivel 0)")
check(DeckPath.renamingComponent(in: "Français A1 :: Fruits", at: 1, to: "Frutas")
      == "Français A1::Frutas", "renombrar el deck (nivel 1)")

print("== frutas_y_verduras_frances.apkg (deck REAL, render de plantilla) ==")
let real = archivo("frutas_y_verduras_frances.apkg")
if FileManager.default.fileExists(atPath: real.path) {
    do {
        let decks = try AnkiParser.parse(apkgURL: real)
        let todas = decks.flatMap { $0.cards }
        check(todas.count == 47, "47 tarjetas en total (dio: \(todas.count))")

        if let pomme = todas.first(where: { $0.front == "la pomme" }) {
            check(pomme.back.contains("la manzana"), "reverso incluye la traducción 'la manzana'")
            check(pomme.back.contains("les pommes"), "reverso incluye el plural 'les pommes'")
            check(pomme.back.contains("Je mange une pomme"), "reverso incluye la frase de ejemplo")
            check(pomme.backHTML.contains("🇪🇸") && pomme.backHTML.contains("la manzana"),
                  "backHTML trae la sección de español")
            check(pomme.backHTML.contains("<style>") && pomme.backHTML.contains(".word"),
                  "backHTML incluye el CSS de la plantilla")
        } else {
            check(false, "no se encontró la tarjeta 'la pomme'")
        }

        let conImagen = todas.filter { $0.backHTML.contains("data:image/png;base64,") }
        check(!conImagen.isEmpty, "hay tarjetas con imagen incrustada (dio: \(conImagen.count))")
    } catch {
        check(false, "no debía lanzar error: \(error)")
    }
} else {
    print("  (saltada: no está el archivo real en TestData)")
}

print(fallos == 0 ? "\nTODAS LAS PRUEBAS PASARON" : "\n\(fallos) PRUEBA(S) FALLARON")
exit(fallos == 0 ? 0 : 1)
