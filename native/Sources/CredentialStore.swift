import Foundation
import Darwin

/// A provider-key map, stored outside projects in an owner-only JSON dotfile.
struct CredentialStore {
 let url: URL
 init(url: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".l1001-credentials.json")) { self.url = url }
 private func failure(_ message: String) -> NSError {
  NSError(domain: "L1001.Credentials", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
 }
 private func read() throws -> [String: String] {
  let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
  if descriptor < 0 {
   if errno == ENOENT { return [:] }
   throw failure("Could not open the credentials dotfile. It must be a regular file owned by you, not a symbolic link.")
  }
  let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
  defer { try? handle.close() }
  var info = stat()
  guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
        info.st_uid == getuid(), info.st_nlink == 1 else {
   throw failure("The credentials dotfile must be a regular file owned by you, with no extra links.")
  }
  guard fchmod(descriptor, mode_t(0o600)) == 0 else { throw failure("Could not restrict credentials file permissions to your account.") }
  guard let data = try handle.readToEnd(), let values = try? JSONDecoder().decode([String: String].self, from: data) else {
   throw failure("The credentials dotfile is not valid JSON. Correct it before saving; it has not been overwritten.")
  }
  return values
 }
 func load(provider: String) throws -> String? { try read()[provider] }
 func save(_ key: String, provider: String) throws {
  var values = try read(); values[provider] = key
  try write(values)
 }
 func remove(provider: String) throws {
  var values = try read(); values.removeValue(forKey: provider)
  try write(values)
 }
 private func write(_ values: [String: String]) throws {
  let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
  let data = try encoder.encode(values)
  var template = Array((url.path + ".XXXXXX").utf8CString)
  let descriptor = mkstemp(&template)
  guard descriptor >= 0 else { throw failure("Could not create the credentials dotfile.") }
  let temporary = String(cString: template)
  let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
  defer { try? handle.close(); unlink(temporary) }
  guard fchmod(descriptor, mode_t(0o600)) == 0 else { throw failure("Could not set private credentials file permissions.") }
  try handle.write(contentsOf: data)
  try handle.synchronize()
  try handle.close()
  guard rename(temporary, url.path) == 0 else { throw failure("Could not save the credentials dotfile.") }
 }
}
