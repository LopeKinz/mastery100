import Foundation

// Turns sentences into the numbers that the network learns from, with the code of the app itself:
// signals <data folder> <file> ...   prints one line of JSON for every line of the files.
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let data = try GameData { try Data(contentsOf: folder.appendingPathComponent($0)) }
for file in CommandLine.arguments.dropFirst(2) {
    for line in try String(contentsOfFile: file, encoding: .utf8).split(whereSeparator: \.isNewline) where line.contains("||") {
        let (reading, words) = WishReader.readWords(line.components(separatedBy: "||")[0].trimmingCharacters(in: .whitespaces), data: data)
        print("{\"words\":\(WishReader.signals(words)),\"hints\":\(WishReader.hints(reading.wish).map { Int($0) })}")
    }
}
