//
//  DeckDetailView.swift
//  Anko
//
//  Detalle de un mazo: lista de sus tarjetas, agregar/borrar a mano, y el botón
//  para empezar a estudiar.
//

import SwiftUI
import SwiftData

/// Una sesión de estudio a punto de abrirse: el conjunto de tarjetas y el modo.
struct SesionEstudio: Identifiable {
    let id = UUID()
    let cartas: [Card]
    let modo: ModoEstudio
}

struct DeckDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var deck: Deck

    @State private var mostrandoNuevaCarta = false
    @State private var mostrandoRepasoLibre = false
    @State private var eleccionLibre: Int?
    @State private var sesion: SesionEstudio?

    /// Tarjetas ordenadas por fecha de creación (las más nuevas al final).
    private var cartas: [Card] {
        deck.cards.sorted { $0.createdAt < $1.createdAt }
    }

    /// Cuántas tarjetas están pendientes de repaso ahora mismo.
    private var pendientes: [Card] {
        let ahora = Date()
        return deck.cards.filter { $0.dueDate <= ahora }
    }

    var body: some View {
        Group {
            if cartas.isEmpty {
                ContentUnavailableView(
                    "Mazo vacío",
                    systemImage: "square.stack.3d.up.slash",
                    description: Text("Toca + para agregar tu primera tarjeta.")
                )
            } else {
                List {
                    Section {
                        ForEach(cartas) { carta in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(carta.front)
                                    .font(.body)
                                Text(carta.back)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .onDelete(perform: borrarCartas)
                    } header: {
                        Text("\(cartas.count) tarjetas")
                    }
                }
            }
        }
        .navigationTitle(DeckPath.components(deck.name).last ?? deck.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    mostrandoNuevaCarta = true
                } label: {
                    Label("Nueva tarjeta", systemImage: "plus")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button {
                    sesion = SesionEstudio(cartas: pendientes, modo: .programado)
                } label: {
                    Text(pendientes.isEmpty ? "Nada que repasar por hoy" : "Estudiar (\(pendientes.count))")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                }
                .buttonStyle(.borderedProminent)
                .disabled(pendientes.isEmpty)

                // Repaso libre: estudiar aunque no toque, sin afectar el progreso.
                Button {
                    mostrandoRepasoLibre = true
                } label: {
                    Label("Repaso libre", systemImage: "shuffle")
                        .font(.subheadline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.bordered)
                .disabled(cartas.isEmpty)
            }
            .padding()
        }
        .sheet(isPresented: $mostrandoRepasoLibre, onDismiss: iniciarRepasoLibreSiElegido) {
            RepasoLibreView(opciones: opcionesRepasoLibre, total: deck.cards.count) { n in
                eleccionLibre = n
                mostrandoRepasoLibre = false
            }
        }
        .sheet(isPresented: $mostrandoNuevaCarta) {
            NuevaCartaView(deck: deck)
        }
        .fullScreenCover(item: $sesion) { s in
            StudyView(deck: deck, cartasIniciales: s.cartas, modo: s.modo)
        }
    }

    /// Opciones de cantidad para el repaso libre, adaptadas al tamaño del mazo.
    private var opcionesRepasoLibre: [Int] {
        let total = deck.cards.count
        let candidatos = [5, 10, 20, 50].filter { $0 < total }
        return candidatos + [total]   // …y "Todas"
    }

    /// Se llama al cerrar la hoja de repaso libre; si se eligió una opción, abre
    /// la sesión ya con la hoja cerrada (evita conflictos entre presentaciones).
    private func iniciarRepasoLibreSiElegido() {
        guard let n = eleccionLibre else { return }
        eleccionLibre = nil
        sesion = SesionEstudio(cartas: Array(deck.cards.shuffled().prefix(n)), modo: .libre)
    }

    private func borrarCartas(offsets: IndexSet) {
        let aBorrar = offsets.map { cartas[$0] }
        for carta in aBorrar {
            modelContext.delete(carta)
        }
    }
}

/// Hoja de repaso libre: sube desde abajo, con opciones grandes y claras.
private struct RepasoLibreView: View {
    @Environment(\.dismiss) private var dismiss
    let opciones: [Int]
    let total: Int
    let onElegir: (Int) -> Void

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Image(systemName: "shuffle.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.tint)
                Text("Repaso libre")
                    .font(.title2.bold())
                Text("Repasa las tarjetas que quieras sin afectar tu programación.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 28)
            .padding(.horizontal)

            VStack(spacing: 12) {
                ForEach(opciones, id: \.self) { n in
                    Button {
                        onElegir(n)
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: n == total ? "rectangle.stack.fill" : "die.face.5.fill")
                                .font(.title3)
                                .foregroundStyle(.tint)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(n == total ? "Todas" : "\(n) al azar")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(n == total ? "Repasa las \(total) tarjetas del mazo"
                                                : "Una muestra rápida de \(n)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding()
                        .background(Color(.secondarySystemBackground),
                                    in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)

            Spacer(minLength: 0)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// Formulario para crear una tarjeta nueva (anverso y reverso).
private struct NuevaCartaView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let deck: Deck

    @State private var anverso = ""
    @State private var reverso = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Anverso") {
                    TextField("Pregunta", text: $anverso, axis: .vertical)
                }
                Section("Reverso") {
                    TextField("Respuesta", text: $reverso, axis: .vertical)
                }
            }
            .navigationTitle("Nueva tarjeta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { guardar() }
                        .disabled(anversoVacio || reversoVacio)
                }
            }
        }
    }

    private var anversoVacio: Bool {
        anverso.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var reversoVacio: Bool {
        reverso.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func guardar() {
        let carta = Card(
            front: anverso.trimmingCharacters(in: .whitespacesAndNewlines),
            back: reverso.trimmingCharacters(in: .whitespacesAndNewlines),
            deck: deck
        )
        modelContext.insert(carta)
        dismiss()
    }
}
