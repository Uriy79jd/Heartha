import PencilKit
import SwiftUI

struct NotesApp: View {
    @Environment(Hub.self) private var hub
    @State private var open: UUID?
    @State private var drawing = false
    private var book: Notebook { hub.notebook }
    var body: some View {
        if hub.settings.guest { Empty(icon: "lock", title: "Hidden from guests", text: "Choose who you are to open notes.") { Wide(title: "Choose person", strong: true) { hub.stage.show(.people) }.frame(width: 220) } }
        else {
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    Wide(title: "New note", icon: "square.and.pencil") { let n = Note(); withAnimation(.settle) { book.notes.append(n); open = n.id; drawing = false } }
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(book.ordered) { n in
                                Tap(act: { withAnimation(.settle) { open = n.id; drawing = false } }) {
                                    HStack { VStack(alignment: .leading, spacing: 3) { Text(n.heading).font(.headline).lineLimit(1); Text(n.summary).secondary().lineLimit(1) }; Spacer(minLength: 0); if n.pinned { Image(systemName: "pin.fill").font(.footnote).foregroundStyle(Color.quiet) } }
                                        .padding(.horizontal, 18).frame(minHeight: 66).background(open == n.id ? Color.raised : .clear, in: .rect(cornerRadius: 20, style: .continuous))
                                }
                            }
                        }
                    }.scrollIndicators(.hidden).clipShape(.rect(cornerRadius: 20)).padding(6).panel(26)
                }.frame(width: 250)
                if let n = book.notes.first(where: { $0.id == open }) { page(n).id(n.id).transition(.opacity.combined(with: .offset(x: 24))) } else { VStack(spacing: 14) { Image(systemName: "note.text").font(.system(size: 60, weight: .thin)); Text("Leave a note for the house").font(.title2) }.foregroundStyle(Color.quiet).frame(maxWidth: .infinity, maxHeight: .infinity) }
            }.margins().onAppear { open = open ?? book.ordered.first?.id }
        }
    }
    private func page(_ n: Note) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                TextField("Title", text: Binding(get: { n.title }, set: { v in book.edit(n.id) { $0.title = v } }), prompt: Text("Title").foregroundStyle(Color.quiet)).font(.title.weight(.semibold)).submitLabel(.done)
                tool(drawing ? "keyboard" : "pencil.tip", drawing ? "Write" : "Draw") { withAnimation(.calm) { drawing.toggle() } }
                tool("checklist", "Add to checklist") { withAnimation(.calm) { drawing = false; book.edit(n.id) { $0.lines.append(.init()) } } }
                tool(n.pinned ? "pin.slash" : "pin", n.pinned ? "Unpin" : "Pin") { withAnimation(.calm) { book.edit(n.id) { $0.pinned.toggle() } } }
                Menu { Button("Delete note", systemImage: "trash", role: .destructive) { Feel.play(.off); withAnimation(.settle) { book.notes.removeAll { $0.id == n.id }; open = book.ordered.first?.id } } } label: { Image(systemName: "ellipsis").font(.title3).frame(width: 48, height: 48) }.accessibilityLabel("More")
            }.padding(.leading, 28).padding(.trailing, 12).padding(.top, 14)
            if drawing { Sketch(ink: n.ink) { d in book.edit(n.id) { $0.ink = d } } } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(n.lines) { l in line(n.id, l) }
                        TextField("Write something", text: Binding(get: { n.text }, set: { v in book.edit(n.id) { $0.text = v } }), prompt: Text("Write something").foregroundStyle(Color.quiet), axis: .vertical).font(.title3).lineSpacing(5).lineLimit(2...).padding(.top, 8)
                        if let d = n.ink.flatMap({ try? PKDrawing(data: $0) }), !d.strokes.isEmpty { Tap(act: { withAnimation(.calm) { drawing = true } }) { Image(uiImage: d.image(from: d.bounds.insetBy(dx: -10, dy: -10), scale: 2)).resizable().scaledToFit().frame(maxHeight: 200) }.accessibilityLabel("Drawing") }
                    }.padding(.horizontal, 28).padding(.vertical, 12)
                }.scrollIndicators(.hidden)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).panel(34).clipShape(.rect(cornerRadius: 34))
    }
    private func line(_ note: UUID, _ l: Note.Line) -> some View {
        func change(_ f: @escaping (inout Note.Line) -> Void) { book.edit(note) { n in if let i = n.lines.firstIndex(where: { $0.id == l.id }) { f(&n.lines[i]) } } }
        return HStack(spacing: 8) {
            Tap(l.done ? .off : .on, act: { withAnimation(.calm) { change { $0.done.toggle() } } }) { Image(systemName: l.done ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(l.done ? Color.quiet : .ink).contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 46, alignment: .leading) }.accessibilityLabel(l.done ? "Not done" : "Done")
            TextField("Item", text: Binding(get: { l.text }, set: { v in change { $0.text = v } }), prompt: Text("Item").foregroundStyle(Color.quiet)).font(.title3).strikethrough(l.done).foregroundStyle(l.done ? Color.quiet : .ink).submitLabel(.next).onSubmit { if !l.text.isEmpty { withAnimation(.calm) { book.edit(note) { $0.lines.append(.init()) } } } }
            Tap(.off, act: { withAnimation(.calm) { book.edit(note) { $0.lines.removeAll { $0.id == l.id } } } }) { Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(Color.quiet).frame(width: 44, height: 46) }.accessibilityLabel("Remove")
        }
    }
    private func tool(_ i: String, _ n: String, _ f: @escaping () -> Void) -> some View { Tap(act: f) { Image(systemName: i).font(.title3).contentTransition(.symbolEffect(.replace)).frame(width: 48, height: 48) }.accessibilityLabel(n) }
}

struct Sketch: View {
    let ink: Data?; let save: (Data) -> Void
    @State private var pen = 0
    @State private var undone = 0
    private let pens: [(String, UIColor)] = [("Ink", .label), ("Red", .systemRed), ("Blue", .systemBlue), ("Green", .systemGreen)]
    var body: some View {
        ZStack(alignment: .bottom) {
            Canvas(ink: ink, tool: pen < 0 ? PKEraserTool(.bitmap, width: 28) : PKInkingTool(.pen, color: pens[pen].1, width: 5), undone: undone, save: save)
            HStack(spacing: 4) {
                ForEach(pens.indices, id: \.self) { i in Tap(act: { withAnimation(.calm) { pen = i } }) { Circle().fill(Color(pens[i].1)).frame(width: 26, height: 26).padding(5).overlay { Circle().stroke(Color.ink.opacity(pen == i ? 0.8 : 0), lineWidth: 2) }.frame(width: 48, height: 48) }.accessibilityLabel(pens[i].0) }
                Tap(act: { pen = -1 }) { Image(systemName: pen < 0 ? "eraser.fill" : "eraser").font(.title3).frame(width: 48, height: 48) }.accessibilityLabel("Eraser")
                Tap(act: { undone += 1 }) { Image(systemName: "arrow.uturn.backward").font(.title3).frame(width: 48, height: 48) }.accessibilityLabel("Undo")
            }.padding(.horizontal, 10).pane(Capsule()).padding(.bottom, 14)
        }
    }
    private struct Canvas: UIViewRepresentable {
        let ink: Data?; let tool: any PKTool; let undone: Int; let save: (Data) -> Void
        final class Hand: NSObject, PKCanvasViewDelegate { var save: ((Data) -> Void)?; var undone = 0; func canvasViewDrawingDidChange(_ v: PKCanvasView) { save?(v.drawing.dataRepresentation()) } }
        func makeCoordinator() -> Hand { Hand() }
        func makeUIView(context: Context) -> PKCanvasView {
            let v = PKCanvasView(); v.drawingPolicy = .anyInput; v.backgroundColor = .clear; v.isOpaque = false; v.isScrollEnabled = false; v.tool = tool
            if let d = ink.flatMap({ try? PKDrawing(data: $0) }) { v.drawing = d }
            context.coordinator.undone = undone; v.delegate = context.coordinator
            let hand = context.coordinator, save = save; DispatchQueue.main.async { hand.save = save }
            return v
        }
        func updateUIView(_ v: PKCanvasView, context: Context) { v.tool = tool; if context.coordinator.undone != undone { context.coordinator.undone = undone; v.drawing = PKDrawing(strokes: v.drawing.strokes.dropLast()) } }
    }
}
