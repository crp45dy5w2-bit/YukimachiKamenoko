<p align="center">
  <img src="docs/icon.png" width="128" alt="Yukimachi Kamenoko のアイコン">
</p>

<h1 align="center">Yukimachi Kamenoko</h1>

<p align="center">薬のかたちを、しずかに眺める。<br>雪の町の、薬のかめのこ（構造式）図鑑「ゆきまちかめのこ」（macOS）</p>

---

## できること

- **かめのこが描かれていく**：構造式が、筆で書くように端から現れます。原子の記号は明朝体で、くさびと破線の立体表記もそのまま描きます
- **身近な薬を95種類**：痛み止め、かぜ薬、花粉症、胃薬、睡眠薬、血圧、ステロイド、抗生物質など。商品名やひらがなでも探せます
- **入っていない薬も**：名前で [PubChem](https://pubchem.ncbi.nlm.nih.gov/) に聞きに行きます（英語の名前だと見つかりやすいです）
- **立体でくるくる**：球と棒の分子モデル。ドラッグで好きな向きに回せます
- **似た形の薬**：同じ骨格の仲間や、形の近い薬を小さな構造式つきで並べます
- **ふたつ並べて見比べ**：上下に並べて、分子式の差、分子量の差、形の近さを表示します
- **昼と夜**：夜にすると空が紺色になり、町の窓に灯りがともります

薬の飲み方や量は載せていません。形をながめて楽しむためのアプリです。

## ダウンロード

[Releases](../../releases/latest) から `YukimachiKamenoko.zip` をダウンロードしてください。macOS 14 以降（Apple シリコン / Intel）。

Apple の有料の署名を受けていないため、**はじめて開くときだけ** Mac が確認の画面を出します。
一度開こうとしたあと、**システム設定 → プライバシーとセキュリティ** のいちばん下にある **「このまま開く」** を押してください。
くわしい手順は[配布ページ](https://crp45dy5w2-bit.github.io/YukimachiKamenoko/)にあります。

## データについて

- 構造（2D・3D の座標）、分子式、分子量は PubChem から取っています。構造式と立体モデルはアプリが自分で描いています
- 説明文、分類、似た形のグループは、ねこもんく工房が書きました
- 「形の近さ」は、原子と結合を6つまでたどった道すじの重なりで計算しています（立体の向きは見ていません）

## 自分でビルドする

1. Xcode（16 以降）で `YukimachiKamenoko.xcodeproj` を開く
2. ⌘R で実行

薬を足すときは、`Tools/drugs_source.json` に書き足してから次を実行すると、`YukimachiKamenoko/Drugs.json` が作り直されます。

```bash
python3 Tools/fetch_pubchem.py
```

## フォルダの中身

| 場所 | 中身 |
| --- | --- |
| `YukimachiKamenoko/YukimachiKamenokoApp.swift` | 画面とキー操作（SwiftUI） |
| `YukimachiKamenoko/DrugStore.swift` | 薬の一覧、検索、似た形、PubChem へのたずね方 |
| `YukimachiKamenoko/Molecule.swift` | MOL ファイルの読みとり、構造式の形、形の指紋 |
| `YukimachiKamenoko/StructureView.swift` | かめのこを描くところ |
| `YukimachiKamenoko/Molecule3DView.swift` | 立体モデル（SceneKit） |
| `YukimachiKamenoko/Drugs.json` | 入っている95種類の薬 |
| `YukimachiKamenoko/SnowView.swift` | 降る雪 |
| `YukimachiKamenoko/CityscapeView.swift` | 町並みと、積もった雪 |
| `docs/` | 配布ページ（GitHub Pages） |
| `Tools/drugs_source.json` | 薬の名前と説明（ここに書き足す） |
| `Tools/fetch_pubchem.py` | PubChem から構造を取ってくるスクリプト |
| `Tools/make_icon.swift` | アイコンを描くスクリプト |
| `Tools/package_free.sh` | 配布用の zip を作るスクリプト |

姉妹アプリ：[Yukimachi](https://github.com/crp45dy5w2-bit/Yukimachi)（書く）、[Yukimachi Bunko](https://github.com/crp45dy5w2-bit/YukimachiBunko)（読む）、[Yukimachi Timer](https://github.com/crp45dy5w2-bit/YukimachiTimer)（はかる）、[Yukimachi Monitor](https://github.com/crp45dy5w2-bit/YukimachiMonitor)（見る）、[Yukimachi Chord](https://github.com/crp45dy5w2-bit/YukimachiChord)（弾く）、[Yukimachi Tantei](https://github.com/crp45dy5w2-bit/YukimachiTantei)（さがす）、[Yukimachi Kissa](https://github.com/crp45dy5w2-bit/YukimachiKissa)（話す）、[Yukimachi Yozora](https://github.com/crp45dy5w2-bit/YukimachiYozora)（見上げる）、[Yukimachi micro.](https://github.com/crp45dy5w2-bit/YukimachiMicro)（のぞく）、[Yukimachi cosmos.](https://github.com/crp45dy5w2-bit/YukimachiCosmos)（見届ける）、[Yukimachi atom.](https://github.com/crp45dy5w2-bit/YukimachiAtom)（くっつける）、[Yukimachi quanta.](https://github.com/crp45dy5w2-bit/YukimachiQuanta)（そそぐ）、[Yukimachi Law](https://github.com/crp45dy5w2-bit/YukimachiLaw)（引く）

## ライセンス

[MIT License](LICENSE)（構造データは PubChem によるものです）

---

<p align="center"><sub>POWERED BY CLAUDE CODE</sub></p>
