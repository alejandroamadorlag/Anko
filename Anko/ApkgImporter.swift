//
//  ApkgImporter.swift
//  Anko
//
//  Puente entre el parser puro (AnkiParser) y SwiftData. Separa el trabajo pesado
//  (descomprimir + leer SQLite) del guardado, para poder hacer el primero fuera
//  del hilo principal y no congelar la interfaz con mazos grandes.
//

import Foundation
import SwiftData

enum ApkgImporter {
    /// Resultado de una importación, para avisarle al usuario.
    struct Summary {
        let deckCount: Int
        let cardCount: Int
    }

    /// Parte pesada y pura: se puede llamar desde un hilo de fondo.
    /// Maneja el acceso al archivo fuera del sandbox (security-scoped).
    static func parse(url: URL) throws -> [ParsedDeck] {
        let needsStop = url.startAccessingSecurityScopedResource()
        defer { if needsStop { url.stopAccessingSecurityScopedResource() } }
        return try AnkiParser.parse(apkgURL: url)
    }

    /// Guarda los decks parseados en SwiftData. Debe correr en el hilo principal
    /// (usa el ModelContext de la vista). Las tarjetas entran como nuevas.
    @MainActor
    static func save(_ decks: [ParsedDeck], into context: ModelContext) -> Summary {
        var cardCount = 0
        for parsed in decks {
            let deck = Deck(name: parsed.name)
            context.insert(deck)
            for pc in parsed.cards {
                let card = Card(
                    front: pc.front,
                    back: pc.back,
                    frontHTML: pc.frontHTML,
                    backHTML: pc.backHTML,
                    deck: deck
                )
                context.insert(card)
                cardCount += 1
            }
        }
        return Summary(deckCount: decks.count, cardCount: cardCount)
    }
}
