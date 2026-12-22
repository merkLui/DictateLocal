@testable import DictateCore
import Foundation
import Testing

@Suite("Tokenizer of the cleanup model")
struct BPETokenizerTests {
    /// Models with a trimmed vocabulary number their special tokens differently, so the ids come from the file.
    @Test("Special tokens never reach the text, whatever their ids are")
    func skipsSpecialTokens() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let json = #"{"added_tokens":[{"id":3,"content":"<|endoftext|>"}],"model":{"vocab":{"J":0,"a":1,"Ja":2},"merges":[["J","a"]]}}"#
        try Data(json.utf8).write(to: folder.appendingPathComponent("tokenizer.json"))

        let tokenizer = try BPETokenizer(directory: folder)
        #expect(tokenizer.encode(text: "Ja", addSpecialTokens: false) == [2])
        #expect(tokenizer.decode(tokenIds: [2, 3], skipSpecialTokens: true) == "Ja")
    }
}
