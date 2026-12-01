//
//  AnkiTemplate.swift
//  Anko
//
//  Motor de plantillas de Anki. Una tarjeta no es "campo 0 / campo 1": el tipo de
//  nota define una plantilla HTML (qfmt para el frente, afmt para el reverso) con
//  marcadores {{Campo}} que se rellenan con los valores de la nota. Esto es lo que
//  hace que las tarjetas se vean completas (traducción, pronunciación, ejemplos…).
//
//  Soporta el subconjunto de la sintaxis de Anki que se usa en la práctica:
//   - {{Campo}}           → valor del campo (tal cual, con su HTML).
//   - {{FrontSide}}       → el frente ya renderizado (se usa dentro del reverso).
//   - {{#Campo}}…{{/Campo}} → mostrar solo si el campo NO está vacío.
//   - {{^Campo}}…{{/Campo}} → mostrar solo si el campo SÍ está vacío.
//   - {{text:Campo}}      → el valor del campo sin etiquetas HTML.
//
//  Puro (solo Foundation): compila con swiftc para las pruebas.
//

import Foundation

/// Tipo de nota: nombres de campos (en orden) y sus plantillas + CSS.
struct AnkiNoteType {
    let fieldNames: [String]
    let templates: [AnkiCardTemplate]
    let css: String
}

struct AnkiCardTemplate {
    let qfmt: String   // frente
    let afmt: String   // reverso
}

enum AnkiTemplate {
    /// Renderiza una plantilla sustituyendo campos, condicionales y {{FrontSide}}.
    static func render(_ template: String, fields: [String: String], frontSide: String?) -> String {
        var out = template
        out = resolveSections(out, fields: fields)
        if let frontSide {
            out = out.replacingOccurrences(of: "{{FrontSide}}", with: frontSide)
        }
        out = replaceFields(out, fields: fields)
        return out
    }

    // MARK: - Condicionales {{#Campo}} / {{^Campo}}

    private static func resolveSections(_ input: String, fields: [String: String]) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: "\\{\\{([#^])([^}]+)\\}\\}(.*?)\\{\\{/\\2\\}\\}",
            options: [.dotMatchesLineSeparators]
        ) else { return input }

        var s = input
        // Reemplaza la primera sección encontrada y repite, hasta que no quede
        // ninguna (así se resuelven también las anidadas, de dentro hacia fuera).
        while true {
            let ns = s as NSString
            guard let m = regex.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else {
                break
            }
            let tipo = ns.substring(with: m.range(at: 1))          // "#" o "^"
            let campo = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespaces)
            let interior = ns.substring(with: m.range(at: 3))
            let vacio = (fields[campo] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let mostrar = (tipo == "#") ? !vacio : vacio
            let reemplazo = mostrar ? interior : ""
            s = ns.replacingCharacters(in: m.range, with: reemplazo)
        }
        return s
    }

    // MARK: - Sustitución de {{Campo}} y {{filtro:Campo}}

    private static func replaceFields(_ input: String, fields: [String: String]) -> String {
        guard let regex = try? NSRegularExpression(pattern: "\\{\\{([^{}#^/][^{}]*)\\}\\}") else {
            return input
        }
        let ns = input as NSString
        var result = ""
        var last = 0
        for m in regex.matches(in: input, range: NSRange(location: 0, length: ns.length)) {
            result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let key = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
            result += valor(forKey: key, fields: fields)
            last = m.range.location + m.range.length
        }
        result += ns.substring(from: last)
        return result
    }

    private static func valor(forKey key: String, fields: [String: String]) -> String {
        // La clave puede traer filtros: "text:Campo", "furigana:Campo", etc.
        let partes = key.split(separator: ":").map(String.init)
        let nombre = partes.last ?? key
        let filtros = partes.dropLast()
        var valor = fields[nombre] ?? ""
        if filtros.contains("text") {
            valor = stripTags(valor)
        }
        return valor
    }

    private static func stripTags(_ s: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "<[^>]+>") else { return s }
        let range = NSRange(location: 0, length: (s as NSString).length)
        return regex.stringByReplacingMatches(in: s, range: range, withTemplate: "")
    }
}
