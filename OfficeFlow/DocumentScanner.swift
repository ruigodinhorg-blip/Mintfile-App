//
//  DocumentScanner.swift
//  OfficeFlow
//

import SwiftUI
import VisionKit

/// UIKit-Brücke zur System-Dokumentenscan-Kamera (VisionKit):
/// erkennt Seiten automatisch, schneidet sie gerade und liefert sie als Bilder.
private struct DocumentScannerView: UIViewControllerRepresentable {
    let onScan: ([UIImage]) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onScan: onScan)
    }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onScan: ([UIImage]) -> Void

        init(onScan: @escaping ([UIImage]) -> Void) {
            self.onScan = onScan
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            let pages = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            onScan(pages)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            onScan([])
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFailWithError error: Error) {
            onScan([])
        }
    }
}

/// Vollbild-Blatt rund um den Scanner: schließt sich selbst und übergibt
/// die gescannten Seiten (bei Abbruch eine leere Liste).
struct DocumentScannerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onScan: ([UIImage]) -> Void

    /// Ob das Gerät die Dokumentenscan-Kamera unterstützt.
    static var isSupported: Bool {
        VNDocumentCameraViewController.isSupported
    }

    var body: some View {
        DocumentScannerView { pages in
            dismiss()
            if !pages.isEmpty {
                onScan(pages)
            }
        }
        .ignoresSafeArea()
    }
}

/// Raster gescannter Seiten, die noch nicht gesichert sind.
struct PendingScansGrid: View {
    let images: [UIImage]
    let onRemove: (Int) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10)],
                  spacing: 10) {
            ForEach(Array(images.enumerated()), id: \.offset) { index, image in
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(height: 96)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(alignment: .topTrailing) {
                        Button {
                            onRemove(index)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(.white, .black.opacity(0.5))
                                .padding(4)
                        }
                    }
            }
        }
    }
}
