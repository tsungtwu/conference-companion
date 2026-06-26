import SwiftUI
import PDFKit

/// Preview a chosen slide-deck PDF and pick a page range before importing as slides.
struct PDFImportView: View {
    let url: URL
    var onImport: (_ pageRange: ClosedRange<Int>) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var pageCount = 0
    @State private var fromPage = 1
    @State private var toPage = 1

    private var importCount: Int { max(0, max(fromPage, toPage) - min(fromPage, toPage) + 1) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Theme.border)
            PDFKitView(url: url)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
            Divider().overlay(Theme.border)
            footer
        }
        .frame(width: 780, height: 660)
        .background(Theme.base)
        .onAppear {
            pageCount = PDFDocument(url: url)?.pageCount ?? 0
            fromPage = 1
            toPage = max(1, pageCount)
        }
    }

    private var header: some View {
        HStack(spacing: Space.m) {
            Label("預覽投影片 PDF", systemImage: "doc.richtext")
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text1)
            Text(url.lastPathComponent).font(.system(size: 11)).foregroundStyle(Theme.text3).lineLimit(1)
            Spacer()
            Button { dismiss() } label: { Image(systemName: "xmark") }
                .buttonStyle(.plain).foregroundStyle(Theme.text2)
        }
        .padding(Space.l)
    }

    private var footer: some View {
        HStack(spacing: Space.l) {
            Text("共 \(pageCount) 頁").font(.system(size: 12)).foregroundStyle(Theme.text3)
            Spacer()
            if pageCount > 1 {
                HStack(spacing: Space.s) {
                    Text("頁面範圍").font(.system(size: 11)).foregroundStyle(Theme.text3)
                    Stepper(value: $fromPage, in: 1...max(1, pageCount)) {
                        Text("從 \(fromPage)").font(.system(size: 12)).foregroundStyle(Theme.text1)
                    }
                    Stepper(value: $toPage, in: 1...max(1, pageCount)) {
                        Text("到 \(toPage)").font(.system(size: 12)).foregroundStyle(Theme.text1)
                    }
                }
            }
            CapsuleButton(title: "匯入 \(importCount) 頁", systemImage: "square.and.arrow.down", prominent: true) {
                let lo = min(fromPage, toPage), hi = max(fromPage, toPage)
                onImport(lo...hi)
                dismiss()
            }
            .disabled(importCount == 0)
        }
        .padding(Space.l)
    }
}

// MARK: - PDFView host

private struct PDFKitView: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.document = PDFDocument(url: url)
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.displayDirection = .vertical
        v.backgroundColor = .black
        return v
    }
    func updateNSView(_ v: PDFView, context: Context) {
        if v.document?.documentURL != url { v.document = PDFDocument(url: url) }
    }
}
