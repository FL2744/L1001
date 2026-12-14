import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct Options: Codable {
 var title = "Untitled work"
 var author = ""
 var sourceLanguage = "Auto-detect"
 var sourceDetails = ""
 var targetLanguage = "English"
 var guidance = ""
 var provider = "OpenAI"
 var model = "gpt-6-luna"
 var style = "2"
 var chunkTokens = 3500
 var annotations = false
 var annotationScope = "Named people, places, organizations, works, events, objects, and concepts"
 var annotationGuidance = "Use one to three concise sentences per annotation."
 var reasoning = "medium"
}
struct Project: Codable {
 var version = 1
 var id = UUID().uuidString
 var source = ""
 var target = ""
 var filename = "No source imported"
 var options = Options()
}

@MainActor final class Workspace: ObservableObject {
 @Published var project = Project() { didSet { scheduleSave() } }
 @Published var key = ""
 @Published var models: [String] = []
 @Published var tab = 1
 @Published var busy = false
 @Published var status = "Import a document or begin writing."
 @Published var error = ""
 @Published var completed = 0
 @Published var total = 0
 @Published var log = ""
 @Published var appearance = "Light"
 @Published var fontSize: Double = 16
 var process: Process?
 var operationID = UUID()
 var saveTask: Task<Void, Never>?
 var fileURL: URL?
 let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("L1001", isDirectory: true)
 var recoveryURL: URL { support.appendingPathComponent("Recovery.l1001") }
 var checkpointURL: URL { support.appendingPathComponent("Checkpoints").appendingPathComponent(project.id) }
 init() {
  do {
   try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
   if FileManager.default.fileExists(atPath: recoveryURL.path) {
    project = try JSONDecoder().decode(Project.self, from: Data(contentsOf: recoveryURL))
    status = "Recovered your last workspace."
   }
  } catch { self.error = "Could not restore workspace: \(error.localizedDescription)" }
 }
 func scheduleSave() {
  saveTask?.cancel()
  saveTask = Task { try? await Task.sleep(for: .milliseconds(500)); guard !Task.isCancelled else { return }; saveRecovery() }
 }
 func saveRecovery() {
  do { try JSONEncoder().encode(project).write(to: recoveryURL, options: .atomic) }
  catch { self.error = "Could not save recovery: \(error.localizedDescription)" }
 }
 func confirm(_ title: String, _ message: String) -> Bool {
  let alert = NSAlert(); alert.messageText = title; alert.informativeText = message
  alert.addButton(withTitle: "Continue"); alert.addButton(withTitle: "Cancel")
  return alert.runModal() == .alertFirstButtonReturn
 }
 func newProject() {
  guard !busy, confirm("Start a new work?", "Save the current project first if you want to keep it. The recovery copy will be replaced.") else { return }
  project = Project(); fileURL = nil; completed = 0; total = 0; status = "New workspace"; log = ""
 }
 func saveProject(asNew: Bool = false) {
  if fileURL == nil || asNew {
   let panel = NSSavePanel(); panel.allowedContentTypes = [UTType(filenameExtension: "l1001") ?? .data]; panel.nameFieldStringValue = project.options.title + ".l1001"
   guard panel.runModal() == .OK, let url = panel.url else { return }; fileURL = url
  }
  do { try JSONEncoder().encode(project).write(to: fileURL!, options: .atomic); status = "Project saved" }
  catch { self.error = error.localizedDescription }
 }
 func openProject() {
  guard !busy else { return }
  let panel = NSOpenPanel(); panel.allowedContentTypes = [UTType(filenameExtension: "l1001") ?? .data]
  guard panel.runModal() == .OK, let url = panel.url else { return }
  do {
   let loaded = try JSONDecoder().decode(Project.self, from: Data(contentsOf: url))
   guard loaded.version == 1 else { throw NSError(domain: "L1001", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unsupported project version."]) }
   guard confirm("Open this project?", "Save your current work first if you want to keep it.") else { return }
   project = loaded; fileURL = url; key = ""; models = []; completed = 0; total = 0; status = "Project opened"
  } catch { self.error = error.localizedDescription }
 }
 func importSource() {
  guard !busy else { return }
  let panel = NSOpenPanel(); panel.allowedContentTypes = ["docx", "html", "htm", "md", "markdown", "rtf", "txt"].compactMap { UTType(filenameExtension: $0) }
  guard panel.runModal() == .OK, let url = panel.url else { return }
  guard project.source.isEmpty || confirm("Replace source?", "This starts a new translation work. Save the current project first to keep both columns.") else { return }
  run(["action": "import", "path": url.path]) { [weak self] event in
   guard let self, event["type"] as? String == "result", let text = event["text"] as? String else { return }
   let oldOptions = self.project.options
   self.project = Project(); self.project.options = oldOptions
   self.project.source = text; self.project.filename = url.lastPathComponent; self.project.options.title = url.deletingPathExtension().lastPathComponent
   self.fileURL = nil; self.status = "Source imported"; self.tab = 1; self.completed = 0; self.total = 0
  }
 }
 func exportTarget(_ format: String) {
  let panel = NSSavePanel(); panel.allowedContentTypes = [UTType(filenameExtension: format) ?? .data]; panel.nameFieldStringValue = project.options.title + " — " + project.options.targetLanguage + "." + format
  guard panel.runModal() == .OK, let url = panel.url else { return }
  run(["action": "export", "path": url.path, "text": project.target, "title": project.options.title, "language": project.options.targetLanguage]) { [weak self] event in
   if event["type"] as? String == "result" { self?.status = "Exported \(url.lastPathComponent)" }
  }
 }
 func switchProvider() {
  key = ""; models = []
  project.options.model = project.options.provider == "OpenAI" ? "gpt-6-luna" : ""
 }
 func fetchModels() {
  guard !key.isEmpty else { error = "Enter your provider API key first."; return }
  run(["action": "models", "provider": project.options.provider, "key": key]) { [weak self] event in
   if let values = event["models"] as? [String] { self?.models = values; self?.status = "Loaded \(values.count) models" }
  }
 }
 func translate() {
  guard !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { tab = 0; error = "Enter your API key in Connection."; return }
  guard !project.options.model.isEmpty else { tab = 0; error = "Choose a model in Connection."; return }
  guard project.target.isEmpty || confirm("Translate or resume?", "The generated translation will replace the target column, including manual edits. Save a project copy first to retain those edits. Matching completed chunks will be reused.") else { return }
  do {
   let options = try JSONSerialization.jsonObject(with: JSONEncoder().encode(project.options))
   saveRecovery(); log = ""; completed = 0; total = 0
   run(["action": "translate", "source": project.source, "options": options, "key": key, "workspace": checkpointURL.path]) { [weak self] event in
    guard let self else { return }
    if let count = event["completed"] as? Int { self.completed = count }
    if let count = event["total"] as? Int { self.total = count }
    if let message = event["message"] as? String { self.status = message; self.log += message + "\n" }
    if let text = event["text"] as? String { self.project.target = text }
    if event["type"] as? String == "result" {
     let entities = event["entities"] as? Int ?? 0
     self.status = "Translation complete · \(entities) annotated entities"
     if let warnings = event["warnings"] as? [String] { self.log += warnings.joined(separator: "\n") }
     self.saveRecovery()
    }
   }
  } catch { self.error = error.localizedDescription }
 }
 func stop() {
  operationID = UUID(); process?.terminate(); process = nil; busy = false; saveRecovery()
  status = "Stopped. Completed chunks are saved; Translate / Resume continues them."
 }
 func run(_ request: [String: Any], receive: @escaping @MainActor ([String: Any]) -> Void) {
  guard !busy else { return }
  let job = Process(); let input = Pipe(); let output = Pipe()
  let packaged = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/engine/l1001-engine")
  if FileManager.default.isExecutableFile(atPath: packaged.path) { job.executableURL = packaged }
  else {
   let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
   job.executableURL = root.appendingPathComponent(".venv/bin/python3")
   job.arguments = [root.appendingPathComponent("engine/bridge.py").path]
  }
  job.standardInput = input; job.standardOutput = output; job.standardError = FileHandle.nullDevice
  let token = UUID(); operationID = token
  do {
   let data = try JSONSerialization.data(withJSONObject: request) + Data([10])
   try job.run(); process = job; busy = true; status = "Working…"
   // Keep large document writes off the main thread, and drain output concurrently.
   DispatchQueue.global(qos: .userInitiated).async {
    do { try input.fileHandleForWriting.write(contentsOf: data); try input.fileHandleForWriting.close() }
    catch { try? input.fileHandleForWriting.close() }
   }
   DispatchQueue.global(qos: .userInitiated).async { [weak self] in
    var buffer = Data(); var sawError = false; var sawResult = false
    while true {
     let block = output.fileHandleForReading.availableData
     if block.isEmpty { break }
     buffer.append(block)
     while let newline = buffer.firstIndex(of: 10) {
      let line = buffer[..<newline]; buffer.removeSubrange(...newline)
      guard let event = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { continue }
      let kind = event["type"] as? String
      if kind == "error" { sawError = true }
      if kind == "result" || kind == "models" { sawResult = true }
      DispatchQueue.main.async {
       guard let self, self.operationID == token else { return }
       if kind == "error" { self.error = event["message"] as? String ?? "Operation failed"; self.status = "Stopped with an error. Completed chunks are retained." }
       else { receive(event) }
      }
     }
    }
    job.waitUntilExit()
    let failed = !sawError && (!sawResult || job.terminationStatus != 0)
    DispatchQueue.main.async {
     guard let self, self.operationID == token else { return }
     self.busy = false; self.process = nil
     if failed { self.error = "The Python engine stopped unexpectedly. Completed chunks are retained. Rebuild the app if its bundled runtime is missing."; self.status = "Engine stopped" }
    }
   }
  } catch { self.error = "Could not start the Python engine: \(error.localizedDescription)"; busy = false }
 }
 let credentials = CredentialStore()
 func saveKey() {
  let value = key.trimmingCharacters(in: .whitespacesAndNewlines)
  guard !value.isEmpty else { return }
  do { try credentials.save(value, provider: project.options.provider); key = value; status = "Key saved to ~/.l1001-credentials.json" }
  catch { self.error = error.localizedDescription }
 }
 func loadKey() {
  do {
   guard let value = try credentials.load(provider: project.options.provider), !value.isEmpty else {
    error = "No saved key for \(project.options.provider) in ~/.l1001-credentials.json."; return
   }
   key = value; status = "Key loaded from ~/.l1001-credentials.json"
  } catch { self.error = error.localizedDescription }
 }
 func forgetKey() {
  do { try credentials.remove(provider: project.options.provider); key = ""; status = "Provider key removed from the dotfile" }
  catch { self.error = error.localizedDescription }
 }
}
