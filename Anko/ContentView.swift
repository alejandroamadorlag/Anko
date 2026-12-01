//
//  ContentView.swift
//  Anko
//
//  Pantalla principal: el árbol de carpetas y mazos. Las carpetas se derivan de
//  los nombres jerárquicos al estilo Anki ("Français A1 :: Fruits" → carpeta
//  "Français A1"). Desde aquí se crea, importa, renombra y borra.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Deck.createdAt, order: .reverse) private var decks: [Deck]
    @Query private var carpetasCreadas: [FolderMarker]

    @State private var mostrandoNuevoDeck = false
    @State private var nombreNuevoDeck = ""

    @State private var mostrandoNuevaCarpeta = false
    @State private var nombreNuevaCarpeta = ""

    // Mover un deck a otra carpeta.
    @State private var deckAMover: Deck?

    // Estado de la importación de .apkg.
    @State private var mostrandoImportador = false
    @State private var importando = false
    @State private var mensajeImportacion: String?

    // Renombrar carpeta o deck.
    @State private var mostrandoRenombrar = false
    @State private var nodoARenombrar: DeckNode?
    @State private var nombreEditado = ""

    // Borrar carpeta o deck (con confirmación).
    @State private var nodoABorrar: DeckNode?

    private var bosque: [DeckNode] {
        DeckTree.forest(from: decks, folders: carpetasCreadas.map(\.name))
    }
    private var carpetas: [[String]] { DeckTree.folderPaths(bosque) }

    // Tipo de archivo .apkg. Si el sistema no lo conoce (aún no lo registramos),
    // usamos un tipo dinámico por la extensión.
    private var tipoApkg: UTType {
        UTType(filenameExtension: "apkg") ?? .data
    }

    var body: some View {
        NavigationStack {
            Group {
                if decks.isEmpty {
                    ContentUnavailableView(
                        "Sin mazos",
                        systemImage: "rectangle.stack",
                        description: Text("Toca + para crear un mazo o ⤓ para importar un .apkg.")
                    )
                } else {
                    List {
                        OutlineGroup(bosque, children: \.children) { nodo in
                            fila(nodo)
                        }
                    }
                }
            }
            .navigationTitle("Anko")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        mostrandoImportador = true
                    } label: {
                        Label("Importar .apkg", systemImage: "square.and.arrow.down")
                    }
                    .disabled(importando)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            nombreNuevoDeck = ""
                            mostrandoNuevoDeck = true
                        } label: {
                            Label("Nuevo mazo", systemImage: "rectangle.stack.badge.plus")
                        }
                        Button {
                            nombreNuevaCarpeta = ""
                            mostrandoNuevaCarpeta = true
                        } label: {
                            Label("Nueva carpeta", systemImage: "folder.badge.plus")
                        }
                    } label: {
                        Label("Agregar", systemImage: "plus")
                    }
                }
            }
            .alert("Nuevo mazo", isPresented: $mostrandoNuevoDeck) {
                TextField("Nombre del mazo", text: $nombreNuevoDeck)
                Button("Cancelar", role: .cancel) {}
                Button("Crear") { crearDeck() }
            } message: {
                Text("Para meterlo en una carpeta, usa \"Carpeta :: Mazo\".")
            }
            .alert("Nueva carpeta", isPresented: $mostrandoNuevaCarpeta) {
                TextField("Nombre de la carpeta", text: $nombreNuevaCarpeta)
                Button("Cancelar", role: .cancel) {}
                Button("Crear") { crearCarpeta() }
            } message: {
                Text("Para anidar, usa \"Carpeta :: Subcarpeta\".")
            }
            .sheet(item: $deckAMover) { deck in
                MoverAFolderView(deck: deck, carpetas: carpetas)
            }
            .alert("Cambiar nombre", isPresented: $mostrandoRenombrar) {
                TextField("Nombre", text: $nombreEditado)
                Button("Cancelar", role: .cancel) {}
                Button("Guardar") { aplicarRenombrar() }
            }
            .alert(
                "¿Borrar?",
                isPresented: Binding(
                    get: { nodoABorrar != nil },
                    set: { if !$0 { nodoABorrar = nil } }
                )
            ) {
                Button("Cancelar", role: .cancel) {}
                Button("Borrar", role: .destructive) { confirmarBorrado() }
            } message: {
                Text(mensajeBorrado)
            }
            .fileImporter(
                isPresented: $mostrandoImportador,
                allowedContentTypes: [tipoApkg],
                allowsMultipleSelection: false
            ) { resultado in
                manejarImportacion(resultado)
            }
            .alert(
                "Importación",
                isPresented: Binding(
                    get: { mensajeImportacion != nil },
                    set: { if !$0 { mensajeImportacion = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(mensajeImportacion ?? "")
            }
            .overlay {
                if importando {
                    ProgressView("Importando…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    // MARK: - Filas del árbol

    @ViewBuilder
    private func fila(_ nodo: DeckNode) -> some View {
        if nodo.isFolder {
            FolderRow(nodo: nodo)
                .contextMenu { menu(nodo) }
        } else if let deck = nodo.deck {
            NavigationLink {
                DeckDetailView(deck: deck)
            } label: {
                DeckRow(titulo: nodo.title, deck: deck)
            }
            .contextMenu {
                Button {
                    deckAMover = deck
                } label: {
                    Label("Mover a carpeta", systemImage: "folder")
                }
                menu(nodo)
            }
        }
    }

    @ViewBuilder
    private func menu(_ nodo: DeckNode) -> some View {
        Button {
            nodoARenombrar = nodo
            nombreEditado = nodo.title
            mostrandoRenombrar = true
        } label: {
            Label("Cambiar nombre", systemImage: "pencil")
        }
        Button(role: .destructive) {
            nodoABorrar = nodo
        } label: {
            Label("Borrar", systemImage: "trash")
        }
    }

    // MARK: - Acciones

    private var mensajeBorrado: String {
        guard let nodo = nodoABorrar else { return "" }
        if nodo.isFolder {
            let n = DeckTree.leafDecks(nodo).count
            return "Se borrará la carpeta \"\(nodo.title)\" y sus \(n) mazo(s)."
        }
        return "Se borrará el mazo \"\(nodo.title)\" y todas sus tarjetas."
    }

    private func confirmarBorrado() {
        guard let nodo = nodoABorrar else { return }
        for deck in DeckTree.leafDecks(nodo) {
            modelContext.delete(deck)
        }
        // Si era una carpeta, borrar también su marcador (y los de subcarpetas).
        for marcador in carpetasCreadas where DeckPath.matches(marcador.name, folderPrefix: nodo.path) {
            modelContext.delete(marcador)
        }
        nodoABorrar = nil
    }

    private func aplicarRenombrar() {
        guard let nodo = nodoARenombrar else { return }
        let nuevo = nombreEditado.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nuevo.isEmpty else { return }
        let indice = nodo.path.count - 1
        // Cambia ese nivel del nombre en el deck (hoja) o en todos los decks de
        // la carpeta. Las carpetas viven en los nombres (y en su marcador si es vacía).
        for deck in DeckTree.leafDecks(nodo) {
            deck.name = DeckPath.renamingComponent(in: deck.name, at: indice, to: nuevo)
        }
        for marcador in carpetasCreadas where DeckPath.matches(marcador.name, folderPrefix: nodo.path) {
            marcador.name = DeckPath.renamingComponent(in: marcador.name, at: indice, to: nuevo)
        }
        nodoARenombrar = nil
    }

    private func crearCarpeta() {
        let nombre = DeckPath.join(DeckPath.components(nombreNuevaCarpeta))
        guard !nombre.isEmpty else { return }
        // Evitar duplicar una carpeta que ya existe (por decks o por marcador).
        let yaExiste = carpetas.contains { DeckPath.join($0) == nombre }
            || carpetasCreadas.contains { $0.name == nombre }
        guard !yaExiste else { return }
        modelContext.insert(FolderMarker(name: nombre))
    }

    private func manejarImportacion(_ resultado: Result<[URL], Error>) {
        switch resultado {
        case .failure(let error):
            mensajeImportacion = "No se pudo abrir el archivo: \(error.localizedDescription)"
        case .success(let urls):
            guard let url = urls.first else { return }
            importando = true
            Task {
                do {
                    // Parte pesada fuera del hilo principal.
                    let decks = try await Task.detached(priority: .userInitiated) {
                        try ApkgImporter.parse(url: url)
                    }.value
                    // Guardado en el hilo principal (SwiftData de la vista).
                    let resumen = ApkgImporter.save(decks, into: modelContext)
                    importando = false
                    mensajeImportacion = "Se importaron \(resumen.cardCount) tarjetas en \(resumen.deckCount) mazo(s)."
                } catch let error as ApkgError {
                    importando = false
                    mensajeImportacion = error.description
                } catch {
                    importando = false
                    mensajeImportacion = "Error al importar: \(error.localizedDescription)"
                }
            }
        }
    }

    private func crearDeck() {
        let nombre = nombreNuevoDeck.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nombre.isEmpty else { return }
        modelContext.insert(Deck(name: nombre))
    }
}

/// Fila de una carpeta: icono + nombre + total de pendientes de todos sus mazos.
private struct FolderRow: View {
    let nodo: DeckNode

    var body: some View {
        HStack {
            Image(systemName: "folder.fill")
                .foregroundStyle(.tint)
            Text(nodo.title)
                .font(.headline)
            Spacer()
            let pendientes = DeckTree.dueCount(nodo)
            if pendientes > 0 {
                Badge(numero: pendientes)
            }
        }
    }
}

/// Fila de un mazo: nombre (solo su nivel) + total de tarjetas + pendientes.
private struct DeckRow: View {
    let titulo: String
    let deck: Deck

    private var pendientes: Int {
        let ahora = Date()
        return deck.cards.filter { $0.dueDate <= ahora }.count
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo)
                    .font(.headline)
                Text("\(deck.cards.count) tarjetas")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if pendientes > 0 {
                Badge(numero: pendientes)
            }
        }
    }
}

private struct Badge: View {
    let numero: Int
    var body: some View {
        Text("\(numero)")
            .font(.caption.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.tint, in: Capsule())
            .foregroundStyle(.white)
    }
}

/// Hoja para mover un mazo a otra carpeta (existente, la raíz, o una nueva).
private struct MoverAFolderView: View {
    @Environment(\.dismiss) private var dismiss
    let deck: Deck
    let carpetas: [[String]]

    @State private var nuevaCarpeta = ""

    private var hoja: String { DeckPath.components(deck.name).last ?? deck.name }
    private var carpetaActual: [String] { Array(DeckPath.components(deck.name).dropLast()) }

    var body: some View {
        NavigationStack {
            List {
                Section("Mover a") {
                    Button { mover(a: []) } label: {
                        etiqueta("Raíz (sin carpeta)", sistema: "tray", activa: carpetaActual.isEmpty)
                    }
                    ForEach(carpetas, id: \.self) { path in
                        Button { mover(a: path) } label: {
                            etiqueta(path.joined(separator: " › "),
                                     sistema: "folder",
                                     activa: path == carpetaActual)
                        }
                    }
                }
                Section("Nueva carpeta") {
                    HStack {
                        TextField("Nombre", text: $nuevaCarpeta)
                        Button("Crear y mover") {
                            mover(a: DeckPath.components(nuevaCarpeta))
                        }
                        .disabled(DeckPath.components(nuevaCarpeta).isEmpty)
                    }
                }
            }
            .navigationTitle("Mover “\(hoja)”")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
            }
        }
    }

    private func etiqueta(_ texto: String, sistema: String, activa: Bool) -> some View {
        HStack {
            Label(texto, systemImage: sistema)
            Spacer()
            if activa { Image(systemName: "checkmark").foregroundStyle(.tint) }
        }
    }

    private func mover(a path: [String]) {
        deck.name = DeckPath.join(path + [hoja])
        dismiss()
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Deck.self, Card.self, FolderMarker.self], inMemory: true)
}
