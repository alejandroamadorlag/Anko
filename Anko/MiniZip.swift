//
//  MiniZip.swift
//  Anko
//
//  Lector de ZIP mínimo, propio, sin dependencias externas. Un archivo .apkg es
//  un ZIP; aquí lo abrimos para sacar los archivos de adentro (collection.anki*,
//  media, etc.). Solo lee; no escribe ZIPs.
//
//  Cómo funciona un ZIP, en corto:
//   - Al final del archivo hay un "índice" (Central Directory) que lista cada
//     archivo con su nombre, tamaño y en qué byte empieza.
//   - Cada archivo puede estar "stored" (tal cual, método 0) o comprimido con
//     DEFLATE (método 8). DEFLATE lo descomprime el framework Compression de iOS.
//
//  Solo se importa Foundation y Compression: así este archivo compila también
//  con swiftc en la Mac para las pruebas, sin arrancar el Simulador.
//

import Foundation
import Compression

enum MiniZipError: Error, CustomStringConvertible {
    case notAZip
    case corrupt(String)
    case unsupportedMethod(Int)

    var description: String {
        switch self {
        case .notAZip: return "El archivo no parece un ZIP válido."
        case .corrupt(let d): return "ZIP dañado: \(d)"
        case .unsupportedMethod(let m): return "Método de compresión ZIP no soportado (\(m))."
        }
    }
}

enum MiniZip {
    /// Abre un ZIP y devuelve un diccionario nombre → contenido de cada archivo.
    static func read(url: URL) throws -> [String: Data] {
        let data = try Data(contentsOf: url)
        return try read(bytes: [UInt8](data))
    }

    static func read(bytes b: [UInt8]) throws -> [String: Data] {
        // 1. Localizar el End Of Central Directory (EOCD), que está al final.
        guard let eocd = findEOCD(b) else { throw MiniZipError.notAZip }

        let entryCount = u16(b, eocd + 10)
        let cdOffset = u32(b, eocd + 16)

        // 2. Recorrer el índice y, por cada entrada, ir a leer sus datos.
        var result: [String: Data] = [:]
        var pos = cdOffset
        for _ in 0..<entryCount {
            guard pos + 46 <= b.count, u32(b, pos) == 0x0201_4b50 else {
                throw MiniZipError.corrupt("firma de entrada del índice inválida")
            }
            let method = u16(b, pos + 10)
            let compSize = u32(b, pos + 20)
            let uncompSize = u32(b, pos + 24)
            let nameLen = u16(b, pos + 28)
            let extraLen = u16(b, pos + 30)
            let commentLen = u16(b, pos + 32)
            let localOffset = u32(b, pos + 42)

            let nameBytes = Array(b[(pos + 46)..<(pos + 46 + nameLen)])
            let name = String(decoding: nameBytes, as: UTF8.self)

            // El header local dice dónde empiezan realmente los datos (su campo
            // "extra" puede medir distinto que el del índice).
            guard localOffset + 30 <= b.count, u32(b, localOffset) == 0x0403_4b50 else {
                throw MiniZipError.corrupt("firma de header local inválida en \(name)")
            }
            let lNameLen = u16(b, localOffset + 26)
            let lExtraLen = u16(b, localOffset + 28)
            let dataStart = localOffset + 30 + lNameLen + lExtraLen
            guard dataStart + compSize <= b.count else {
                throw MiniZipError.corrupt("datos fuera de rango en \(name)")
            }

            let compData = Array(b[dataStart..<(dataStart + compSize)])
            let content: Data
            switch method {
            case 0: // stored, sin comprimir
                content = Data(compData)
            case 8: // DEFLATE
                content = try inflate(compData, expected: uncompSize)
            default:
                throw MiniZipError.unsupportedMethod(method)
            }
            result[name] = content

            pos += 46 + nameLen + extraLen + commentLen
        }
        return result
    }

    // MARK: - Descompresión DEFLATE crudo (RFC 1951) con el framework Compression.

    private static func inflate(_ input: [UInt8], expected: Int) throws -> Data {
        if expected == 0 { return Data() }
        var dst = [UInt8](repeating: 0, count: expected)
        let written = input.withUnsafeBufferPointer { src in
            dst.withUnsafeMutableBufferPointer { d in
                compression_decode_buffer(
                    d.baseAddress!, expected,
                    src.baseAddress!, input.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written == expected else {
            throw MiniZipError.corrupt("descompresión incompleta (\(written)/\(expected))")
        }
        return Data(dst)
    }

    // MARK: - Lectura de enteros little-endian y búsqueda del EOCD.

    /// Busca la firma del EOCD (0x06054b50) desde el final hacia atrás.
    private static func findEOCD(_ b: [UInt8]) -> Int? {
        guard b.count >= 22 else { return nil }
        let minPos = max(0, b.count - 22 - 0xFFFF)
        var i = b.count - 22
        while i >= minPos {
            if u32(b, i) == 0x0605_4b50 { return i }
            i -= 1
        }
        return nil
    }

    private static func u16(_ b: [UInt8], _ o: Int) -> Int {
        Int(b[o]) | (Int(b[o + 1]) << 8)
    }
    private static func u32(_ b: [UInt8], _ o: Int) -> Int {
        Int(b[o]) | (Int(b[o + 1]) << 8) | (Int(b[o + 2]) << 16) | (Int(b[o + 3]) << 24)
    }
}
