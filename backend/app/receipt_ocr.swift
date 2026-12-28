// macOS fallback for hosts without Tesseract. Only sanitised images reach Vision.
import Foundation
import Vision

let data = FileHandle.standardInput.readDataToEndOfFile()
let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
request.recognitionLanguages = ["en-US"]
request.usesLanguageCorrection = false
do {
    try VNImageRequestHandler(data: data, options: [:]).perform([request])
    // Vision often separates the total label and amount into adjacent boxes.
    let boxes = (request.results ?? []).sorted { $0.boundingBox.midY > $1.boundingBox.midY }
    var rows = [[VNRecognizedTextObservation]]()
    for box in boxes {
        if let first = rows.last?.first?.boundingBox,
           abs(first.midY - box.boundingBox.midY) < max(first.height, box.boundingBox.height) * 0.5 {
            rows[rows.count - 1].append(box)
        } else {
            rows.append([box])
        }
    }
    for row in rows {
        print(row.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: " "))
    }
} catch {
    exit(1)
}
