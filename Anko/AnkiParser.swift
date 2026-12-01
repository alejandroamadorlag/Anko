//
//  AnkiParser.swift
//  Anko
//
//  Orquesta la lectura de un .apkg y devuelve structs planos (sin SwiftData):
//  descomprime el ZIP → encuentra la colección SQLite → lee decks/notas/cards →
//  limpia el HTML. La capa de SwiftData (ApkgImporter) toma estos structs y crea
//  los Deck/Card de la app.
//
//  Este archivo NO importa SwiftUI ni SwiftData a propósito: así se puede probar
//  con swiftc en la Mac, sin arrancar el Simulador.
//

import Foundation

// Structs planos y Sendable (solo strings): pueden cruzar de un hilo a otro.
// `front`/`back` son texto plano (para la lista y como respaldo). `frontHTML`/
// `backHTML` traen la tarjeta ya renderizada con su plantilla y CSS, o vacío si
// no se pudo (tarjeta sin tipo de nota reconocible).
struct ParsedCard: Sendable {
    let front: String
    let back: String
    let frontHTML: String
    let backHTML: String
}

struct ParsedDeck: Sendable {
    let name: String
    let cards: [ParsedCard]
}

enum ApkgError: Error, CustomStringConvertible {
    case notAZip
    case noCollection
    case zstdUnsupported
    case database(String)
    case empty
    case underlying(String)

    var description: String {
        switch self {
        case .notAZip:
            return "El archivo no es un .apkg válido (no es un ZIP)."
        case .noCollection:
            return "El .apkg no contiene una colección reconocible."
        case .zstdUnsupported:
            return "Este .apkg usa el formato nuevo comprimido (anki21b/Zstandard), que Anko todavía no soporta. Vuelve a exportarlo desde Anki con la opción de compatibilidad con versiones anteriores."
        case .database(let d):
            return "Error leyendo la base de datos de Anki: \(d)"
        case .empty:
            return "El .apkg no tiene tarjetas para importar."
        case .underlying(let d):
            return d
        }
    }
}

enum AnkiParser {
    /// Lee un .apkg y devuelve los decks con sus tarjetas ya limpias.
    static func parse(apkgURL: URL) throws -> [ParsedDeck] {
        // 1. Descomprimir el ZIP.
        let files: [String: Data]
        do {
            files = try MiniZip.read(url: apkgURL)
        } catch let e as MiniZipError {
            if case .notAZip = e { throw ApkgError.notAZip }
            throw ApkgError.underlying(e.description)
        }

        // 2. Elegir el archivo de colección. Empezamos por el caso común
        //    (SQLite sin comprimir); Zstandard queda para después.
        guard let collection = selectCollection(from: files) else {
            if files["collection.anki21b"] != nil { throw ApkgError.zstdUnsupported }
            throw ApkgError.noCollection
        }

        // 3. sqlite3 necesita un archivo en disco: lo escribimos a un temporal.
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("anko-\(UUID().uuidString).sqlite")
        try collection.write(to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }

        // 4. Leer decks, tipos de nota y tarjetas.
        let db = try AnkiDatabase(path: tmp.path)
        let deckNames = try db.deckNames()
        let noteTypes = try db.noteTypes()
        let rows = try db.cardRows()

        // Mapa de media: nombre real (framboise.png) → bytes, para incrustar imágenes.
        let media = extractMedia(from: files)

        // 5. Agrupar tarjetas por deck, renderizando cada una con su plantilla.
        var cardsByDeck: [Int64: [ParsedCard]] = [:]
        for row in rows {
            let fields = row.flds.components(separatedBy: "\u{1f}")
            let card = buildCard(fields: fields,
                                 noteType: noteTypes[row.mid],
                                 ord: row.ord,
                                 media: media)
            if card.front.isEmpty && card.back.isEmpty { continue }
            cardsByDeck[row.did, default: []].append(card)
        }

        // 6. Construir los ParsedDeck, conservando el nombre real del deck.
        var decks: [ParsedDeck] = []
        for (did, cards) in cardsByDeck where !cards.isEmpty {
            let name = deckNames[did] ?? "Importado"
            decks.append(ParsedDeck(name: name, cards: cards))
        }

        guard !decks.isEmpty else { throw ApkgError.empty }
        // Orden estable por nombre, para que la importación sea predecible.
        return decks.sorted { $0.name < $1.name }
    }

    /// Prefiere el esquema más nuevo sin comprimir, luego el viejo.
    private static func selectCollection(from files: [String: Data]) -> Data? {
        files["collection.anki21"] ?? files["collection.anki2"]
    }

    /// Construye una tarjeta. Si hay tipo de nota con plantilla, la renderiza con
    /// todos sus campos; si no, cae al atajo campo 0 = anverso, campo 1 = reverso.
    private static func buildCard(fields: [String],
                                  noteType: AnkiNoteType?,
                                  ord: Int,
                                  media: [String: Data]) -> ParsedCard {
        if let nt = noteType, ord >= 0, ord < nt.templates.count, !nt.fieldNames.isEmpty {
            let tmpl = nt.templates[ord]
            var mapa: [String: String] = [:]
            for (i, nombre) in nt.fieldNames.enumerated() where i < fields.count {
                mapa[nombre] = fields[i]
            }
            let frenteRaw = AnkiTemplate.render(tmpl.qfmt, fields: mapa, frontSide: nil)
            let reversoRaw = AnkiTemplate.render(tmpl.afmt, fields: mapa, frontSide: frenteRaw)
            return ParsedCard(
                front: HTMLCleaner.clean(frenteRaw),
                back: HTMLCleaner.clean(reversoRaw),
                frontHTML: wrapHTML(frenteRaw, css: nt.css, media: media),
                backHTML: wrapHTML(reversoRaw, css: nt.css, media: media)
            )
        }
        // Respaldo sin plantilla.
        return ParsedCard(
            front: HTMLCleaner.clean(fields.first ?? ""),
            back: HTMLCleaner.clean(fields.count > 1 ? fields[1] : ""),
            frontHTML: "",
            backHTML: ""
        )
    }

    /// Envuelve el HTML de una tarjeta con su CSS y una etiqueta viewport, e
    /// incrusta las imágenes como data: URIs para que sean autocontenidas.
    private static func wrapHTML(_ body: String, css: String, media: [String: Data]) -> String {
        let conImagenes = embedImages(body, media: media)
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>\(css)</style></head>
        <body><div class="card">\(conImagenes)</div></body></html>
        """
    }

    /// Reemplaza los src="archivo.png" por data: URIs con los bytes de la media.
    private static func embedImages(_ html: String, media: [String: Data]) -> String {
        guard !media.isEmpty,
              let regex = try? NSRegularExpression(pattern: "src\\s*=\\s*[\"']([^\"']+)[\"']") else {
            return html
        }
        let ns = html as NSString
        var result = ""
        var last = 0
        for m in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let nombre = ns.substring(with: m.range(at: 1))
            if let data = media[nombre] {
                let mime = mimeType(for: nombre)
                result += "src=\"data:\(mime);base64,\(data.base64EncodedString())\""
            } else {
                result += ns.substring(with: m.range) // dejar tal cual si no está
            }
            last = m.range.location + m.range.length
        }
        result += ns.substring(from: last)
        return result
    }

    /// Invierte el mapa `media` del .apkg (número → nombre real) y lo asocia a los
    /// bytes de cada archivo numérico del ZIP.
    private static func extractMedia(from files: [String: Data]) -> [String: Data] {
        guard let mediaData = files["media"],
              let obj = try? JSONSerialization.jsonObject(with: mediaData) as? [String: String] else {
            return [:] // media nuevo (protobuf) o ausente: sin imágenes por ahora
        }
        var result: [String: Data] = [:]
        for (numero, nombreReal) in obj {
            if let data = files[numero] {
                result[nombreReal] = data
            }
        }
        return result
    }

    private static func mimeType(for name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "svg": return "image/svg+xml"
        default: return "application/octet-stream"
        }
    }
}
