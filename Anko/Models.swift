//
//  Models.swift
//  Anko
//
//  Modelo de datos de la app: un Deck (mazo) tiene muchas Card (tarjetas).
//  Se guardan con SwiftData y persisten entre sesiones.
//

import Foundation
import SwiftData

@Model
final class Deck {
    var name: String
    var createdAt: Date

    // Al borrar un deck, se borran en cascada todas sus tarjetas.
    // `inverse:` conecta esta relación con la propiedad `deck` de Card.
    @Relationship(deleteRule: .cascade, inverse: \Card.deck)
    var cards: [Card]

    init(name: String, createdAt: Date = Date()) {
        self.name = name
        self.createdAt = createdAt
        self.cards = []
    }
}

/// Carpeta creada a mano. Las carpetas normalmente se derivan del nombre de los
/// decks (ver DeckPath), pero una carpeta vacía no tiene decks que la delaten, así
/// que la guardamos aquí para que se vea y se pueda llenar después. `name` es la
/// ruta completa de la carpeta (p. ej. "Français A1" o "Anglais::Grammaire").
@Model
final class FolderMarker {
    var name: String
    var createdAt: Date

    init(name: String, createdAt: Date = Date()) {
        self.name = name
        self.createdAt = createdAt
    }
}

@Model
final class Card {
    var front: String
    var back: String

    // Tarjeta renderizada con su plantilla y CSS (para mostrarla completa, con
    // colores e imágenes). Vacío en tarjetas hechas a mano: entonces se usa el
    // texto plano de front/back. Con valor por defecto para migración automática.
    var frontHTML: String = ""
    var backHTML: String = ""

    var createdAt: Date

    // Campos de la programación SM-2.
    var easeFactor: Double   // arranca en 2.5, mínimo 1.3
    var interval: Int        // días hasta el próximo repaso
    var repetitions: Int     // cuántas veces seguidas se acertó
    var dueDate: Date        // cuándo toca repasar esta tarjeta
    var lastReviewed: Date?  // nil = tarjeta nueva, nunca repasada

    var deck: Deck?

    init(
        front: String,
        back: String,
        frontHTML: String = "",
        backHTML: String = "",
        createdAt: Date = Date(),
        easeFactor: Double = 2.5,
        interval: Int = 0,
        repetitions: Int = 0,
        dueDate: Date = Date(),
        lastReviewed: Date? = nil,
        deck: Deck? = nil
    ) {
        self.front = front
        self.back = back
        self.frontHTML = frontHTML
        self.backHTML = backHTML
        self.createdAt = createdAt
        self.easeFactor = easeFactor
        self.interval = interval
        self.repetitions = repetitions
        self.dueDate = dueDate
        self.lastReviewed = lastReviewed
        self.deck = deck
    }
}
