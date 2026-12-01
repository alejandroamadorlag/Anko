//
//  DeckTree.swift
//  Anko
//
//  Construye el árbol de carpetas/decks a partir de los nombres jerárquicos
//  (ver DeckPath). Un nodo con hijos es una carpeta; un nodo hoja es un deck.
//

import Foundation

struct DeckNode: Identifiable {
    let id: String            // ruta completa: identificador estable
    let title: String         // nivel para mostrar, p. ej. "Fruits et Légumes 🍎🥕"
    let path: [String]        // niveles desde la raíz hasta aquí
    let deck: Deck?           // el Deck si este nodo es una hoja
    var children: [DeckNode]? // nil = hoja (deck); con valor = carpeta

    var isFolder: Bool { children != nil }
}

enum DeckTree {
    /// Arma el bosque (nivel superior). `folders` son rutas de carpetas creadas a
    /// mano que deben mostrarse aunque estén vacías.
    static func forest(from decks: [Deck], folders: [String] = []) -> [DeckNode] {
        let root = Mutable(title: "", path: [])

        for deck in decks {
            let comps = DeckPath.components(deck.name)
            guard !comps.isEmpty else { continue }
            let node = descend(root, comps)
            node.deck = deck
        }

        // Carpetas vacías creadas a mano: aseguran que el nodo exista como carpeta.
        for folder in folders {
            let comps = DeckPath.components(folder)
            guard !comps.isEmpty else { continue }
            let node = descend(root, comps)
            node.isFolder = true
        }

        return root.children.map { $0.toNode() }.sorted { $0.title < $1.title }
    }

    /// Todas las rutas de carpeta existentes (para el selector de "mover a").
    static func folderPaths(_ forest: [DeckNode]) -> [[String]] {
        var result: [[String]] = []
        func recorrer(_ nodos: [DeckNode]) {
            for n in nodos where n.isFolder {
                result.append(n.path)
                recorrer(n.children ?? [])
            }
        }
        recorrer(forest)
        return result.sorted { DeckPath.join($0) < DeckPath.join($1) }
    }

    /// Baja por el árbol creando los nodos intermedios que falten. Cada nivel
    /// intermedio es una carpeta.
    private static func descend(_ root: Mutable, _ comps: [String]) -> Mutable {
        var node = root
        var acumulada: [String] = []
        for (i, comp) in comps.enumerated() {
            acumulada.append(comp)
            let hijo = node.children.first { $0.title == comp } ?? {
                let nuevo = Mutable(title: comp, path: acumulada)
                node.children.append(nuevo)
                return nuevo
            }()
            if i < comps.count - 1 { hijo.isFolder = true } // los intermedios son carpetas
            node = hijo
        }
        return node
    }

    /// Todos los decks (hojas) que cuelgan de un nodo, incluido él si es deck.
    static func leafDecks(_ node: DeckNode) -> [Deck] {
        if let children = node.children {
            return children.flatMap { leafDecks($0) }
        }
        return node.deck.map { [$0] } ?? []
    }

    /// Cuántas tarjetas están pendientes de repaso bajo este nodo.
    static func dueCount(_ node: DeckNode) -> Int {
        let ahora = Date()
        return leafDecks(node).reduce(0) { total, deck in
            total + deck.cards.filter { $0.dueDate <= ahora }.count
        }
    }

    // Tipo auxiliar mutable para construir el árbol cómodamente.
    private final class Mutable {
        let title: String
        let path: [String]
        var deck: Deck?
        var isFolder = false          // carpeta vacía marcada a mano
        var children: [Mutable] = []

        init(title: String, path: [String]) {
            self.title = title
            self.path = path
        }

        func toNode() -> DeckNode {
            let esCarpeta = isFolder || !children.isEmpty
            let hijos = esCarpeta
                ? children.map { $0.toNode() }.sorted { $0.title < $1.title }
                : nil
            return DeckNode(id: DeckPath.join(path),
                            title: title,
                            path: path,
                            deck: deck,
                            children: hijos)
        }
    }
}
