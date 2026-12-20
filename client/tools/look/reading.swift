// Optional vocabulary refresh on macOS, never run in game or during export.
// From client/ run swift tools/look/reading.swift > data/reading_zh.json
// Only a mouth-shape class and a lip-closure flag are needed per character.
// Polyphonic readings are approximations. This is not a synthesised voice.
import Foundation

let base = URL(fileURLWithPath: "data", isDirectory: true)
let children = try FileManager.default.contentsOfDirectory(at: base.appendingPathComponent("locales_client"), includingPropertiesForKeys: nil)
let files = [base.appendingPathComponent("gen/locales/zh_CN.json"), base.appendingPathComponent("locales_client.json")] + children.filter { $0.pathExtension == "json" }
var characters = Set<Character>()
for url in files {
    let source = try String(contentsOf: url, encoding: .utf8)
    for ch in source {
        if let n = ch.unicodeScalars.first?.value, (0x4E00...0x9FFF).contains(n) {
            characters.insert(ch)
        }
    }
}
var table = [String:String]()
for ch in characters.sorted() {
    guard let syllable = String(ch).applyingTransform(.mandarinToLatin, reverse: false)?.folding(options: .diacriticInsensitive, locale: nil).lowercased() else {continue}
    let shape: String
    if syllable.contains("a") {shape = "a"}
    else if syllable.contains("o") {shape = "o"}
    else if syllable.contains("e") {shape = "e"}
    else if syllable.hasSuffix("iu") || syllable.hasSuffix("u") || syllable.hasSuffix("un") {shape = "u"}
    else if syllable.contains("i") {shape = "i"}
    else {shape = "e"}
    // An uppercase class begins closed for a labial onset.
    let key = "bmp".contains(syllable.first ?? " ") ? shape.uppercased() : shape
    table[key, default: ""].append(ch)
}
let data = try JSONSerialization.data(withJSONObject: table, options: [.prettyPrinted, .sortedKeys])
print(String(decoding: data, as: UTF8.self))
