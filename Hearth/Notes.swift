import SwiftUI
import PencilKit

struct Note: Codable, Identifiable, Equatable {
    struct Item: Codable, Identifiable, Equatable { var id = UUID(); var text: String; var done = false }
    var id = UUID()
    var title = "", body = "", items: [Item] = [], ink: Data?, pinned = false, edited = Date()
    var name: String { !title.isEmpty ? title : body.split(separator: "\n").first.map(String.init) ?? items.first?.text ?? (ink == nil ? "New note" : "Drawing") }
    var preview: String { items.isEmpty ? (body.isEmpty ? (ink == nil ? "No text yet" : "Drawing") : body.replacingOccurrences(of: "\n", with: " ")) : "\(items.filter(\.done).count) of \(items.count) done" }
}

/// Notes for the whole house, kept in one file on this device.
@MainActor @Observable final class NotesStore {
    var notes: [Note] = [] { didSet { if notes != oldValue { saveSoon() } } }
    var saves = true
    private var job: Task<Void, Never>?
    private static let file = URL.documentsDirectory.appending(path: "notes.json")
    init() { if let d = try? Data(contentsOf: Self.file), let n = try? JSONDecoder().decode([Note].self, from: d) { notes = n } }
    var sorted: [Note] { notes.sorted { $0.pinned != $1.pinned ? $0.pinned : $0.edited > $1.edited } }
    func add(_ n: Note = Note()) -> UUID { notes.append(n); return n.id }
    func remove(_ id: UUID) { notes.removeAll { $0.id == id } }
    func update(_ id: UUID, _ f: (inout Note) -> Void) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        var n = notes[i]; f(&n); if n != notes[i] { n.edited = Date(); notes[i] = n }
    }
    private func saveSoon() {
        guard saves else { return }
        job?.cancel()
        job = Task { [notes] in try? await Task.sleep(for: .milliseconds(350)); if !Task.isCancelled, let d = try? JSONEncoder().encode(notes) { try? d.write(to: Self.file, options: .atomic) } }
    }
    func flush() { guard saves, let d = try? JSONEncoder().encode(notes) else { return }; try? d.write(to: Self.file, options: .atomic) }
}

/// The list stays on the left and the open note fills the rest, so both are always in reach.
struct NotesApp: View {
    @Environment(NotesStore.self) private var store
    @Environment(Prefs.self) private var prefs
    @Environment(\.insets) private var insets
    @State private var open: UUID?
    @State private var drawing = false
    @State private var query = ""
    @State private var fresh = ""
    @FocusState private var typing: Bool
    var body: some View {
        if prefs.isGuest { PageScroll { VStack(alignment: .leading, spacing: 8) { Text("Notes are hidden").font(.title2.bold()); Text("Choose a person to open them.").foregroundStyle(.white.opacity(0.85)) }.card() } } else {
            HStack(spacing: 14) {
                list.frame(width: 250)
                if let id = open, store.notes.contains(where: { $0.id == id }) { editor(id).id(id).transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity)) } else { blank }
            }
            .padding(.leading, max(22, insets.leading)).padding(.trailing, max(22, insets.trailing)).padding(.top, 6).padding(.bottom, max(20, insets.bottom) + 4)
            .onAppear { if open == nil { open = store.sorted.first?.id } }
            .onDisappear { store.flush() }
        }
    }
    private var list: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 8) { Image(systemName: "magnifyingglass"); TextField("Search", text: $query, prompt: hint("Search")).autocorrectionDisabled() }.padding(.horizontal, 14).frame(height: 46).glassEffect(.regular, in: .capsule)
                RoundButton(symbol: "square.and.pencil", label: "New note", kind: .on) { withAnimation(.spring(duration: 0.4, bounce: 0.2)) { drawing = false; query = ""; open = store.add() } }
            }
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(store.sorted.filter { query.isEmpty || ($0.title + $0.body + $0.items.map(\.text).joined()).localizedCaseInsensitiveContains(query) }) { n in
                        Press { withAnimation(.spring(duration: 0.4, bounce: 0.15)) { drawing = false; open = n.id } } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 5) { if n.pinned { Image(systemName: "pin.fill").font(.caption) }; Text(n.name).font(.headline).lineLimit(1) }
                                Text(n.preview).font(.subheadline).opacity(0.78).lineLimit(1)
                            }
                            .foregroundStyle(open == n.id ? .black : .white).padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background(open == n.id ? AnyShapeStyle(prefs.accent.gradient) : AnyShapeStyle(.white.opacity(0.1)), in: .rect(cornerRadius: 20, style: .continuous))
                        }.transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                }
            }.scrollIndicators(.hidden).clipShape(.rect(cornerRadius: 20))
        }
    }
    private var blank: some View {
        VStack(spacing: 12) { Image(systemName: "note.text").font(.system(size: 56)).foregroundStyle(prefs.accent.gradient); Text("Leave a note for the house").font(.title2.bold()); Text("Type, make a checklist or draw with your finger.").foregroundStyle(.white.opacity(0.82)) }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func editor(_ id: UUID) -> some View {
        let n = store.notes.first { $0.id == id } ?? Note()
        return VStack(spacing: 0) {
            HStack(spacing: 4) {
                TextField("Title", text: Binding(get: { n.title }, set: { v in store.update(id) { $0.title = v } }), prompt: Text("Title").foregroundStyle(.black.opacity(0.4))).font(.title2.bold()).focused($typing).submitLabel(.done)
                tool(drawing ? "text.alignleft" : "scribble.variable", drawing ? "Text" : "Draw") { typing = false; withAnimation(.snappy) { drawing.toggle() } }
                tool("checklist", "Add checklist item") { withAnimation(.snappy) { drawing = false; store.update(id) { $0.items.append(.init(text: "")) } } }
                tool(n.pinned ? "pin.slash" : "pin", n.pinned ? "Unpin" : "Pin") { withAnimation(.snappy) { store.update(id) { $0.pinned.toggle() } } }
                Menu { Button("Delete note", systemImage: "trash", role: .destructive) { Touch.shared.play(.off); withAnimation(.snappy) { store.remove(id); open = store.sorted.first?.id } } } label: { Image(systemName: "ellipsis").font(.title3.weight(.semibold)).frame(width: 44, height: 44) }.accessibilityLabel("More")
            }.padding(.leading, 20).padding(.trailing, 8).padding(.top, 8)
            if drawing { Ink(data: n.ink) { d in store.update(id) { $0.ink = d } }.transition(.opacity) } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(n.items) { i in
                            HStack(spacing: 10) {
                                Press(kind: i.done ? .off : .on) { withAnimation(.snappy) { store.update(id) { x in if let k = x.items.firstIndex(where: { $0.id == i.id }) { x.items[k].done.toggle() } } } } label: { Image(systemName: i.done ? "checkmark.circle.fill" : "circle").font(.title2).contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 44) }.accessibilityLabel(i.done ? "Mark not done" : "Mark done")
                                TextField("Item", text: Binding(get: { i.text }, set: { v in store.update(id) { x in if let k = x.items.firstIndex(where: { $0.id == i.id }) { x.items[k].text = v } } }), prompt: Text("Item").foregroundStyle(.black.opacity(0.4)))
                                    .font(.title3).strikethrough(i.done).opacity(i.done ? 0.5 : 1).submitLabel(.next).onSubmit { if !i.text.isEmpty { withAnimation(.snappy) { store.update(id) { $0.items.append(.init(text: "")) } } } }
                                Press(kind: .off) { withAnimation(.snappy) { store.update(id) { $0.items.removeAll { $0.id == i.id } } } } label: { Image(systemName: "xmark").font(.subheadline.bold()).opacity(0.45).frame(width: 44, height: 44) }.accessibilityLabel("Remove item")
                            }.padding(.leading, -10)
                        }
                        TextField("Write something", text: Binding(get: { n.body }, set: { v in store.update(id) { $0.body = v } }), prompt: Text("Write something").foregroundStyle(.black.opacity(0.4)), axis: .vertical).font(.title3).lineLimit(3...)
                        if let d = n.ink, let img = try? PKDrawing(data: d), !img.bounds.isEmpty { Press { withAnimation(.snappy) { drawing = true } } label: { Image(uiImage: img.image(from: img.bounds.insetBy(dx: -8, dy: -8), scale: 2)).resizable().scaledToFit().frame(maxHeight: 220) }.accessibilityLabel("Edit drawing") }
                    }.padding(20)
                }.scrollIndicators(.hidden)
            }
        }
        .foregroundStyle(.black).tint(.black).environment(\.colorScheme, .light)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(red: 1, green: 0.985, blue: 0.95), in: .rect(cornerRadius: 30, style: .continuous)).clipShape(.rect(cornerRadius: 30))
    }
    private func tool(_ s: String, _ l: String, _ f: @escaping () -> Void) -> some View { Press(action: f) { Image(systemName: s).font(.title3.weight(.semibold)).contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 44) }.accessibilityLabel(l) }
}

struct Ink: View {
    let data: Data?; let changed: (Data) -> Void
    @State private var color = 0
    @State private var erase = false
    @State private var undo = 0
    private let colors: [UIColor] = [.black, .systemRed, .systemOrange, .systemGreen, .systemBlue, .systemPurple]
    var body: some View {
        ZStack(alignment: .bottom) {
            InkCanvas(data: data, tool: erase ? PKEraserTool(.bitmap, width: 26) : PKInkingTool(.pen, color: colors[color], width: 5), undo: undo, changed: changed)
            HStack(spacing: 4) {
                ForEach(colors.indices, id: \.self) { i in Press { withAnimation(.snappy) { color = i; erase = false } } label: { Circle().fill(Color(colors[i])).frame(width: 26, height: 26).padding(4).overlay { Circle().stroke(.black.opacity(!erase && color == i ? 0.7 : 0), lineWidth: 2.5) }.frame(width: 40, height: 44) }.accessibilityLabel(["Black", "Red", "Orange", "Green", "Blue", "Purple"][i]) }
                Press { erase.toggle() } label: { Image(systemName: erase ? "eraser.fill" : "eraser").font(.title3).frame(width: 44, height: 44) }.accessibilityLabel("Eraser")
                Press { undo += 1 } label: { Image(systemName: "arrow.uturn.backward").font(.title3).frame(width: 44, height: 44) }.accessibilityLabel("Undo")
            }.padding(.horizontal, 10).background(.black.opacity(0.07), in: .capsule).padding(.bottom, 12)
        }
    }
}
struct InkCanvas: UIViewRepresentable {
    let data: Data?; let tool: any PKTool; let undo: Int; let changed: (Data) -> Void
    final class Box: NSObject, PKCanvasViewDelegate {
        var changed: (Data) -> Void = { _ in }; var undo = 0; var ready = false
        func canvasViewDrawingDidChange(_ v: PKCanvasView) { if ready { changed(v.drawing.dataRepresentation()) } }
    }
    func makeCoordinator() -> Box { Box() }
    func makeUIView(context: Context) -> PKCanvasView {
        let v = PKCanvasView(); v.drawingPolicy = .anyInput; v.backgroundColor = .clear; v.isOpaque = false; v.isScrollEnabled = false; v.overrideUserInterfaceStyle = .light
        if let data, let d = try? PKDrawing(data: data) { v.drawing = d }
        v.delegate = context.coordinator; v.tool = tool; context.coordinator.undo = undo
        DispatchQueue.main.async { context.coordinator.ready = true }
        return v
    }
    func updateUIView(_ v: PKCanvasView, context: Context) {
        let c = context.coordinator; c.changed = changed; v.tool = tool
        if c.undo != undo { c.undo = undo; if !v.drawing.strokes.isEmpty { var d = v.drawing; d.strokes.removeLast(); v.drawing = d } }
    }
}
