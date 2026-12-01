#!/usr/bin/env python3
"""
Genera archivos .apkg de prueba a mano (SQLite + ZIP), sin depender de genanki.
Los guarda en ../TestData/. Sirven para probar el parser con swiftc, sin Simulador.
"""
import os
import sqlite3
import json
import zipfile
import tempfile

SEP = "\x1f"  # separador de campos de Anki (0x1f)
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "TestData")


def crear_sqlite(path, decks_json, notes, cards, con_tabla_decks=False, decks_tabla=None):
    """Crea una colección SQLite mínima con las tablas que lee el parser."""
    if os.path.exists(path):
        os.remove(path)
    db = sqlite3.connect(path)
    c = db.cursor()
    c.execute("""CREATE TABLE col (id integer primary key, crt integer, mod integer,
                 scm integer, ver integer, dty integer, usn integer, ls integer,
                 conf text, models text, decks text, dconf text, tags text)""")
    c.execute("INSERT INTO col VALUES (1,0,0,0,11,0,0,0,'{}','{}',?,'{}','{}')",
              (json.dumps(decks_json),))
    c.execute("""CREATE TABLE notes (id integer primary key, guid text, mid integer,
                 mod integer, usn integer, tags text, flds text, sfld text,
                 csum integer, flags integer, data text)""")
    for nid, flds in notes:
        c.execute("INSERT INTO notes VALUES (?,?,?,0,0,'',?,'',0,0,'')",
                  (nid, f"g{nid}", 1, flds))
    c.execute("""CREATE TABLE cards (id integer primary key, nid integer, did integer,
                 ord integer, mod integer, usn integer, type integer, queue integer,
                 due integer, ivl integer, factor integer, reps integer, lapses integer,
                 left integer, odue integer, odid integer, flags integer, data text)""")
    for cid, nid, did in cards:
        c.execute("INSERT INTO cards VALUES (?,?,?,0,0,0,0,0,0,0,2500,0,0,0,0,0,0,'')",
                  (cid, nid, did))
    if con_tabla_decks and decks_tabla:
        c.execute("CREATE TABLE decks (id integer primary key, name text)")
        for did, name in decks_tabla:
            c.execute("INSERT INTO decks VALUES (?,?)", (did, name))
    db.commit()
    db.close()


def empaquetar(apkg_path, collection_name, sqlite_path, extra_files=None):
    """Mete el SQLite (con el nombre de colección dado) y archivos extra en un ZIP."""
    if os.path.exists(apkg_path):
        os.remove(apkg_path)
    with zipfile.ZipFile(apkg_path, "w", zipfile.ZIP_DEFLATED) as z:
        z.write(sqlite_path, collection_name)
        z.writestr("meta", "")            # marcador de versión (contenido no importa aquí)
        z.writestr("media", "{}")         # mapa de media vacío
        for name, data in (extra_files or {}).items():
            z.writestr(name, data)


def main():
    os.makedirs(OUT, exist_ok=True)
    tmp = tempfile.mkdtemp()

    # --- basic.apkg: esquema viejo, col.decks JSON, deck "Francés" ---
    decks_json = {"1": {"id": 1, "name": "Francés"}}
    notes = [
        (10, "bonjour" + SEP + "hola"),
        (11, "merci" + SEP + "gracias<br>thanks"),
        (12, "chien &amp; chat" + SEP + "perro [sound:bark.mp3] y <img src=x.png> gato"),
    ]
    cards = [(100, 10, 1), (101, 11, 1), (102, 12, 1)]
    sq = os.path.join(tmp, "basic.sqlite")
    crear_sqlite(sq, decks_json, notes, cards)
    empaquetar(os.path.join(OUT, "basic.apkg"), "collection.anki21", sq)

    # --- newschema.apkg: tabla `decks` aparte, deck "English" ---
    notes2 = [(20, "cat" + SEP + "gato"), (21, "dog" + SEP + "perro")]
    cards2 = [(200, 20, 2), (201, 21, 2)]
    sq2 = os.path.join(tmp, "new.sqlite")
    crear_sqlite(sq2, {}, notes2, cards2, con_tabla_decks=True, decks_tabla=[(2, "English")])
    empaquetar(os.path.join(OUT, "newschema.apkg"), "collection.anki21", sq2)

    # --- zstd.apkg: solo collection.anki21b → debe fallar con mensaje claro ---
    apkg = os.path.join(OUT, "zstd.apkg")
    if os.path.exists(apkg):
        os.remove(apkg)
    with zipfile.ZipFile(apkg, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("collection.anki21b", b"\x28\xb5\x2f\xfd datos zstd falsos")
        z.writestr("meta", "")

    # --- noesapkg.bin: archivo que no es ZIP → debe fallar como notAZip ---
    with open(os.path.join(OUT, "noesapkg.bin"), "wb") as f:
        f.write(b"esto no es un zip para nada")

    print("Generados en", os.path.abspath(OUT))
    for n in sorted(os.listdir(OUT)):
        print("  -", n)


if __name__ == "__main__":
    main()
