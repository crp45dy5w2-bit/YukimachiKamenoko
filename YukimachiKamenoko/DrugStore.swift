import Foundation
import SwiftUI

/// 薬ひとつぶんの情報。アプリに入っているもの（Drugs.json）と、PubChem でさがしたもの。
struct Drug: Codable, Identifiable, Hashable {
    var en: String
    var ja: String
    var group: String
    var family: String
    var brand: String
    var note: String
    var cid: Int
    var title: String
    var formula: String
    var weight: Double
    var iupac: String
    var mol2d: String?
    var mol3d: String?

    var id: Int { cid }
}

@MainActor
final class DrugStore: ObservableObject {
    nonisolated static let searchedGroup = "さがした薬"
    static let groups = ["痛み・熱", "眠気・せき・鼻", "アレルギー", "胃・おなか", "こころ・眠り",
                         "心臓・血管", "ホルモン・ステロイド", "糖尿病", "細菌・ウイルス", "そのほか", searchedGroup]

    let builtIn: [Drug]
    @Published private(set) var searched: [Drug] = []
    @Published private(set) var current: Drug
    /// 薬を変えた回数（雪が舞う合図）
    @Published private(set) var changes = 0
    /// 並べて比べる相手（nil なら1つだけ表示）
    @Published var partner: Drug?
    @Published var busy = false
    @Published var message: String?

    private var skeletons: [Int: Skeleton] = [:]
    private var molecules3D: [Int: Molecule] = [:]
    private var fingerprints: [Int: Fingerprint] = [:]

    init() {
        let url = Bundle.main.url(forResource: "Drugs", withExtension: "json")!
        builtIn = (try? JSONDecoder().decode([Drug].self, from: Data(contentsOf: url))) ?? []
        let saved = (try? JSONDecoder().decode([Drug].self, from: Data(contentsOf: Self.searchedURL))) ?? []
        let last = UserDefaults.standard.integer(forKey: "lastCID")
        current = (builtIn + saved).first { $0.cid == last } ?? builtIn.first { $0.en == "aspirin" } ?? builtIn[0]
        searched = saved
    }

    var all: [Drug] { builtIn + searched }

    /// 一覧に並べる順番
    var ordered: [Drug] {
        Self.groups.flatMap { g in all.filter { $0.group == g } }
    }

    func drugs(in group: String, matching query: String) -> [Drug] {
        all.filter { $0.group == group && matches($0, query) }
    }

    func show(_ d: Drug) {
        guard d != current else { return }
        current = d
        changes += 1
        message = nil
        UserDefaults.standard.set(d.cid, forKey: "lastCID")
    }

    // MARK: 比べる

    func setPartner(_ d: Drug?) {
        guard d != partner else { return }
        partner = d
        changes += 1
    }

    func startComparing() {
        setPartner(similar(to: current).first ?? ordered.first { $0 != current })
    }

    func swap() {
        guard let b = partner else { return }
        partner = current
        current = b
        changes += 1
        UserDefaults.standard.set(b.cid, forKey: "lastCID")
    }

    func stepPartner(_ delta: Int) {
        let list = ordered
        guard let b = partner, let i = list.firstIndex(of: b), !list.isEmpty else { return }
        setPartner(list[(i + delta + list.count) % list.count])
    }

    /// 形の近さ（0〜1）
    func likeness(_ a: Drug, _ b: Drug) -> Double? {
        guard let fa = fingerprint(a), let fb = fingerprint(b) else { return nil }
        return fa.similarity(fb)
    }

    /// 分子式のちがい。b は a より何が多くて何が少ないか（例：["＋Cl", "−H"]）
    static func formulaDifference(from a: String, to b: String) -> [String] {
        func count(_ f: String) -> [String: Int] {
            var out: [String: Int] = [:]
            let chars = Array(f)
            var i = 0
            while i < chars.count {
                guard chars[i].isUppercase else { i += 1; continue }
                var el = String(chars[i]); i += 1
                while i < chars.count, chars[i].isLowercase { el.append(chars[i]); i += 1 }
                var n = ""
                while i < chars.count, chars[i].isNumber { n.append(chars[i]); i += 1 }
                out[el, default: 0] += Int(n) ?? 1
            }
            return out
        }
        let ca = count(a), cb = count(b)
        // 炭素、水素、そのあとはアルファベット順（分子式の書き方と同じ）
        let order = Set(ca.keys).union(cb.keys).sorted { x, y in
            let rank = { (e: String) in e == "C" ? 0 : e == "H" ? 1 : 2 }
            return rank(x) != rank(y) ? rank(x) < rank(y) : x < y
        }
        return order.compactMap { el in
            let d = (cb[el] ?? 0) - (ca[el] ?? 0)
            guard d != 0 else { return nil }
            return (d > 0 ? "＋" : "−") + el + (abs(d) > 1 ? "\(abs(d))" : "")
        }
    }

    func step(_ delta: Int) {
        let list = ordered
        guard let i = list.firstIndex(of: current), !list.isEmpty else { return }
        show(list[(i + delta + list.count) % list.count])
    }

    // MARK: 形

    func skeleton(_ d: Drug) -> Skeleton? {
        if let s = skeletons[d.cid] { return s }
        guard let text = d.mol2d, let m = Molecule(molfile: text) else { return nil }
        let s = Skeleton(m)
        skeletons[d.cid] = s
        return s
    }

    func molecule3D(_ d: Drug) -> Molecule? {
        if let m = molecules3D[d.cid] { return m }
        guard let text = d.mol3d, let m = Molecule(molfile: text) else { return nil }
        molecules3D[d.cid] = m
        return m
    }

    private func fingerprint(_ d: Drug) -> Fingerprint? {
        if let f = fingerprints[d.cid] { return f }
        guard let text = d.mol2d, let m = Molecule(molfile: text) else { return nil }
        let f = Fingerprint(m)
        fingerprints[d.cid] = f
        return f
    }

    /// 似た形の薬。同じ骨格のなかまを先に、つぎに形が近いもの。
    func similar(to d: Drug, limit: Int = 6) -> [Drug] {
        let family = d.family.isEmpty ? [] : all.filter { $0.family == d.family && $0 != d }
        guard let me = fingerprint(d) else { return Array(family.prefix(limit)) }
        let near = all.filter { $0 != d && !family.contains($0) }
            .compactMap { o in fingerprint(o).map { (o, me.similarity($0)) } }
            .filter { $0.1 > 0.45 }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
        let sortedFamily = family.sorted { (fingerprint($0)?.similarity(me) ?? 0) > (fingerprint($1)?.similarity(me) ?? 0) }
        return Array((sortedFamily + near).prefix(limit))
    }

    // MARK: さがす

    func matches(_ d: Drug, _ query: String) -> Bool {
        let q = Self.fold(query)
        if q.isEmpty { return true }
        return [d.ja, d.en, d.title, d.brand, d.family, d.group].contains { Self.fold($0).contains(q) }
    }

    /// ひらがなをカタカナに、大文字を小文字に、空白をなくす
    static func fold(_ s: String) -> String {
        let k = s.applyingTransform(.hiraganaToKatakana, reverse: false) ?? s
        return k.lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "　", with: "")
    }

    /// 入っていない薬を、PubChem に名前でたずねる
    func searchOnline(_ name: String) async {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !busy else { return }
        busy = true
        message = "PubChem で「\(name)」をさがしています…"
        defer { busy = false }
        do {
            let d = try await PubChem.fetch(name)
            if let old = all.first(where: { $0.cid == d.cid }) {
                show(old)
            } else {
                searched.append(d)
                saveSearched()
                show(d)
            }
            message = nil
        } catch {
            message = name.unicodeScalars.contains { $0.value > 0x2E80 }
                ? "見つかりませんでした。英語の名前（例：aspirin）でさがすと見つかりやすいです。"
                : "見つかりませんでした。つづりを確かめるか、ネットのつながりを見てください。"
        }
    }

    func forget(_ d: Drug) {
        searched.removeAll { $0 == d }
        saveSearched()
        if current == d { show(builtIn[0]) }
        if partner == d { setPartner(nil) }
    }

    private static var searchedURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("YukimachiKamenoko", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("searched.json")
    }

    private func saveSearched() {
        try? JSONEncoder().encode(searched).write(to: Self.searchedURL, options: .atomic)
    }
}

/// PubChem（アメリカ国立生物工学情報センターの、だれでも使える化学データベース）
enum PubChem {
    private static let base = "https://pubchem.ncbi.nlm.nih.gov/rest/pug/compound"

    struct NotFound: Error {}

    static func fetch(_ name: String) async throws -> Drug {
        guard let q = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) else { throw NotFound() }
        let cids = try await text("\(base)/name/\(q)/cids/TXT")
        guard let cid = cids.split(whereSeparator: \.isWhitespace).first.flatMap({ Int($0) }) else { throw NotFound() }

        struct Table: Decodable { let PropertyTable: Props }
        struct Props: Decodable { let Properties: [P] }
        struct P: Decodable {
            let MolecularFormula: String?
            let MolecularWeight: String?
            let IUPACName: String?
            let Title: String?
        }
        let json = try await text("\(base)/cid/\(cid)/property/MolecularFormula,MolecularWeight,IUPACName,Title/JSON")
        guard let p = try JSONDecoder().decode(Table.self, from: Data(json.utf8)).PropertyTable.Properties.first else { throw NotFound() }
        let mol2d = try await text("\(base)/cid/\(cid)/SDF?record_type=2d")
        let mol3d = try? await text("\(base)/cid/\(cid)/SDF?record_type=3d")
        func cut(_ s: String?) -> String? { s.map { ($0.components(separatedBy: "M  END").first ?? $0) + "M  END\n" } }
        let title = p.Title ?? name
        return Drug(en: title, ja: title, group: DrugStore.searchedGroup, family: "", brand: "", note: "",
                    cid: cid, title: title, formula: p.MolecularFormula ?? "", weight: Double(p.MolecularWeight ?? "") ?? 0,
                    iupac: p.IUPACName ?? "", mol2d: cut(mol2d), mol3d: cut(mol3d))
    }

    private static func text(_ url: String) async throws -> String {
        guard let u = URL(string: url) else { throw NotFound() }
        var req = URLRequest(url: u, timeoutInterval: 20)
        req.setValue("YukimachiKamenoko", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200, let s = String(data: data, encoding: .utf8) else { throw NotFound() }
        return s
    }
}
