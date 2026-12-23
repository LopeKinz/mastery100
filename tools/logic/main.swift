import Foundation

setvbuf(stdout, nil, _IONBF, 0)  // the last line before a crash is the one that matters
var failures = 0
func check(_ ok: @autoclosure () -> Bool, _ what: String, line: Int = #line) {
    if ok() { print("  ok  ", what) } else { failures += 1; print("  FAIL", what, "(line \(line))") }
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let data = try GameData { try Data(contentsOf: folder.appendingPathComponent($0)) }

testCareer()
testPlanner()
testAnyProfile()
testBuilds()
testWishes()
testSentences()
testOpinion()
testEvents()
testSearch()
testWords()
MainActor.assumeIsolated { testStore(); testAfterMatch() }
print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
