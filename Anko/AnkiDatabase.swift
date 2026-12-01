//
//  AnkiDatabase.swift
//  Anko
//
//  Envoltorio delgado sobre el API C de sqlite3 (que ya viene en iOS) para leer
//  la colección de Anki que sacamos del .apkg. Solo lectura.
//
//  Tablas que nos interesan:
//   - notes(id, guid, mid, tags, flds): flds trae todos los campos pegados con el
//     byte separador 0x1f. Hay que partir por ahí.
//   - cards(id, nid, did, ...): cada card apunta a una nota (nid) y a un deck (did).
//   - decks: en esquemas nuevos es una tabla (id, name); en el viejo, un JSON
//     dentro de col.decks.
//

import Foundation
import SQLite3

// SQLite necesita esta constante para textos; en Swift no está expuesta directamente.
private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class AnkiDatabase {
    private var db: OpaquePointer?

    init(path: String) throws {
        if sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) != SQLITE_OK {
            let msg = String(cString: sqlite3_errmsg(db))
            sqlite3_close(db)
            throw ApkgError.database(msg)
        }
    }

    deinit { sqlite3_close(db) }

    /// Mapa id de deck → nombre. Prueba primero la tabla `decks`; si no existe,
    /// cae al JSON de `col.decks` (esquema viejo).
    func deckNames() throws -> [Int64: String] {
        if tableExists("decks") {
            var map: [Int64: String] = [:]
            try run("SELECT id, name FROM decks") { stmt in
                let id = sqlite3_column_int64(stmt, 0)
                let name = text(stmt, 1)
                map[id] = name
            }
            if !map.isEmpty { return map }
        }
        return try deckNamesFromColJSON()
    }

    /// Filas para armar las tarjetas: deck (did), plantilla (ord), tipo de nota
    /// (mid) y los campos de la nota (flds).
    func cardRows() throws -> [(did: Int64, ord: Int, mid: Int64, flds: String)] {
        var rows: [(Int64, Int, Int64, String)] = []
        let sql = "SELECT c.did, c.ord, n.mid, n.flds FROM cards c JOIN notes n ON c.nid = n.id"
        try run(sql) { stmt in
            let did = sqlite3_column_int64(stmt, 0)
            let ord = Int(sqlite3_column_int64(stmt, 1))
            let mid = sqlite3_column_int64(stmt, 2)
            let flds = text(stmt, 3)
            rows.append((did, ord, mid, flds))
        }
        return rows
    }

    /// Tipos de nota (modelos) por su id (mid). Lee el JSON de `col.models`
    /// (esquema viejo). Si no está, devuelve vacío y el parser usará el atajo
    /// campo 0 / campo 1.
    func noteTypes() throws -> [Int64: AnkiNoteType] {
        var json: String?
        try run("SELECT models FROM col LIMIT 1") { stmt in
            json = text(stmt, 0)
        }
        guard let data = json?.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        var result: [Int64: AnkiNoteType] = [:]
        for (key, value) in obj {
            guard let mid = Int64(key), let m = value as? [String: Any] else { continue }

            let fldDicts = (m["flds"] as? [[String: Any]]) ?? []
            let orderedFields = fldDicts
                .sorted { ($0["ord"] as? Int ?? 0) < ($1["ord"] as? Int ?? 0) }
                .map { ($0["name"] as? String) ?? "" }

            let tmplDicts = (m["tmpls"] as? [[String: Any]]) ?? []
            let orderedTemplates = tmplDicts
                .sorted { ($0["ord"] as? Int ?? 0) < ($1["ord"] as? Int ?? 0) }
                .map { AnkiCardTemplate(qfmt: ($0["qfmt"] as? String) ?? "",
                                        afmt: ($0["afmt"] as? String) ?? "") }

            let css = (m["css"] as? String) ?? ""
            result[mid] = AnkiNoteType(fieldNames: orderedFields,
                                       templates: orderedTemplates,
                                       css: css)
        }
        return result
    }

    // MARK: - Interno

    private func deckNamesFromColJSON() throws -> [Int64: String] {
        var json: String?
        try run("SELECT decks FROM col LIMIT 1") { stmt in
            json = text(stmt, 0)
        }
        guard let data = json?.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        var map: [Int64: String] = [:]
        for (key, value) in obj {
            guard let id = Int64(key),
                  let dict = value as? [String: Any],
                  let name = dict["name"] as? String else { continue }
            map[id] = name
        }
        return map
    }

    private func tableExists(_ name: String) -> Bool {
        var exists = false
        let sql = "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?"
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return false }
        sqlite3_bind_text(stmt, 1, name, -1, SQLITE_TRANSIENT)
        if sqlite3_step(stmt) == SQLITE_ROW { exists = true }
        return exists
    }

    /// Prepara y recorre una consulta, llamando `row` por cada fila.
    private func run(_ sql: String, row: (OpaquePointer) -> Void) throws {
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw ApkgError.database(String(cString: sqlite3_errmsg(db)))
        }
        while sqlite3_step(stmt) == SQLITE_ROW {
            row(stmt)
        }
    }

    /// Lee una columna de texto de forma segura (puede venir nula).
    private func text(_ stmt: OpaquePointer, _ col: Int32) -> String {
        guard let c = sqlite3_column_text(stmt, col) else { return "" }
        return String(cString: c)
    }
}
