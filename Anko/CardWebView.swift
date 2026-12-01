//
//  CardWebView.swift
//  Anko
//
//  Muestra el HTML de una tarjeta importada (con su plantilla, CSS e imágenes)
//  dentro de un WKWebView, que es como Anki y otras apps renderizan las tarjetas.
//  Así se ve completa: colores, recuadros, emojis e imágenes.
//

import SwiftUI
import WebKit

struct CardWebView: UIViewRepresentable {
    let html: String

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        // El contenido no debe abrir enlaces ni navegar; es solo lectura.
        webView.scrollView.bounces = false
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        // Recargar solo si cambió el HTML, para no parpadear al redibujar.
        if context.coordinator.ultimoHTML != html {
            context.coordinator.ultimoHTML = html
            webView.loadHTMLString(html, baseURL: nil)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var ultimoHTML: String?
    }
}
