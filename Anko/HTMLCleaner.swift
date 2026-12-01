//
//  HTMLCleaner.swift
//  Anko
//
//  Los campos de Anki vienen con HTML (<br>, <div>, &nbsp;, etc.) y a veces con
//  referencias a media ([sound:...], <img ...>). Aquí los pasamos a texto plano.
//
//  El media (imágenes/audio) queda para el Hito 3, así que por ahora esas
//  referencias simplemente se quitan del texto.
//

import Foundation

enum HTMLCleaner {
    static func clean(_ raw: String) -> String {
        var s = raw

        // 1. Quitar referencias a sonido: [sound:archivo.mp3]
        s = s.replacing(regex: "\\[sound:[^\\]]*\\]", with: " ")

        // 2. Quitar imágenes por completo (son etiquetas sin contenido).
        s = s.replacing(regex: "(?i)<img[^>]*>", with: " ")

        // 3. Saltos de línea: <br>, </div>, </p>, </li>, <tr> → salto real.
        s = s.replacing(regex: "(?i)<br\\s*/?>", with: "\n")
        s = s.replacing(regex: "(?i)</(div|p|li|tr|h[1-6])>", with: "\n")

        // 4. Quitar cualquier otra etiqueta <...>.
        s = s.replacing(regex: "<[^>]+>", with: "")

        // 5. Decodificar entidades HTML comunes.
        s = decodeEntities(s)

        // 6. Normalizar espacios: sin espacios sobrantes ni líneas en blanco de más.
        s = s.replacing(regex: "[ \\t]+", with: " ")
        s = s.replacing(regex: " *\\n *", with: "\n")
        s = s.replacing(regex: "\\n{3,}", with: "\n\n")
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeEntities(_ s: String) -> String {
        var out = s
        let named: [String: String] = [
            "&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">",
            "&quot;": "\"", "&apos;": "'", "&#39;": "'"
        ]
        for (k, v) in named { out = out.replacingOccurrences(of: k, with: v) }

        // Entidades numéricas: &#123; y &#x1F600;
        out = replaceNumericEntities(out)
        return out
    }

    private static func replaceNumericEntities(_ s: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "&#(x?)([0-9A-Fa-f]+);") else { return s }
        let ns = s as NSString
        var result = ""
        var last = 0
        for m in regex.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let isHex = ns.substring(with: m.range(at: 1)) == "x"
            let digits = ns.substring(with: m.range(at: 2))
            if let code = UInt32(digits, radix: isHex ? 16 : 10), let scalar = Unicode.Scalar(code) {
                result += String(scalar)
            }
            last = m.range.location + m.range.length
        }
        result += ns.substring(from: last)
        return result
    }
}

private extension String {
    /// Reemplazo por expresión regular (envoltorio corto sobre NSRegularExpression).
    func replacing(regex pattern: String, with replacement: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return self }
        let range = NSRange(location: 0, length: (self as NSString).length)
        return regex.stringByReplacingMatches(in: self, range: range, withTemplate: replacement)
    }
}
