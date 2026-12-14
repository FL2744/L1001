import SwiftUI
import AppKit

struct NativeEditor: NSViewRepresentable {
 @Binding var text: String
 var size: Double
 var editable: Bool = true
 func makeCoordinator() -> Coordinator { Coordinator(self) }
 func makeNSView(context: Context) -> NSScrollView {
  let scroll = NSTextView.scrollableTextView()
  let view = scroll.documentView as! NSTextView
  view.delegate = context.coordinator; view.isRichText = false; view.allowsUndo = true
  view.usesFindBar = true; view.isIncrementalSearchingEnabled = true
  view.isAutomaticQuoteSubstitutionEnabled = false; view.isAutomaticDashSubstitutionEnabled = false
  view.isAutomaticTextReplacementEnabled = false; view.isAutomaticSpellingCorrectionEnabled = false
  view.textContainerInset = NSSize(width: 22, height: 22)
  view.autoresizingMask = [.width]; view.isHorizontallyResizable = false
  view.textContainer?.widthTracksTextView = true
  view.backgroundColor = .textBackgroundColor; view.textColor = .textColor
  view.string = text
  return scroll
 }
 func updateNSView(_ scroll: NSScrollView, context: Context) {
  context.coordinator.parent = self
  let view = scroll.documentView as! NSTextView
  if view.string != text {
   let selection = view.selectedRange(); view.string = text; view.undoManager?.removeAllActions()
   view.setSelectedRange(NSRange(location: min(selection.location, (text as NSString).length), length: 0))
  }
  view.font = .systemFont(ofSize: size); view.isEditable = editable
 }
 final class Coordinator: NSObject, NSTextViewDelegate {
  var parent: NativeEditor
  init(_ parent: NativeEditor) { self.parent = parent }
  func textDidChange(_ notification: Notification) { if let view = notification.object as? NSTextView { parent.text = view.string } }
 }
}
