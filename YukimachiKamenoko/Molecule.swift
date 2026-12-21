import Foundation
import simd

/// MOL ファイル（V2000）から読んだ分子。原子の座標と、つながり方。
struct Molecule {
    struct Atom {
        var element: String
        var position: SIMD3<Double>
        var charge = 0
    }
    struct Bond {
        var a: Int
        var b: Int
        /// 1 = 単結合、2 = 二重、3 = 三重、4 = 芳香族
        var order: Int
        /// 1 = くさび（手前）、6 = 破線（奥）
        var stereo: Int
    }

    var atoms: [Atom] = []
    var bonds: [Bond] = []

    init?(molfile: String) {
        let lines = molfile.components(separatedBy: "\n")
        guard lines.count > 4 else { return nil }
        let counts = lines[3]
        guard let na = Int(counts.prefix(3).trimmingCharacters(in: .whitespaces)),
              let nb = Int(counts.dropFirst(3).prefix(3).trimmingCharacters(in: .whitespaces)),
              lines.count >= 4 + na + nb else { return nil }

        for i in 0..<na {
            let l = Array(lines[4 + i])
            guard l.count >= 34 else { return nil }
            let num = { (r: Range<Int>) in Double(String(l[r]).trimmingCharacters(in: .whitespaces)) ?? 0 }
            let el = String(l[31..<min(34, l.count)]).trimmingCharacters(in: .whitespaces)
            atoms.append(Atom(element: el, position: [num(0..<10), num(10..<20), num(20..<30)]))
        }
        for i in 0..<nb {
            let l = Array(lines[4 + na + i])
            guard l.count >= 9 else { return nil }
            let int = { (r: Range<Int>) in Int(String(l[r.clamped(to: 0..<l.count)]).trimmingCharacters(in: .whitespaces)) ?? 0 }
            bonds.append(Bond(a: int(0..<3) - 1, b: int(3..<6) - 1, order: int(6..<9), stereo: int(9..<12)))
        }
        // 電荷は「M  CHG」の行に書いてある
        for line in lines[(4 + na + nb)...] where line.hasPrefix("M  CHG") {
            let f = line.split(separator: " ").dropFirst(3).compactMap { Int($0) }
            for k in stride(from: 0, to: f.count - 1, by: 2) where f[k] - 1 < atoms.count {
                atoms[f[k] - 1].charge = f[k + 1]
            }
        }
        if atoms.isEmpty { return nil }
    }

    /// 原子ごとの、隣の原子の番号
    var neighbors: [[Int]] {
        var n = Array(repeating: [Int](), count: atoms.count)
        for b in bonds where b.a >= 0 && b.b >= 0 && b.a < atoms.count && b.b < atoms.count {
            n[b.a].append(b.b)
            n[b.b].append(b.a)
        }
        return n
    }
}

// MARK: - 2D の構造式に描くための形

/// 構造式として描く形。水素は消して数だけ覚えておき、炭素は角として描く。
struct Skeleton {
    struct Atom {
        var element: String
        var p: SIMD2<Double>
        var charge: Int
        /// くっついている水素の数（省いたもの）
        var hydrogens: Int
        /// 文字を書く原子か（炭素は書かない）
        var labeled: Bool
    }
    struct Bond {
        var a: Int
        var b: Int
        var order: Int
        var stereo: Int
        /// 二重結合の2本目を寄せる側（環の中心）。環でなければ nil
        var ringCenter: SIMD2<Double>?
        /// 描きはじめる時刻（0〜1）
        var start: Double = 0
    }

    var atoms: [Atom] = []
    var bonds: [Bond] = []
    /// 原子が見えはじめる時刻（0〜1）
    var atomStart: [Double] = []
    var bounds: (min: SIMD2<Double>, max: SIMD2<Double>) = ([0, 0], [1, 1])

    init(_ mol: Molecule) {
        let nb = mol.neighbors
        // 立体のくさびがついた水素だけは残す（ステロイドの H など）
        var keep = mol.atoms.map { $0.element != "H" }
        for b in mol.bonds where b.stereo != 0 {
            if mol.atoms[b.b].element == "H" { keep[b.b] = true }
            if mol.atoms[b.a].element == "H" { keep[b.a] = true }
        }
        // 水素だけの分子（H2 など）はそのまま
        if !keep.contains(true) { keep = keep.map { _ in true } }

        var index = Array(repeating: -1, count: mol.atoms.count)
        for (i, a) in mol.atoms.enumerated() where keep[i] {
            index[i] = atoms.count
            let h = nb[i].filter { mol.atoms[$0].element == "H" && !keep[$0] }.count
            let lonely = nb[i].filter { keep[$0] }.isEmpty
            atoms.append(Atom(element: a.element, p: [a.position.x, a.position.y], charge: a.charge, hydrogens: h,
                              labeled: a.element != "C" || a.charge != 0 || lonely))
        }
        for b in mol.bonds where b.a >= 0 && b.b >= 0 && b.a < index.count && b.b < index.count {
            let ia = index[b.a], ib = index[b.b]
            guard ia >= 0, ib >= 0 else { continue }
            bonds.append(Bond(a: ia, b: ib, order: b.order, stereo: b.stereo))
        }
        normalize()
        findRings()
        planDrawing()
    }

    /// 結合の長さがだいたい 1 になるようにそろえる
    private mutating func normalize() {
        let lengths = bonds.map { simd_distance(atoms[$0.a].p, atoms[$0.b].p) }.sorted()
        let median = lengths.isEmpty ? 1 : max(lengths[lengths.count / 2], 0.01)
        var lo = SIMD2<Double>(repeating: .infinity), hi = SIMD2<Double>(repeating: -.infinity)
        for i in atoms.indices {
            atoms[i].p /= median
            lo = simd_min(lo, atoms[i].p)
            hi = simd_max(hi, atoms[i].p)
        }
        bounds = (lo, hi)
    }

    /// 環に入っている二重結合は、2本目を環の内側に描く。そのための環さがし。
    private mutating func findRings() {
        var adj = Array(repeating: [(to: Int, bond: Int)](), count: atoms.count)
        for (k, b) in bonds.enumerated() {
            adj[b.a].append((b.b, k))
            adj[b.b].append((b.a, k))
        }
        for k in bonds.indices where bonds[k].order == 2 || bonds[k].order == 4 {
            // この結合を通らずに a から b へ行く最短の道 = いちばん小さい環
            let (s, t) = (bonds[k].a, bonds[k].b)
            var prev = Array(repeating: -1, count: atoms.count)
            prev[s] = s
            var queue = [s], head = 0, found = false
            while head < queue.count && !found {
                let u = queue[head]; head += 1
                for e in adj[u] where e.bond != k && prev[e.to] == -1 {
                    prev[e.to] = u
                    if e.to == t { found = true; break }
                    queue.append(e.to)
                }
            }
            guard found else { continue }
            var ring = [t], v = t
            while v != s { v = prev[v]; ring.append(v) }
            guard ring.count <= 8 else { continue }
            bonds[k].ringCenter = ring.map { atoms[$0].p }.reduce(.zero, +) / Double(ring.count)
        }
    }

    /// 端から順に、筆で描いていくような順番をつける
    private mutating func planDrawing() {
        guard !atoms.isEmpty else { return }
        var adj = Array(repeating: [(to: Int, bond: Int)](), count: atoms.count)
        for (k, b) in bonds.enumerated() {
            adj[b.a].append((b.b, k))
            adj[b.b].append((b.a, k))
        }
        var depth = Array(repeating: -1, count: atoms.count)
        var bondDepth = Array(repeating: 0, count: bonds.count)
        var maxDepth = 0
        // 左端の原子から、つながっている順に広げていく（離れた部分があればそこからも）
        let order = atoms.indices.sorted { atoms[$0].p.x < atoms[$1].p.x }
        for root in order where depth[root] == -1 {
            depth[root] = maxDepth
            var queue = [root], head = 0
            while head < queue.count {
                let u = queue[head]; head += 1
                for e in adj[u] {
                    if depth[e.to] == -1 {
                        depth[e.to] = depth[u] + 1
                        queue.append(e.to)
                    }
                    bondDepth[e.bond] = min(depth[u], depth[e.to])
                    maxDepth = max(maxDepth, depth[e.to])
                }
            }
            maxDepth += 1
        }
        let span = Double(max(maxDepth, 1))
        atomStart = depth.map { Double(max($0, 0)) / span }
        for k in bonds.indices { bonds[k].start = Double(bondDepth[k]) / span }
    }

    /// 水素を左に書くか（右側が混んでいるとき）
    func hydrogenOnLeft(_ i: Int) -> Bool {
        var dx = 0.0
        for b in bonds where b.a == i || b.b == i {
            let j = b.a == i ? b.b : b.a
            dx += atoms[j].p.x - atoms[i].p.x
        }
        return dx > 0.3
    }
}

// MARK: - 似た形をさがすための指紋

/// 原子と結合を最大6つまでたどった道すじを集めたもの。共通の道すじが多いほど似ている。
struct Fingerprint {
    let bits: Set<Int>

    init(_ mol: Molecule) {
        let heavy = mol.atoms.indices.filter { mol.atoms[$0].element != "H" }
        var isHeavy = Array(repeating: false, count: mol.atoms.count)
        for i in heavy { isHeavy[i] = true }
        var adj = Array(repeating: [(Int, Int)](), count: mol.atoms.count)
        for b in mol.bonds where b.a >= 0 && b.b >= 0 && isHeavy[b.a] && isHeavy[b.b] {
            let o = b.order == 4 ? 4 : b.order
            adj[b.a].append((b.b, o))
            adj[b.b].append((b.a, o))
        }
        var set = Set<Int>()
        var visited = Array(repeating: false, count: mol.atoms.count)
        func walk(_ u: Int, _ h: Int, _ len: Int) {
            set.insert(h)
            guard len < 6 else { return }
            visited[u] = true
            for (v, o) in adj[u] where !visited[v] {
                var hasher = Hasher()
                hasher.combine(h); hasher.combine(o); hasher.combine(mol.atoms[v].element)
                walk(v, hasher.finalize() & 0xFFFFF, len + 1)
            }
            visited[u] = false
        }
        for i in heavy {
            var hasher = Hasher()
            hasher.combine(mol.atoms[i].element)
            walk(i, hasher.finalize() & 0xFFFFF, 0)
        }
        bits = set
    }

    func similarity(_ other: Fingerprint) -> Double {
        let both = bits.intersection(other.bits).count
        let either = bits.count + other.bits.count - both
        return either == 0 ? 0 : Double(both) / Double(either)
    }
}
