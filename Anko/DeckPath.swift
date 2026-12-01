//
//  DeckPath.swift
//  Anko
//
//  Utilidades para manejar los nombres jerárquicos de los decks al estilo Anki:
//  "Français A1 :: Fruits et Légumes" son en realidad una carpeta "Français A1"
//  con un deck "Fruits et Légumes" adentro. El separador de Anki es "::" (los
//  espacios alrededor se ignoran).
//
//  Puro (solo Foundation): así la lógica de renombrar —la más delicada— se puede
//  probar con swiftc, sin Simulador.
//

import Foundation

enum DeckPath {
    static let separator = "::"

    /// Parte un nombre completo en sus niveles, ya sin espacios sobrantes.
    /// "Français A1 :: Fruits 🍎" → ["Français A1", "Fruits 🍎"]
    static func components(_ name: String) -> [String] {
        name.components(separatedBy: separator)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Une niveles en un nombre completo con el separador canónico.
    static func join(_ comps: [String]) -> String {
        comps.joined(separator: separator)
    }

    /// ¿`name` está dentro de la carpeta `folder` (o es exactamente ella)?
    /// Sirve para saber a qué decks afecta renombrar una carpeta.
    static func matches(_ name: String, folderPrefix folder: [String]) -> Bool {
        guard !folder.isEmpty else { return false }
        let comps = components(name)
        guard comps.count >= folder.count else { return false }
        return Array(comps.prefix(folder.count)) == folder
    }

    /// Devuelve el nombre con el nivel en `index` cambiado a `newValue`.
    /// Renombrar un deck = cambiar su último nivel; renombrar una carpeta a
    /// profundidad d = cambiar el nivel d-1 en cada deck que contiene.
    static func renamingComponent(in name: String, at index: Int, to newValue: String) -> String {
        var comps = components(name)
        guard index >= 0, index < comps.count else { return name }
        comps[index] = newValue.trimmingCharacters(in: .whitespaces)
        return join(comps)
    }
}
