import SwiftUI

/// Linea ondulata orizzontale (separatore degli intervalli).
struct WavyLine: Shape {
    var amplitude: CGFloat = 2
    var wavelength: CGFloat = 11

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard rect.width > 0 else { return path }
        // Comincia e finisce a metà altezza, con onde intere centrate nello spazio disponibile.
        let waves = max(1, (rect.width / wavelength).rounded(.down))
        let length = waves * wavelength
        let start = rect.minX + (rect.width - length) / 2
        path.move(to: CGPoint(x: start, y: rect.midY))
        var x: CGFloat = 0
        while x < length {
            x = min(x + 1, length)
            path.addLine(to: CGPoint(x: start + x, y: rect.midY - sin(x / wavelength * 2 * .pi) * amplitude))
        }
        return path
    }
}

/// Quanto è ondulata una barra d'avanzamento (0…1) secondo la lunghezza della parte piena
/// (richiesta dell'utente, 4.1): piatta fino a una lunghezza d'onda, poi l'onda cresce senza scatti
/// fino all'ampiezza piena a 1,5 lunghezze d'onda. Per gli anelli conta la lunghezza dell'arco.
/// Dipende solo dalla lunghezza: mentre la barra si allunga con una molla l'onda cresce con lei.
nonisolated enum WaveRamp {
    static func scale(length: Double, wavelength: Double) -> Double {
        guard wavelength > 0 else { return 1 }
        let t = min(1, max(0, (length - wavelength) / (wavelength * 0.5)))
        return t * t * (3 - 2 * t)
    }
}
