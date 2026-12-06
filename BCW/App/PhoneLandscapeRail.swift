import SwiftUI
import UIKit

/// Barra di navigazione laterale dell'iPhone in orizzontale, senza Liquid Glass (richiesta
/// dell'utente, 4.1): la barra flottante in basso toglieva troppa altezza a uno schermo alto circa
/// 400 punti. È la barra di navigazione ridotta di M3 Expressive, come quella dell'iPad
/// (`NavigationRail`, stesse voci `RailItem`) ma solo con le quattro destinazioni (tre con l'Orario
/// nascosto), centrate in verticale, e il numero delle comunicazioni da leggere su Tu come nella barra
/// in basso.
///
/// Dove sta: con la Dynamic Island dall'altra parte (`islandOnLeading == false`) occupa la zona non
/// sicura a sinistra, dove non c'è nulla (`MainTabView` le toglie la zona sicura): le pagine guadagnano
/// i 62 punti di quella zona. Con l'isola a sinistra resta nello spazio sicuro, accanto all'isola, che
/// altrimenti coprirebbe le voci centrali.
struct PhoneLandscapeRail: View {
    let tabs: [MainTabView.AppTab]
    let selection: MainTabView.AppTab
    let badge: Int
    let select: (MainTabView.AppTab) -> Void
    let longPressYou: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            ForEach(tabs, id: \.self) { tab in
                RailItem(tab: tab, selected: tab == selection, expanded: false, badge: tab == .you ? badge : 0,
                         shortcutIndex: tabs.firstIndex(of: tab),
                         select: { select(tab) }, longPress: tab == .you ? longPressYou : nil)
            }
        }
        .padding(.horizontal, 4)
        .frame(width: PhoneLandscape.railWidth)
        .frame(maxHeight: .infinity)
        // Come la barra in basso: la tastiera non la accorcia (le voci uscivano dallo schermo).
        .ignoresSafeArea(.keyboard)
        .animation(Motion.spatial, value: tabs)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Schede")
    }
}

/// Lato della Dynamic Island con l'iPhone in orizzontale, dall'orientamento dell'interfaccia della
/// scena (osservato con KVO: girando l'iPhone di 180 gradi la finestra non cambia misura, quindi
/// SwiftUI non ridisegna nulla da sé). `true` = isola a sinistra (`landscapeRight`: il tasto laterale
/// in alto, la parte alta dell'iPhone a sinistra).
struct IslandSideReader: UIViewRepresentable {
    let onChange: (Bool) -> Void

    func makeUIView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.isUserInteractionEnabled = false
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: ReaderView, context: Context) {
        view.onChange = onChange
    }

    final class ReaderView: UIView {
        var onChange: ((Bool) -> Void)?
        private var observation: NSKeyValueObservation?
        private var last: Bool?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            observation = nil
            guard let scene = window?.windowScene else { return }
            observation = scene.observe(\.effectiveGeometry, options: [.initial, .new]) { [weak self] _, _ in
                // Fuori dall'aggiornamento in corso (KVO può arrivare durante l'impaginazione).
                DispatchQueue.main.async { self?.measure() }
            }
        }

        /// Ruotando di 90 gradi cambia la misura della vista: l'orientamento si rilegge anche qui. Il
        /// solo KVO non bastava: dopo la rotazione chiesta all'avvio (`-BCWOrientation landscape`) restava
        /// il valore del verticale e la barra finiva sotto l'isola (verificato). Sempre al giro dopo: qui
        /// si è dentro l'impaginazione di SwiftUI.
        override func layoutSubviews() {
            super.layoutSubviews()
            DispatchQueue.main.async { [weak self] in self?.measure() }
        }

        private func measure() {
            guard let scene = window?.windowScene else { return }
            let leading = scene.effectiveGeometry.interfaceOrientation == .landscapeRight
            guard leading != last else { return }
            last = leading
            onChange?(leading)
        }
    }
}
