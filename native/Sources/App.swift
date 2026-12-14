import SwiftUI
import AppKit

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
 weak var workspace: Workspace?
 func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
  guard let workspace else { return .terminateNow }
  if workspace.busy && !workspace.confirm("Stop and quit?", "Completed translation chunks will be kept for resuming.") { return .terminateCancel }
  if workspace.busy { workspace.stop() }; workspace.saveRecovery(); return .terminateNow
 }
 func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
@main struct L1001App: App {
 @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
 @StateObject var workspace = Workspace()
 var body: some Scene {
  Window("L1001 — Translation workspace", id: "main") {
   MainView().environmentObject(workspace).frame(minWidth: 1080, minHeight: 740)
    .preferredColorScheme(workspace.appearance == "Dark" ? .dark : .light)
    .onAppear { delegate.workspace = workspace; NSApp.setActivationPolicy(.regular); NSApp.activate(ignoringOtherApps: true) }
  }.defaultSize(width: 1440, height: 940)
  .commands {
   CommandGroup(replacing: .newItem) {
    Button("New work") { workspace.newProject() }.keyboardShortcut("n").disabled(workspace.busy)
    Button("Open project…") { workspace.openProject() }.keyboardShortcut("o").disabled(workspace.busy)
    Button("Import source…") { workspace.importSource() }.keyboardShortcut("i").disabled(workspace.busy)
   }
   CommandGroup(replacing: .saveItem) {
    Button("Save project…") { workspace.saveProject() }.keyboardShortcut("s")
    Button("Save project as…") { workspace.saveProject(asNew: true) }.keyboardShortcut("s", modifiers: [.command, .shift])
   }
  }
 }
}
struct ActionStyle: ButtonStyle {
 @Environment(\.colorScheme) var scheme
 @Environment(\.isEnabled) var enabled
 func makeBody(configuration: Configuration) -> some View {
  configuration.label.padding(.horizontal, 14).padding(.vertical, 8)
   .foregroundStyle(scheme == .dark ? Color.black : Color.white)
   .background(scheme == .dark ? Color.white : Color.black, in: RoundedRectangle(cornerRadius: 6))
   .opacity(enabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
 }
}
struct Panel<Content: View>: View {
 var title: String
 @ViewBuilder var content: Content
 var body: some View { GroupBox { VStack(alignment: .leading, spacing: 14) { Caption(title: title); content }.padding(10).frame(maxWidth: .infinity, alignment: .leading) } }
}
struct Caption: View {
 var title: String
 var body: some View { Text(title.uppercased()).font(.system(size: 10, weight: .semibold, design: .monospaced)).tracking(1.4) }
}
struct Field: View {
 var title: String
 @Binding var value: String
 var body: some View { HStack { Text(title).foregroundStyle(.secondary).frame(width: 130, alignment: .leading); TextField(title, text: $value).textFieldStyle(.roundedBorder) } }
}
struct MainView: View {
 @EnvironmentObject var s: Workspace
 let tabs = ["Connection", "Workspace", "Guidance", "Activity"]
 var body: some View {
  VStack(spacing: 0) {
   header; Divider()
   HStack(spacing: 0) {
    sidebar; Divider()
    VStack(alignment: .leading, spacing: 18) {
     Picker("Workspace section", selection: $s.tab) { ForEach(0..<tabs.count, id: \.self) { Text(String(format: "%02d  %@", $0 + 1, tabs[$0])).tag($0) } }.pickerStyle(.segmented).labelsHidden()
     Group {
      switch s.tab {
      case 0: connection
      case 2: guidance
      case 3: activity
      default: editors
      }
     }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }.padding(22)
   }
  }.background(s.appearance == "Dark" ? Color.black : Color.white)
   .alert("L1001", isPresented: Binding(get: { !s.error.isEmpty }, set: { if !$0 { s.error = "" } })) { Button("OK") { s.error = "" } } message: { Text(s.error) }
 }
 var header: some View {
  HStack(alignment: .top) {
   VStack(alignment: .leading, spacing: 4) {
    HStack(alignment: .firstTextBaseline, spacing: 12) { Text("L1001").font(.system(size: 48, weight: .black)).tracking(-2.5); Text("Translator").font(.system(size: 28, weight: .light)) }
    Text("IMPORT → GUIDE → TRANSLATE → REFINE").font(.system(size: 9, design: .monospaced)).tracking(1.4)
   }; Spacer()
   VStack(alignment: .trailing, spacing: 10) {
    HStack(spacing: 7) { Circle().fill(s.busy ? Color.orange : Color.gray).frame(width: 7, height: 7); Caption(title: s.busy ? "Working · " + s.project.options.provider : s.project.options.provider); if s.busy { ProgressView().controlSize(.small) } }
    Text(s.status).font(.system(size: 11, design: .monospaced)).multilineTextAlignment(.trailing).lineLimit(2).frame(maxWidth: 460, minHeight: 30)
    Picker("Appearance", selection: $s.appearance) { Text("Light").tag("Light"); Text("Dark").tag("Dark") }.pickerStyle(.segmented).labelsHidden().frame(width: 145)
   }
  }.padding(24)
 }
 var sidebar: some View {
  VStack(alignment: .leading, spacing: 18) {
   Caption(title: "Current work")
   Text(s.project.options.title).font(.system(size: 18, weight: .semibold)).lineLimit(3)
   Text(s.project.filename).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).lineLimit(2)
   VStack(alignment: .leading, spacing: 10) {
    Button("Import source…", systemImage: "square.and.arrow.down") { s.importSource() }.disabled(s.busy)
    Button("Open project…", systemImage: "folder") { s.openProject() }.disabled(s.busy)
    Button("Save project…", systemImage: "square.and.arrow.up") { s.saveProject() }
    Button("New work", systemImage: "plus") { s.newProject() }.disabled(s.busy)
   }.buttonStyle(.borderless)
   Divider()
   VStack(alignment: .leading, spacing: 10) {
    Caption(title: "Translation route")
    Text(s.project.options.sourceLanguage).font(.callout)
    Image(systemName: "arrow.down").foregroundStyle(.secondary)
    Text(s.project.options.targetLanguage).font(.callout.weight(.medium))
    Text(s.project.options.model.isEmpty ? "Choose a model" : s.project.options.model).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
   }.padding(12).frame(maxWidth: .infinity, alignment: .leading).overlay(Rectangle().stroke(.gray.opacity(0.25)))
   if s.total > 0 { ProgressView(value: Double(s.completed), total: Double(s.total)); Text("\(s.completed) / \(s.total) chunks saved").font(.system(size: 10, design: .monospaced)) }
   Button("Translate / Resume", systemImage: "arrow.right") { s.translate() }.buttonStyle(ActionStyle()).disabled(s.busy || s.project.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
   if s.busy { Button("Stop operation", role: .destructive) { s.stop() } }
   Menu("Export target…") { ForEach(["docx", "rtf", "html", "md", "txt"], id: \.self) { format in Button(format.uppercased()) { s.exportTarget(format) } } }.disabled(s.busy || s.project.target.isEmpty)
   Spacer()
   Text("DOCX · HTML · MD · RTF · TXT").font(.system(size: 9, design: .monospaced))
   Text("Both columns use editable Markdown. Rich documents are normalized on import; basic structure and emphasis are retained.").font(.system(size: 11)).foregroundStyle(.secondary)
   Text("NATIVE MACOS · PYTHON ENGINE\nLOCAL RECOVERY + CHECKPOINTS").font(.system(size: 9, design: .monospaced)).lineSpacing(5).foregroundStyle(.secondary)
  }.padding(20).frame(width: 245)
 }
 var editors: some View {
  VStack(alignment: .leading, spacing: 14) {
   HStack { Text("Two languages. One workspace.").font(.system(size: 24, weight: .semibold)); Spacer(); Button("Translation guidance") { s.tab = 2 } }
   HStack {
    Text("Edit the source and refine the translated target side by side.").foregroundStyle(.secondary).font(.callout)
    Spacer(); Slider(value: $s.fontSize, in: 12...24, step: 1).frame(width: 100).accessibilityLabel("Editor font size")
   }
   HSplitView {
    editorColumn("Source", language: s.project.options.sourceLanguage, text: $s.project.source)
    editorColumn("Target", language: s.project.options.targetLanguage, text: $s.project.target)
   }
   HStack { Image(systemName: "checkmark.circle"); Text("Drafts save locally. Save a project to keep a named copy."); Spacer(); Text("⌘F Find · ⌘Z Undo") }.font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
  }
 }
 func editorColumn(_ title: String, language: String, text: Binding<String>) -> some View {
  VStack(spacing: 0) {
   HStack { Caption(title: title); Spacer(); Text(language).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary) }.padding(14)
   Divider(); NativeEditor(text: text, size: s.fontSize, editable: !s.busy)
   Divider(); HStack { Text("\(text.wrappedValue.split(whereSeparator: { $0.isWhitespace }).count) words"); Spacer(); Text(s.busy ? "Translation in progress" : "Markdown · Editable") }.font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).padding(12)
  }.frame(minWidth: 270, maxWidth: .infinity, maxHeight: .infinity).overlay(Rectangle().stroke(.gray.opacity(0.25)))
 }
 var connection: some View {
  ScrollView {
   VStack(alignment: .leading, spacing: 20) {
    Text("Your key. Your translation.").font(.system(size: 25, weight: .semibold))
    Text("Choose OpenAI or Virginia Tech ARC. Translation sends the source, guidance and continuity context to the selected provider.").foregroundStyle(.secondary)
    Panel(title: "API connection") {
     Picker("Provider", selection: Binding(get: { s.project.options.provider }, set: { s.project.options.provider = $0; s.switchProvider() })) { Text("OpenAI").tag("OpenAI"); Text("Virginia Tech ARC").tag("VT ARC") }.pickerStyle(.segmented).labelsHidden()
     Text(s.project.options.provider == "OpenAI" ? "https://api.openai.com/v1 · Responses API" : "https://llm-api.arc.vt.edu/api/v1 · Chat Completions").font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
     SecureField("Personal API key", text: $s.key).textFieldStyle(.roundedBorder)
     HStack { Button("Load saved key") { s.loadKey() }; Button("Save to dotfile") { s.saveKey() }.disabled(s.key.isEmpty); Button("Forget saved key") { s.forgetKey() }; Spacer(); Link("Get API key", destination: URL(string: s.project.options.provider == "OpenAI" ? "https://platform.openai.com/api-keys" : "https://llm.arc.vt.edu")!) }
     Text("Save stores your key in ~/.l1001-credentials.json, readable and writable only by your macOS account. OpenAI and VT ARC keys are stored separately. Keys are excluded from projects, checkpoints and recovery files.").font(.caption).foregroundStyle(.secondary)
    }
    Panel(title: "Model") {
     Field(title: "Model ID", value: $s.project.options.model)
     HStack { Button("Fetch available models") { s.fetchModels() }.disabled(s.key.isEmpty); if !s.models.isEmpty { Menu("Choose model") { ForEach(s.models, id: \.self) { model in Button(model) { s.project.options.model = model } } } } }
     Text("Model availability depends on your account. Choose a text model that supports the selected provider’s API.").font(.caption).foregroundStyle(.secondary)
     if s.project.options.provider == "OpenAI" { Picker("Reasoning effort", selection: $s.project.options.reasoning) { ForEach(["low", "medium", "high"], id: \.self) { Text($0.capitalized).tag($0) } } }
    }
   }.disabled(s.busy)
  }
 }
 var guidance: some View {
  ScrollView {
   VStack(spacing: 18) {
    Panel(title: "Work + languages") {
     Field(title: "Title", value: $s.project.options.title); Field(title: "Author", value: $s.project.options.author)
     Field(title: "Source language", value: $s.project.options.sourceLanguage); Field(title: "Source context", value: $s.project.options.sourceDetails); Field(title: "Target language", value: $s.project.options.targetLanguage)
    }
    Panel(title: "Translation guidance") {
     Picker("Style", selection: $s.project.options.style) { ForEach(Array(["Literal", "Faithful and balanced", "Domesticated", "Readable", "Accessible", "Literary", "Academic"].enumerated()), id: \.offset) { index, title in Text(title).tag(String(index + 1)) } }
     Text("Describe audience, regional variety, terminology, tone, formatting, or passages that need special care.").font(.caption).foregroundStyle(.secondary)
     NativeEditor(text: $s.project.options.guidance, size: 14, editable: !s.busy).frame(height: 150).overlay(Rectangle().stroke(.gray.opacity(0.25)))
    }
    Panel(title: "Long-work processing") {
     Stepper("Source tokens per chunk: \(s.project.options.chunkTokens)", value: $s.project.options.chunkTokens, in: 500...16000, step: 500)
     Text("Paragraph-aware chunks carry source and target context, continuity notes, and entity spellings forward. Completed chunks are saved atomically and reused when the source and settings match. Smaller chunks are useful for models with limited output length.").font(.caption).foregroundStyle(.secondary)
    }
    Panel(title: "Annotations + endnotes") {
     Toggle("Annotate first occurrences of named entities", isOn: $s.project.options.annotations)
     if s.project.options.annotations { Field(title: "Annotation scope", value: $s.project.options.annotationScope); Field(title: "Note guidance", value: $s.project.options.annotationGuidance); Text("Review generated notes for accuracy before publication.").font(.caption).foregroundStyle(.secondary) }
    }
   }.disabled(s.busy)
  }
 }
 var activity: some View {
  VStack(alignment: .leading, spacing: 18) {
   Text("Translation activity").font(.system(size: 25, weight: .semibold))
   Text(s.status).foregroundStyle(.secondary)
   ScrollView { Text(s.log.isEmpty ? "Translation progress and annotation warnings appear here." : s.log).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(16) }.background(.primary.opacity(0.03))
   Button("Show local checkpoints") { NSWorkspace.shared.open(s.support) }
  }
 }
}
