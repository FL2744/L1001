import XCTest
@testable import L1001

final class CredentialStoreTests: XCTestCase {
 var directory: URL!
 var store: CredentialStore!
 override func setUpWithError() throws {
  directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  store = CredentialStore(url: directory.appendingPathComponent(".credentials.json"))
 }
 override func tearDownWithError() throws { try FileManager.default.removeItem(at: directory) }
 func testProviderIsolationAndPermissions() throws {
  XCTAssertNil(try store.load(provider: "OpenAI"))
  try store.save("test-openai", provider: "OpenAI")
  try store.save("test-arc", provider: "VT ARC")
  XCTAssertEqual(try store.load(provider: "OpenAI"), "test-openai")
  XCTAssertEqual(try store.load(provider: "VT ARC"), "test-arc")
  let attributes = try FileManager.default.attributesOfItem(atPath: store.url.path)
  XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
  try store.remove(provider: "OpenAI")
  XCTAssertNil(try store.load(provider: "OpenAI"))
  XCTAssertEqual(try store.load(provider: "VT ARC"), "test-arc")
 }
 func testMalformedFileIsNotOverwritten() throws {
  let bad = Data("invalid json".utf8); try bad.write(to: store.url)
  XCTAssertThrowsError(try store.save("test", provider: "OpenAI"))
  XCTAssertEqual(try Data(contentsOf: store.url), bad)
 }
 func testSymlinksAreRejected() throws {
  let target = directory.appendingPathComponent("target")
  try Data("{}".utf8).write(to: target)
  try FileManager.default.createSymbolicLink(at: store.url, withDestinationURL: target)
  XCTAssertThrowsError(try store.save("test", provider: "OpenAI"))
  XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "{}")
 }
 func testLoadingTightensPermissions() throws {
  try store.save("test", provider: "OpenAI")
  try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: store.url.path)
  XCTAssertEqual(try store.load(provider: "OpenAI"), "test")
  let attributes = try FileManager.default.attributesOfItem(atPath: store.url.path)
  XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
 }
}
