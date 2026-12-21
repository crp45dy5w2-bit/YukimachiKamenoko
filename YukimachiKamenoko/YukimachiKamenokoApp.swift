import SwiftUI

@main
struct YukimachiKamenokoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("Yukimachi Kamenoko", id: "main") {
            KamenokoScreen().frame(minWidth: 430, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 480, height: 800)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

private let mincho = "Hiragino Mincho ProN"

struct KamenokoScreen: View {
    @StateObject private var store = DrugStore()
    @AppStorage("night") private var night = false
    @AppStorage("solid") private var solid = false
    @State private var query = ""
    @State private var listing = false
    /// 一覧で選んだ薬をどちらに出すか（0 = 上・ふだんの薬、1 = 下・比べる相手）
    @State private var pickSlot = 0
    @FocusState private var searching: Bool

    private var p: Palette { Palette(night: night) }
    private var text: Color { night ? Color(red: 0.88, green: 0.90, blue: 0.95) : Color(white: 0.18) }

    var body: some View {
        ZStack {
            sky
            CityscapeView(night: night, level: 0.45)
            SnowView(strums: store.changes, night: night)

            VStack(spacing: 0) {
                searchBar
                if listing || !query.isEmpty {
                    shelf.padding(.top, 10)
                } else if let b = store.partner {
                    comparePage(store.current, b)
                } else {
                    page
                }
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 20)
            .padding(.top, 34)
            .padding(.bottom, 64)
            .frame(maxHeight: .infinity, alignment: .top)

            VStack {
                Spacer()
                HStack(spacing: 8) {
                    Link(destination: URL(string: "https://pubchem.ncbi.nlm.nih.gov/compound/\(store.current.cid)")!) {
                        Text("構造データ：PubChem")
                            .font(.custom(mincho, size: 10)).foregroundStyle(p.iconWeak)
                    }
                    .help("PubChem でこの物質のページを開く")
                    Spacer()
                    RoundButton(symbol: listing ? "xmark" : "list.bullet", help: listing ? "一覧を閉じる" : "薬の一覧") {
                        listing.toggle()
                        pickSlot = 0
                        if !listing { query = ""; searching = false }
                    }
                    RoundButton(symbol: store.partner == nil ? "rectangle.split.1x2" : "rectangle",
                                help: store.partner == nil ? "ふたつ並べて比べる" : "比べるのをやめる") {
                        listing = false
                        query = ""
                        if store.partner == nil { store.startComparing() } else { store.setPartner(nil) }
                    }
                    RoundButton(symbol: solid ? "hexagon" : "cube", help: solid ? "かめのこ（構造式）で見る" : "立体で見る") { solid.toggle() }
                    RoundButton(symbol: night ? "moon.stars" : "sun.max", help: night ? "昼にする" : "夜にする") { night.toggle() }
                }
                .padding(16)
            }
        }
        .ignoresSafeArea()
        .environment(\.night, night)
        .preferredColorScheme(night ? .dark : .light)
        .background(WindowSetup(onKey: handle))
    }

    private var sky: some View {
        LinearGradient(colors: night ? [Palette.nightSkyTop, Palette.nightSkyBottom] : [.white, Color(red: 0.89, green: 0.92, blue: 0.97)],
                       startPoint: .top, endPoint: .bottom)
    }

    // MARK: さがす

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundStyle(p.icon)
            TextField("", text: $query, prompt: Text("薬の名前・商品名・英語名").foregroundColor(p.iconWeak))
                .textFieldStyle(.plain)
                .font(.custom(mincho, size: 14))
                .focused($searching)
                .onSubmit(submit)
            if store.busy {
                ProgressView().controlSize(.small)
            } else if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(p.iconWeak)
                }
                .buttonStyle(.plain).help("消す")
            }
        }
        .padding(.horizontal, 12).frame(height: 34)
        .background(p.panel, in: Capsule())
        .overlay(Capsule().stroke(p.panelStroke))
    }

    private func submit() {
        let hits = store.all.filter { store.matches($0, query) }
        if let first = hits.first {
            open(first)
        } else {
            let q = query
            Task {
                await store.searchOnline(q)
                if store.message == nil { query = ""; listing = false }
            }
        }
    }

    private func open(_ d: Drug) {
        if pickSlot == 1 { store.setPartner(d) } else { store.show(d) }
        pickSlot = 0
        query = ""
        listing = false
        searching = false
    }

    // MARK: 一覧

    private var shelf: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if store.partner != nil {
                    Text(pickSlot == 1 ? "下に並べる薬を選んでください" : "上に並べる薬を選んでください")
                        .font(.custom(mincho, size: 13).weight(.semibold)).foregroundStyle(text)
                }
                let groups = DrugStore.groups.map { ($0, store.drugs(in: $0, matching: query)) }.filter { !$0.1.isEmpty }
                ForEach(groups, id: \.0) { g, list in
                    VStack(alignment: .leading, spacing: 7) {
                        Text(g).font(.custom(mincho, size: 12).weight(.semibold)).foregroundStyle(p.icon)
                        Flow(spacing: 6) {
                            ForEach(list) { d in chip(d, small: false) }
                        }
                    }
                }
                if groups.isEmpty && !query.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("アプリの中には見つかりませんでした。")
                        Text("return キーで、PubChem（公開の化学データベース）から「\(query)」をさがします。英語の名前のほうが見つかりやすいです。")
                            .foregroundStyle(p.icon)
                    }
                    .font(.custom(mincho, size: 13)).foregroundStyle(text)
                    .padding(.top, 8)
                }
                if let m = store.message {
                    Text(m).font(.custom(mincho, size: 12)).foregroundStyle(p.icon)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
        .scrollIndicators(.never)
    }

    private func chip(_ d: Drug, small: Bool) -> some View {
        let on = d == (pickSlot == 1 ? store.partner : store.current)
        return Button { open(d) } label: {
            Text(d.ja)
                .font(.custom(mincho, size: small ? 12 : 13).weight(on ? .bold : .regular))
                .foregroundStyle(text)
                .padding(.horizontal, 10).frame(height: small ? 24 : 27)
                .background(p.panel, in: Capsule())
                .background(on ? p.selectedFill : .clear, in: Capsule())
                .overlay(Capsule().stroke(on ? p.icon : p.panelStroke, lineWidth: on ? 1.3 : 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain).focusable(false)
        .contextMenu {
            if d.group == DrugStore.searchedGroup {
                Button("一覧から消す", role: .destructive) { store.forget(d) }
            }
        }
    }

    // MARK: 薬のページ

    private var page: some View {
        let d = store.current
        return VStack(spacing: 0) {
            structure(d)
                .frame(height: 300)
                .padding(.top, 6)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header(d)
                    about(d)
                    similar(d)
                    Text("この画面は形を眺めるためのものです。薬の飲み方は、医師・薬剤師や添付文書にしたがってください。")
                        .font(.custom(mincho, size: 10)).foregroundStyle(p.iconWeak)
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.never)
        }
    }

    // MARK: ふたつ並べる

    private func comparePage(_ a: Drug, _ b: Drug) -> some View {
        VStack(spacing: 0) {
            half(a, slot: 0).padding(.top, 12)
            HStack(spacing: 10) {
                Rectangle().fill(p.divider).frame(height: 1)
                Button { store.swap() } label: {
                    Image(systemName: "arrow.up.arrow.down").font(.system(size: 11, weight: .medium)).foregroundStyle(p.icon)
                        .frame(width: 26, height: 26)
                        .background(p.panel, in: Circle()).overlay(Circle().stroke(p.panelStroke))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain).focusable(false).help("上と下を入れかえる").accessibilityLabel("上と下を入れかえる")
                Rectangle().fill(p.divider).frame(height: 1)
            }
            .padding(.vertical, 2)
            half(b, slot: 1)
            differences(a, b).padding(.top, 8)
        }
    }

    private func half(_ d: Drug, slot: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                pickSlot = slot
                listing = true
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(d.ja).font(.custom(mincho, size: 20).weight(.semibold)).foregroundStyle(text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    formula(d.formula).font(.custom(mincho, size: 12))
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(p.iconWeak)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).focusable(false)
            .help(slot == 0 ? "上の薬をえらぶ（← → キーでも）" : "下の薬をえらぶ（↑ ↓ キーでも）")
            if !d.family.isEmpty {
                Text(d.family).font(.custom(mincho, size: 11)).foregroundStyle(p.icon)
            }
            structure(d, arrows: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func differences(_ a: Drug, _ b: Drug) -> some View {
        let diff = DrugStore.formulaDifference(from: a.formula, to: b.formula)
        let dw = b.weight - a.weight
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                if let l = store.likeness(a, b) {
                    Text("形の近さ \(Int((l * 100).rounded()))%")
                }
                Text(String(format: "分子量 %@%.2f", dw >= 0 ? "＋" : "−", abs(dw)))
                    .foregroundStyle(p.icon)
            }
            .font(.custom(mincho, size: 13)).foregroundStyle(text)
            Text(diff.isEmpty
                 ? ((store.likeness(a, b) ?? 0) > 0.99
                    ? "分子式もつながり方も同じ。ちがうのは立体の向き（くさびと破線）です。"
                    : "分子式はまったく同じ。ちがうのは原子のつながり方です。")
                 : "下は上より \(diff.joined(separator: "　"))")
                .font(.custom(mincho, size: 13)).foregroundStyle(text)
                .fixedSize(horizontal: false, vertical: true)
            if !a.family.isEmpty && a.family == b.family {
                Text("どちらも「\(a.family)」").font(.custom(mincho, size: 12)).foregroundStyle(p.icon)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(p.panel, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.panelStroke))
    }

    @ViewBuilder
    private func structure(_ d: Drug, arrows: Bool = true) -> some View {
        ZStack {
            if solid {
                if let m = store.molecule3D(d) {
                    Molecule3DView(molecule: m, key: "\(d.cid)", night: night)
                        .help("ドラッグで回せます（ピンチで拡大）")
                } else {
                    VStack(spacing: 8) {
                        if let s = store.skeleton(d) {
                            StructureView(skeleton: s, night: night, animated: false).opacity(0.35)
                        }
                    }
                    .overlay(Text("大きな分子なので、PubChem に立体のデータがありません")
                        .font(.custom(mincho, size: 12)).foregroundStyle(p.icon))
                }
            } else if let s = store.skeleton(d) {
                StructureView(skeleton: s, night: night).id(d.cid)
            }
        }
        .overlay(alignment: .leading) { if arrows { arrow("chevron.left", "前の薬（← キー）") { store.step(-1) } } }
        .overlay(alignment: .trailing) { if arrows { arrow("chevron.right", "次の薬（→ キー）") { store.step(1) } } }
    }

    private func arrow(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(p.iconWeak)
                .frame(width: 26, height: 70).contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false).help(help).accessibilityLabel(help)
        .offset(x: symbol == "chevron.left" ? -14 : 14)
    }

    private func header(_ d: Drug) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(d.ja)
                .font(.custom(mincho, size: 28).weight(.semibold))
                .foregroundStyle(text)
                .lineLimit(2).minimumScaleFactor(0.6)
                .textSelection(.enabled)
            if d.ja != d.title || d.group != DrugStore.searchedGroup {
                Text(d.title).font(.custom(mincho, size: 13)).foregroundStyle(p.icon)
            }
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                formula(d.formula)
                Text(String(format: "分子量 %.2f", d.weight))
                    .font(.custom(mincho, size: 13)).foregroundStyle(p.icon)
            }
            .padding(.top, 2)
        }
    }

    /// C9H8O4 の数字を小さく下げて書く
    private func formula(_ f: String) -> Text {
        var out = Text("")
        var digits = ""
        func flush() {
            if !digits.isEmpty {
                out = out + Text(digits).font(.custom(mincho, size: 11)).baselineOffset(-3)
                digits = ""
            }
        }
        for ch in f {
            if ch.isNumber { digits.append(ch); continue }
            flush()
            if ch == "+" || ch == "-" {
                out = out + Text(ch == "+" ? "+" : "−").font(.custom(mincho, size: 11)).baselineOffset(7)
            } else {
                out = out + Text(String(ch)).font(.custom(mincho, size: 16))
            }
        }
        flush()
        return out.foregroundColor(text)
    }

    private func about(_ d: Drug) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                tag(d.group)
                if !d.family.isEmpty { tag(d.family) }
            }
            if !d.note.isEmpty {
                Text(d.note).font(.custom(mincho, size: 14)).foregroundStyle(text)
                    .lineSpacing(5).fixedSize(horizontal: false, vertical: true)
            }
            if !d.brand.isEmpty {
                Text("商品名の例：\(d.brand)").font(.custom(mincho, size: 12)).foregroundStyle(p.icon)
            }
            if d.note.isEmpty && !d.iupac.isEmpty {
                Text(d.iupac).font(.custom(mincho, size: 11)).foregroundStyle(p.icon)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }

    private func tag(_ s: String) -> some View {
        Text(s).font(.custom(mincho, size: 11)).foregroundStyle(p.icon)
            .padding(.horizontal, 8).frame(height: 20)
            .overlay(Capsule().stroke(p.divider))
    }

    @ViewBuilder
    private func similar(_ d: Drug) -> some View {
        let list = store.similar(to: d)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("似た形の薬").font(.custom(mincho, size: 12).weight(.semibold)).foregroundStyle(p.icon)
                    .padding(.top, 4)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                    ForEach(list) { o in thumbnail(o) }
                }
            }
        }
    }

    private func thumbnail(_ d: Drug) -> some View {
        Button { open(d) } label: {
            VStack(spacing: 2) {
                if let s = store.skeleton(d) {
                    StructureView(skeleton: s, night: night, animated: false)
                        .frame(height: 70)
                }
                Text(d.ja).font(.custom(mincho, size: 11)).foregroundStyle(text).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(6)
            .background(p.panel, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(p.panelStroke))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusable(false)
        .help("\(d.ja)を見る（右クリックで、並べて比べる）")
        .contextMenu {
            Button("\(store.current.ja)と並べて比べる") { store.setPartner(d) }
        }
    }

    // MARK: キーボード

    private func handle(_ e: NSEvent) -> Bool {
        switch e.keyCode {
        case 123 where !listing && query.isEmpty: store.step(-1)
        case 124 where !listing && query.isEmpty: store.step(1)
        case 125 where !listing && query.isEmpty && store.partner != nil: store.stepPartner(1)
        case 126 where !listing && query.isEmpty && store.partner != nil: store.stepPartner(-1)
        case 53 where listing || !query.isEmpty: listing = false; query = ""; searching = false; pickSlot = 0
        default:
            // 文字を打ちはじめたら、さがす欄へ
            if !searching, let c = e.characters, c.count == 1, c.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) }) {
                searching = true
                query += c
                return true
            }
            return false
        }
        return true
    }
}

// MARK: - 部品

/// 左から並べて、入りきらなければ次の行へ
struct Flow: Layout {
    var spacing: CGFloat

    private func place(_ width: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], size: CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, points: [CGPoint] = []
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width { x = 0; y += row + spacing; row = 0 }
            points.append(CGPoint(x: x, y: y))
            x += s.width + spacing
            row = max(row, s.height)
        }
        return (points, CGSize(width: width, height: y + row))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(proposal.width ?? 300, subviews).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, q) in zip(subviews, place(bounds.width, subviews).points) {
            v.place(at: CGPoint(x: bounds.minX + q.x, y: bounds.minY + q.y), proposal: .unspecified)
        }
    }
}

struct RoundButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @Environment(\.night) private var night

    var body: some View {
        let p = Palette(night: night)
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(p.icon)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .help(help)
        .accessibilityLabel(help)
        .padding(4)
        .background(p.panel, in: Circle())
        .overlay(Circle().stroke(p.panelStroke))
    }
}

/// 窓の見た目を整えて、打ったキーを受けとる（文字の欄に入力中は、そちらにまかせる）
struct WindowSetup: NSViewRepresentable {
    let onKey: (NSEvent) -> Bool

    func makeNSView(context: Context) -> WindowHook { WindowHook() }
    func updateNSView(_ view: WindowHook, context: Context) { view.onKey = onKey }

    final class WindowHook: NSView {
        var onKey: ((NSEvent) -> Bool)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard let window else { return }
            window.backgroundColor = .white
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.collectionBehavior.insert(.fullScreenPrimary)
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                guard let self, let window = self.window, e.window === window, window.attachedSheet == nil,
                      e.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return e }
                // 文字の欄で打っているときは、esc 以外はそのまま渡す
                if window.firstResponder is NSTextView, e.keyCode != 53 { return e }
                return self.onKey?(e) == true ? nil : e
            }
        }
    }
}
