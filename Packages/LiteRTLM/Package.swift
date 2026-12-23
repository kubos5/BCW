// swift-tools-version: 5.9
import PackageDescription

// LiteRT-LM 0.21.0 di Google (https://github.com/google-ai-edge/LiteRT-LM, licenza Apache 2.0 in LICENSE), il motore di
// Gemma 4 sull'iPhone. Qui ci sono solo i file Swift della cartella `swift` di quella versione, non modificati, e il
// collegamento al framework già compilato (100 MB): il pacchetto originale farebbe scaricare a Xcode tutto il
// repository, 2,7 GB, e vuole Git LFS.
//
// Per aggiornarlo: scaricare di nuovo quei file dalla versione nuova e copiare dal suo `Package.swift` l'indirizzo e
// il checksum di `CLiteRTLM`.
let package = Package(
    name: "LiteRTLM",
    platforms: [.iOS(.v15)],
    products: [.library(name: "LiteRTLM", targets: ["LiteRTLM"])],
    targets: [
        .binaryTarget(
            name: "CLiteRTLM",
            url: "https://github.com/google-ai-edge/LiteRT-LM/releases/download/v0.21.0/CLiteRTLM.xcframework.zip",
            checksum: "1bc82b9f478bd4dff4435adf8c23ebf499aa1891c44240a79476b916c7fa5ec5"
        ),
        .target(name: "LiteRTLM", dependencies: ["CLiteRTLM"]),
    ]
)
