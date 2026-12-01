#!/bin/bash
# Compila el parser puro + el arnés con swiftc y corre las pruebas.
# No arranca el Simulador. Uso: bash Tests/correr_pruebas.sh
set -e
cd "$(dirname "$0")/.."

echo "Generando .apkg de prueba…"
python3 Tests/generar_apkg.py

echo "Compilando parser + arnés con swiftc…"
swiftc -O \
  Anko/MiniZip.swift \
  Anko/AnkiDatabase.swift \
  Anko/HTMLCleaner.swift \
  Anko/DeckPath.swift \
  Anko/AnkiTemplate.swift \
  Anko/AnkiParser.swift \
  Tests/main.swift \
  -o /tmp/anko_tests

echo "Corriendo pruebas…"
/tmp/anko_tests TestData
