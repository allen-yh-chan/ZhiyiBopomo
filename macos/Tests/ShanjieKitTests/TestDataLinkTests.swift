import Foundation
import XCTest

final class TestDataLinkTests: XCTestCase {
    func testConcurrentSetupRepairsOldLinksAndSharesNewOnes() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: dir) }
        let names = (0..<12).map { "sample-\($0).tsv" }
        try fm.createSymbolicLink(atPath: dir.appendingPathComponent(names[0]).path, withDestinationPath: "old-checkout")

        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            do {
                try TestData.prepareLexiconLinks(in: dir, names: names)
            } catch {
                XCTFail("Concurrent link setup failed: \(error)")
            }
        }
        for name in names {
            let link = dir.appendingPathComponent(name).path
            XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: link), "../../../data/lexicon/\(name)")
        }
    }

    func testSetupDoesNotReplaceARegularFile() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: dir) }
        let file = dir.appendingPathComponent("sample.tsv")
        try Data("keep".utf8).write(to: file)
        XCTAssertThrowsError(try TestData.prepareLexiconLinks(in: dir, names: [file.lastPathComponent])) { error in
            let existingFile = error as NSError
            XCTAssertEqual(existingFile.domain, NSCocoaErrorDomain)
            XCTAssertEqual(existingFile.code, NSFileWriteFileExistsError)
        }
        XCTAssertEqual(try Data(contentsOf: file), Data("keep".utf8))
    }
}
