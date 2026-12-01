//
//  StudyView.swift
//  Anko
//
//  Sesión de estudio. Dos modos:
//   - .programado: repasa las tarjetas que tocan; al calificar aplica SM-2 y
//     guarda la fecha real (ver Scheduler). Cada tarjeta se ve UNA vez por pasada;
//     así los cooldowns cortos (5/10 min) persisten y la tarjeta reaparece después.
//   - .libre: repaso de práctica sobre cualquier conjunto de tarjetas, SIN cambiar
//     su programación (no afecta el progreso). Solo voltear y avanzar.
//
//  Arriba hay barra de progreso y contador "actual / total".
//

import SwiftUI
import SwiftData

enum ModoEstudio {
    case programado
    case libre
}

struct StudyView: View {
    @Environment(\.dismiss) private var dismiss
    let deck: Deck
    let cartasIniciales: [Card]
    let modo: ModoEstudio

    @State private var cola: [Card] = []
    @State private var volteada = false
    @State private var iniciada = false
    @State private var total = 0

    var body: some View {
        NavigationStack {
            Group {
                if let carta = cola.first {
                    VStack(spacing: 0) {
                        ProgressView(value: Double(total - cola.count), total: Double(max(total, 1)))
                            .tint(.green)
                        tarjetaView(carta)
                    }
                } else {
                    finalView
                }
            }
            .navigationTitle(cola.isEmpty ? "" : "\(total - cola.count + 1)/\(total)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "chevron.left") }
                }
            }
        }
        .onAppear(perform: iniciarSesion)
    }

    // MARK: - Pantalla final

    @ViewBuilder
    private var finalView: some View {
        VStack(spacing: 20) {
            ContentUnavailableView(
                "¡Listo!",
                systemImage: "checkmark.circle",
                description: Text("Terminaste este repaso.")
            )
            // Si mientras estudiabas se cumplió el cooldown de algunas, ofrecer seguir.
            if modo == .programado {
                let pendientes = pendientesAhora
                if !pendientes.isEmpty {
                    Button {
                        reiniciar(con: pendientes)
                    } label: {
                        Text("Repasar pendientes (\(pendientes.count))")
                            .font(.headline)
                            .padding(.horizontal)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    @ViewBuilder
    private func tarjetaView(_ carta: Card) -> some View {
        VStack(spacing: 16) {
            contenido(carta)

            if volteada {
                if modo == .programado {
                    botonesCalificacion(carta)
                } else {
                    Button {
                        avanzarLibre()
                    } label: {
                        Text(cola.count > 1 ? "Siguiente" : "Terminar")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                Button {
                    volteada = true
                } label: {
                    Text("Voltear")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
    }

    /// El cuerpo de la tarjeta: HTML renderizado si viene de un .apkg, o texto plano.
    @ViewBuilder
    private func contenido(_ carta: Card) -> some View {
        let html = volteada ? carta.backHTML : carta.frontHTML
        if !html.isEmpty {
            CardWebView(html: html)
        } else {
            ScrollView {
                VStack(spacing: 24) {
                    Text(carta.front)
                        .font(.title2)
                        .multilineTextAlignment(.center)
                    if volteada {
                        Divider()
                        Text(carta.back)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
            }
        }
    }

    private func botonesCalificacion(_ carta: Card) -> some View {
        HStack(spacing: 8) {
            ForEach(Grade.allCases, id: \.rawValue) { grade in
                Button {
                    calificar(carta, con: grade)
                } label: {
                    VStack(spacing: 2) {
                        Text(grade.label)
                            .font(.subheadline.weight(.semibold))
                        Text(Scheduler.preview(grade, for: carta))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                .tint(color(for: grade))
            }
        }
    }

    private func color(for grade: Grade) -> Color {
        switch grade {
        case .again: return .red
        case .hard:  return .orange
        case .good:  return .blue
        case .easy:  return .green
        }
    }

    // MARK: - Lógica

    private var pendientesAhora: [Card] {
        let ahora = Date()
        return deck.cards
            .filter { $0.dueDate <= ahora }
            .sorted { $0.dueDate < $1.dueDate }
    }

    private func iniciarSesion() {
        guard !iniciada else { return }
        iniciada = true
        cola = cartasIniciales
        total = cola.count
    }

    private func reiniciar(con cartas: [Card]) {
        cola = cartas
        total = cartas.count
        volteada = false
    }

    /// Modo programado: aplica SM-2 (guarda fecha real) y pasa a la siguiente.
    /// Cada tarjeta se ve una sola vez en esta pasada.
    private func calificar(_ carta: Card, con grade: Grade) {
        Scheduler.apply(grade, to: carta)
        cola.removeFirst()
        volteada = false
    }

    /// Modo libre: solo avanza, sin tocar la programación.
    private func avanzarLibre() {
        cola.removeFirst()
        volteada = false
    }
}
