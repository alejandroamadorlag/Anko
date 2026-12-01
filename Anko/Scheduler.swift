//
//  Scheduler.swift
//  Anko
//
//  Repetición espaciada al estilo SM-2 con pasos de aprendizaje y opciones
//  diferenciadas (Otra vez / Difícil / Bien / Fácil dan tiempos distintos), para
//  poder mostrar en cada botón cuándo volverá a aparecer la tarjeta.
//
//  No es FSRS todavía (eso es el Hito 3), pero ya se acerca al comportamiento de
//  Anki: tarjetas nuevas pasan por pasos cortos (5 min → 10 min) antes de
//  "graduarse" a días; las que ya son de repaso crecen según el factor de facilidad.
//

import Foundation

/// Calificaciones. El valor crudo es la "calidad" (q) de SM-2.
enum Grade: Int, CaseIterable {
    case again = 0   // Otra vez
    case hard = 3    // Difícil
    case good = 4    // Bien
    case easy = 5    // Fácil

    var label: String {
        switch self {
        case .again: return "Otra vez"
        case .hard:  return "Difícil"
        case .good:  return "Bien"
        case .easy:  return "Fácil"
        }
    }
}

enum Scheduler {
    static let minimumEaseFactor: Double = 1.3

    // Pasos de aprendizaje (en segundos) para tarjetas nuevas / reaprendiendo.
    private static let againStep: TimeInterval = 5 * 60    // 5 min
    private static let hardStep: TimeInterval = 10 * 60    // 10 min
    private static let graduatingDays = 1                  // "Bien" gradúa a 1 día
    private static let easyDays = 4                        // "Fácil" gradúa a 4 días

    /// Resultado de calificar, sin tocar la tarjeta. Sirve tanto para aplicar el
    /// cambio como para previsualizar el tiempo en el botón.
    struct Outcome {
        let dueIn: TimeInterval   // segundos hasta el próximo repaso
        let intervalDays: Int     // 0 mientras siga en aprendizaje (sub-día)
        let repetitions: Int
        let easeFactor: Double
    }

    /// Calcula el resultado de una calificación a partir del estado de la tarjeta.
    /// Es puro: no muta nada.
    static func outcome(_ grade: Grade,
                        repetitions: Int,
                        interval: Int,
                        easeFactor: Double) -> Outcome {
        let enAprendizaje = repetitions == 0   // nueva o reaprendiendo tras fallar

        switch grade {
        case .again:
            // Siempre vuelve a un paso corto y reinicia el progreso.
            return Outcome(dueIn: againStep, intervalDays: 0, repetitions: 0,
                           easeFactor: max(minimumEaseFactor, easeFactor - 0.20))

        case .hard where enAprendizaje:
            // Sigue en aprendizaje, un poco más adelante.
            return Outcome(dueIn: hardStep, intervalDays: 0, repetitions: 0,
                           easeFactor: easeFactor)

        case .good where enAprendizaje:
            return graduar(days: graduatingDays, easeFactor: easeFactor)

        case .easy where enAprendizaje:
            return graduar(days: easyDays, easeFactor: easeFactor + 0.15)

        case .hard:
            let dias = max(interval + 1, Int((Double(interval) * 1.2).rounded()))
            return revisar(days: dias, easeFactor: easeFactor - 0.15)

        case .good:
            let dias = max(1, Int((Double(interval) * easeFactor).rounded()))
            return revisar(days: dias, easeFactor: easeFactor)

        case .easy:
            let dias = max(1, Int((Double(interval) * easeFactor * 1.3).rounded()))
            return revisar(days: dias, easeFactor: easeFactor + 0.15)

        // Los `where` de arriba cubren el caso de aprendizaje; estos ya son repaso.
        }
    }

    /// Aplica la calificación a la tarjeta (muta sus campos SM-2).
    static func apply(_ grade: Grade, to card: Card, now: Date = Date()) {
        let r = outcome(grade, repetitions: card.repetitions,
                        interval: card.interval, easeFactor: card.easeFactor)
        card.lastReviewed = now
        card.repetitions = r.repetitions
        card.interval = r.intervalDays
        card.easeFactor = r.easeFactor
        card.dueDate = now.addingTimeInterval(r.dueIn)
    }

    /// Texto para el botón: cuándo volvería a aparecer con esa calificación.
    static func preview(_ grade: Grade, for card: Card) -> String {
        let r = outcome(grade, repetitions: card.repetitions,
                        interval: card.interval, easeFactor: card.easeFactor)
        return formato(r.dueIn)
    }

    // MARK: - Auxiliares

    private static func graduar(days: Int, easeFactor: Double) -> Outcome {
        Outcome(dueIn: TimeInterval(days) * 86_400, intervalDays: days,
                repetitions: 1, easeFactor: max(minimumEaseFactor, easeFactor))
    }

    private static func revisar(days: Int, easeFactor: Double) -> Outcome {
        Outcome(dueIn: TimeInterval(days) * 86_400, intervalDays: days,
                repetitions: 2, easeFactor: max(minimumEaseFactor, easeFactor))
    }

    /// Formatea segundos a un texto corto en español: "5 min", "2 días", "1 mes".
    static func formato(_ segundos: TimeInterval) -> String {
        let minutos = segundos / 60
        if minutos < 60 { return "\(Int(minutos.rounded())) min" }
        let horas = minutos / 60
        if horas < 24 { return "\(Int(horas.rounded())) h" }
        let dias = horas / 24
        if dias < 30 {
            let n = Int(dias.rounded())
            return n == 1 ? "1 día" : "\(n) días"
        }
        let meses = dias / 30
        if meses < 12 {
            let n = Int(meses.rounded())
            return n == 1 ? "1 mes" : "\(n) meses"
        }
        let años = dias / 365
        let n = Int(años.rounded())
        return n == 1 ? "1 año" : "\(n) años"
    }
}
