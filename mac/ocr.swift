// Đọc chữ trong ảnh bằng Vision (có sẵn trong macOS). In mỗi dòng: x <tab> y <tab> chữ
// (x, y là tâm khung chữ, 0–1, y tính từ trên xuống). Biên dịch: swiftc -O ocr.swift -o ocr
import Foundation
import Vision
import AppKit

guard CommandLine.arguments.count > 1,
      let img = NSImage(contentsOfFile: CommandLine.arguments[1]),
      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    FileHandle.standardError.write("Không mở được ảnh\n".data(using: .utf8)!)
    exit(1)
}
let req = VNRecognizeTextRequest()
req.recognitionLevel = .accurate
req.usesLanguageCorrection = false
do {
    try VNImageRequestHandler(cgImage: cg, options: [:]).perform([req])
} catch {
    FileHandle.standardError.write("OCR lỗi: \(error)\n".data(using: .utf8)!)
    exit(1)
}
for o in req.results ?? [] {
    guard let t = o.topCandidates(1).first else { continue }
    let b = o.boundingBox
    let x = String(format: "%.4f", b.midX)
    let y = String(format: "%.4f", 1 - b.midY)
    print("\(x)\t\(y)\t\(t.string)")
}
