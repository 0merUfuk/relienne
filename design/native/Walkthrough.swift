// Design renderer (not the app): every Game Canvas screen and state in the approved System type.
// Type and SF Symbols are real; window chrome and controls are drawn to look native (the app uses real controls).
// Build: swiftc -O -parse-as-library Walkthrough.swift -o walk && ./walk <thumbDir> <outDir>
import SwiftUI
import AppKit

nonisolated(unsafe) var thumbs = ""
nonisolated(unsafe) var usedSymbols = Set<String>()

func hex(_ v: UInt32, _ a: Double = 1) -> Color {
    Color(.sRGB, red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255, opacity: a)
}

struct P {
    let dark: Bool
    var wall: Color { dark ? hex(0x1E1E20) : hex(0xF7F6F3) }
    var side: Color { dark ? hex(0x2A2A2D) : hex(0xECEBE7) }
    var card: Color { dark ? hex(0x2A2A2D) : .white }
    var pop: Color { dark ? hex(0x303034) : hex(0xFCFCFB) }
    var segOn: Color { dark ? .white.opacity(0.17) : .white }
    var l1: Color { dark ? .white.opacity(0.92) : .black.opacity(0.88) }
    var l2: Color { dark ? .white.opacity(0.58) : .black.opacity(0.56) }
    var l3: Color { dark ? .white.opacity(0.40) : .black.opacity(0.40) }
    var sep: Color { dark ? .white.opacity(0.09) : .black.opacity(0.09) }
    var fill: Color { dark ? .white.opacity(0.06) : .black.opacity(0.045) }
    var acc: Color { dark ? hex(0xFF5A3C) : hex(0xE8432A) }
    var accText: Color { dark ? hex(0xFF6E52) : hex(0xC9351F) }
    var accSoft: Color { acc.opacity(dark ? 0.16 : 0.10) }
}

// B · System type scale
func fDisplay() -> Font { .system(size: 28, weight: .bold) }
func fSection(_ s: CGFloat = 19) -> Font { .system(size: s, weight: .bold) }
func fLabel(_ s: CGFloat = 13.5) -> Font { .system(size: s, weight: .semibold) }
func fBody(_ s: CGFloat = 13, _ w: Font.Weight = .regular) -> Font { .system(size: s, weight: w) }
func fFact(_ s: CGFloat = 11, _ w: Font.Weight = .regular) -> Font { .system(size: s, weight: w).monospacedDigit() }

struct T: View { let s: String; let f: Font; let c: Color; init(_ s: String, _ f: Font, _ c: Color) { self.s = s; self.f = f; self.c = c }; var body: some View { Text(s).font(f).foregroundStyle(c) } }
struct Sym: View {
    let n: String; var s: CGFloat = 13; var w: Font.Weight = .regular
    var body: some View { let _ = usedSymbols.insert(n); return Image(systemName: n).font(.system(size: s, weight: w)) }
}
struct Thumb: View {
    let name: String; let w: CGFloat; let h: CGFloat; var r: CGFloat = 6
    var body: some View {
        Group {
            if let i = NSImage(contentsOfFile: "\(thumbs)/\(name).jpg") { Image(nsImage: i).resizable().aspectRatio(contentMode: .fill) }
            else { let _ = fputs("MISSING IMAGE \(name)\n", stderr); Color.pink }
        }.frame(width: w, height: h).clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
    }
}
extension View {
    func lift(_ o: Double = 0.12, _ r: CGFloat = 9, _ y: CGFloat = 4) -> some View { shadow(color: .black.opacity(o), radius: r, y: y) }
    func panel(_ p: P, _ r: CGFloat = 12) -> some View { background(RoundedRectangle(cornerRadius: r, style: .continuous).fill(p.pop).lift(p.dark ? 0.55 : 0.2, 22, 10)).overlay(RoundedRectangle(cornerRadius: r, style: .continuous).stroke(p.sep, lineWidth: 1)) }
}

// MARK: controls
struct Pin: View {
    let p: P; let kind: String
    var body: some View {
        HStack(spacing: 5) {
            switch kind {
            case "Locked": Circle().fill(p.acc).frame(width: 7, height: 7)
            case "Chosen": Circle().strokeBorder(p.l2, lineWidth: 1.5).frame(width: 7, height: 7)
            default: Circle().fill(p.l3).frame(width: 5, height: 5)
            }
            T(kind, fBody(11, kind == "Candidate" ? .medium : .semibold), kind == "Locked" ? p.accText : (kind == "Chosen" ? p.l2 : p.l3))
        }.fixedSize()
    }
}
struct Btn: View {
    let p: P; let s: String; var primary = false; var icon: String? = nil
    var body: some View {
        HStack(spacing: 5) { if let icon { Sym(n: icon, s: 12) }; Text(s).font(fBody(12.5, primary ? .semibold : .medium)) }
            .foregroundStyle(primary ? .white : p.l1).padding(.horizontal, 14).frame(height: 28)
            .background(Capsule().fill(primary ? p.acc : p.fill)).fixedSize()
    }
}
struct Seg: View {
    let p: P; let items: [String]; let on: Int; var icons: [String] = []
    var body: some View {
        HStack(spacing: 2) {
            ForEach(items.indices, id: \.self) { i in
                HStack(spacing: 5) { if i < icons.count { Sym(n: icons[i], s: 12) }; Text(items[i]).font(fBody(12.5, .medium)) }
                    .foregroundStyle(p.l1).padding(.horizontal, 13).frame(height: 26)
                    .background(Capsule().fill(i == on ? p.segOn : .clear).shadow(color: .black.opacity(i == on ? 0.16 : 0), radius: 1.5, y: 0.5))
            }
        }.padding(3).background(Capsule().fill(p.fill)).fixedSize()
    }
}
struct Toggle_: View { let p: P; let on: Bool; var body: some View { Capsule().fill(on ? p.acc : p.fill).frame(width: 36, height: 20).overlay(alignment: on ? .trailing : .leading) { Circle().fill(.white).frame(width: 16, height: 16).padding(2).lift(0.3, 1.5, 1) } } }
struct Check: View { let p: P; let on: Bool; var body: some View { RoundedRectangle(cornerRadius: 4).fill(on ? p.acc : .clear).frame(width: 16, height: 16).overlay { if on { Sym(n: "checkmark", s: 10, w: .bold).foregroundStyle(.white) } else { RoundedRectangle(cornerRadius: 4).stroke(p.l3, lineWidth: 1.5) } } } }
struct Lights: View { var body: some View { HStack(spacing: 8) { ForEach([0xFF5F57, 0xFEBC2E, 0x28C840] as [UInt32], id: \.self) { Circle().fill(hex($0)).frame(width: 12, height: 12) } } } }

// MARK: chrome
struct Sidebar: View {
    let p: P; var sel = "Everything"; var need = 1
    func row(_ icon: String, _ name: String, _ trailing: String = "", on: Bool = false, accent: Bool = false, badge: Bool = false, dim: Bool = false) -> some View {
        HStack(spacing: 9) {
            Sym(n: icon).foregroundStyle(accent ? p.acc : p.l2).frame(width: 18)
            T(name, fBody(13), dim ? p.l2 : p.l1); Spacer()
            if badge { Text(trailing).font(fFact(11, .semibold)).foregroundStyle(.white).frame(width: 18, height: 18).background(Circle().fill(p.acc)) }
            else { T(trailing, fFact(12), p.l3) }
        }.padding(.horizontal, 10).frame(height: 28).background(RoundedRectangle(cornerRadius: 7).fill(on ? p.fill : .clear))
    }
    func head(_ s: String) -> some View { T(s, fBody(11, .semibold), p.l3).padding(.leading, 10).padding(.top, 12).padding(.bottom, 4) }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Lights().padding(.leading, 8).padding(.bottom, 16)
            row("exclamationmark.circle", "Needs You", "\(need)", on: sel == "Needs You", accent: true, badge: need > 0)
            row("square.grid.2x2", "Everything", "101", on: sel == "Everything")
            head("Topics")
            ForEach([("sun.max", "Environment", "6"), ("building.2", "Tower", "4"), ("rectangle.split.3x1", "Platform", "2"), ("wrench.and.screwdriver", "Tools", "5"), ("macwindow", "HUD & UI", "9"), ("person", "Characters", "6")], id: \.1) { r in
                row(r.0, r.1, r.2, on: sel == r.1)
            }
            Spacer()
            p.sep.frame(height: 1)
            head("Games")
            row("gamecontroller", "Skyscraper Cleaners", on: true); row("gamecontroller", "Kurye Kulesi", "paused", dim: true)
        }.padding(8).frame(width: 232).background(RoundedRectangle(cornerRadius: 12).fill(p.side)).padding(8)
    }
}
struct RoundButton: View { let p: P; let icon: String; var on = false; var body: some View { Sym(n: icon, s: 14).foregroundStyle(p.l1).frame(width: 32, height: 32).background(Circle().fill(on ? p.sep : p.fill)) } }
struct Toolbar: View {
    let p: P; var mode = 0; var title = "Skyscraper Cleaners"; var sub: String; var back = false; var search: String? = nil; var inspector = true
    var body: some View {
        HStack(spacing: 10) {
            RoundButton(p: p, icon: back ? "chevron.left" : "sidebar.left")
            VStack(alignment: .leading, spacing: 1) { T(title, fBody(14, .bold), p.l1); T(sub, fFact(11), p.l2) }.fixedSize()
            Spacer(minLength: 8)
            Seg(p: p, items: ["Library", "Canvas"], on: mode, icons: ["square.grid.2x2", "point.3.connected.trianglepath.dotted"])
            Spacer(minLength: 8)
            if let search {
                HStack(spacing: 7) { Sym(n: "magnifyingglass", s: 12).foregroundStyle(p.l2); T(search, fBody(13), p.l1); p.acc.frame(width: 1.5, height: 15); Spacer() }
                    .padding(.horizontal, 11).frame(width: 210, height: 32).background(Capsule().fill(p.card)).overlay(Capsule().stroke(p.acc, lineWidth: 1.5)).background(Capsule().stroke(p.accSoft, lineWidth: 6))
            } else { RoundButton(p: p, icon: "magnifyingglass") }
            RoundButton(p: p, icon: "plus"); RoundButton(p: p, icon: "sidebar.right", on: inspector)
        }.padding(.horizontal, 14).frame(height: 58)
    }
}

// MARK: inspector
struct Inspector<C: View>: View {
    let p: P; var tab = 0; @ViewBuilder let content: () -> C
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Spacer(); Seg(p: p, items: ["Info", "Activity"], on: tab); Spacer() }.frame(height: 58)
            content().padding(.horizontal, 18)
            Spacer(minLength: 0)
        }.frame(width: 300).overlay(alignment: .leading) { p.sep.frame(width: 1) }
    }
}
struct Form_: View {
    let p: P; let rows: [(String, String)]; var linkKey = "Decided on"
    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { i in
                HStack(spacing: 8) { T(rows[i].0, fBody(12.5), p.l2); Spacer(); T(rows[i].1, fFact(12, .medium), rows[i].0 == linkKey ? p.accText : p.l1) }.padding(.vertical, 8)
                if i < rows.count - 1 { p.sep.frame(height: 1) }
            }
        }.padding(.horizontal, 12).background(RoundedRectangle(cornerRadius: 10).fill(p.fill))
    }
}
struct StatusMenu: View {
    let p: P; let value: String
    var body: some View { HStack(spacing: 6) { Pin(p: p, kind: value); Sym(n: "chevron.up.chevron.down", s: 9).foregroundStyle(p.l3) }.padding(.horizontal, 10).frame(height: 24).background(Capsule().fill(p.fill)).fixedSize() }
}
struct InfoDecision: View {
    let p: P; var image = "sunset"; var variants = ["pSunset", "sunset", "pCity"]; var name = "Sunset light"; var status = "Locked"; var quote: String? = "“Yes, lock them.”"; var by = "You · 29 Nov · Times Of Day page"
    var rows: [(String, String)] = [("Iteration", "iter-101 · S1 + S2"), ("In Unity", "Env_Sunset"), ("Decided on", "Times Of Day ↗"), ("Cost", "$0.07")]
    var links: [(String, String, String)] = []
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Thumb(name: image, w: 264, h: 160, r: 8)
            if !variants.isEmpty { HStack(spacing: 6) { ForEach(variants.indices, id: \.self) { i in Thumb(name: variants[i], w: 60, h: 38, r: 5).overlay { if i == 0 { RoundedRectangle(cornerRadius: 7).stroke(p.acc, lineWidth: 2).padding(-3) } } } }.padding(.top, 10) }
            T(name, fSection(20), p.l1).padding(.top, 15)
            StatusMenu(p: p, value: status).padding(.top, 7)
            if let quote { T(quote, fBody(14), p.l1).padding(.top, 13); T(by, fFact(11), p.l3).padding(.top, 4) }
            Form_(p: p, rows: rows).padding(.top, 14)
            if !links.isEmpty {
                T("Connections", fBody(11, .semibold), p.l3).padding(.top, 16).padding(.bottom, 5)
                ForEach(links.indices, id: \.self) { i in HStack(spacing: 8) { Sym(n: links[i].0, s: 11).foregroundStyle(p.l2); T(links[i].1, fBody(12), p.l2); T(links[i].2, fBody(12, .medium), p.l1) }.padding(.vertical, 3) }
            }
        }
    }
}
struct Prompt: View { let p: P; let title: String; let text: String; var body: some View { VStack(alignment: .leading, spacing: 5) { T(title, fBody(11, .semibold), p.l3); T(text, fBody(11.5), p.l2).fixedSize(horizontal: false, vertical: true) }.padding(11).frame(width: 264, alignment: .leading).background(RoundedRectangle(cornerRadius: 10).fill(p.fill)) } }
struct Activity: View {
    let p: P; let rows: [(Bool, String, String, Bool)]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 10) {
                    Circle().fill(rows[i].0 ? p.acc : p.l3).frame(width: 7, height: 7).padding(.top, 5)
                    VStack(alignment: .leading, spacing: 2) { T(rows[i].1, fBody(12.5, rows[i].0 ? .semibold : .regular), p.l1).fixedSize(horizontal: false, vertical: true); T(rows[i].2, fFact(11), p.l3) }
                    Spacer(minLength: 4)
                    if rows[i].3 { Btn(p: p, s: "Undo") }
                }.padding(.vertical, 10)
                p.sep.frame(height: 1)
            }
        }
    }
}
let activityRows: [(Bool, String, String, Bool)] = [(true, "You locked the four light sets", "19:05", false), (false, "main · slice now uses the late-afternoon light", "19:12", false), (false, "slice · step 6 review page is up", "18:41", false), (false, "main · added iter-101, 12 images", "18:20", false), (false, "slice · washer, bucket and hand models", "17:58", false), (false, "main · morning light built in Unity", "17:30", false)]

// MARK: library pieces
struct Card: View {
    let p: P; let img: String; let name: String; let fact: String; let pin: String
    var w: CGFloat = 268; var h: CGFloat = 151; var sel = false; var hover = false; var new = false; var missing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Thumb(name: img, w: w, h: h)
                .overlay { if missing { ZStack { RoundedRectangle(cornerRadius: 6).fill(.black.opacity(0.45)); VStack(spacing: 5) { Sym(n: "exclamationmark.triangle", s: 18); Text("Original moved · showing saved preview").font(fBody(11, .semibold)) }.foregroundStyle(.white) } } }
                .overlay(alignment: .bottomTrailing) { if hover { Text("Space · Quick Look").font(fBody(11, .medium)).foregroundStyle(.white).padding(.horizontal, 9).frame(height: 22).background(Capsule().fill(.black.opacity(0.6))).padding(8) } }
                .overlay(alignment: .topLeading) { if new { Text("New").font(fBody(10.5, .bold)).foregroundStyle(.white).padding(.horizontal, 8).frame(height: 19).background(Capsule().fill(p.acc)).padding(8) } }
                .lift(hover ? 0.24 : 0.13, hover ? 14 : 8, hover ? 8 : 4)
                .overlay { if sel { RoundedRectangle(cornerRadius: 9).stroke(p.acc, lineWidth: 3).padding(-4.5) } }
                .offset(y: hover ? -2 : 0)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) { T(name, fLabel(), p.l1).lineLimit(1); T(fact, fFact(), p.l3).lineLimit(1) }
                Spacer(minLength: 6); Pin(p: p, kind: pin)
            }.frame(width: w)
        }
    }
}
func sec(_ p: P, _ n: String, _ c: String) -> some View { HStack(alignment: .firstTextBaseline, spacing: 10) { T(n, fSection(), p.l1); T(c, fFact(12), p.l3) } }
struct NeedCard: View {
    let p: P; var sub = "The slice session asks what’s missing."
    var body: some View {
        HStack(spacing: 14) {
            Thumb(name: "pLA", w: 120, h: 68, r: 8)
            VStack(alignment: .leading, spacing: 3) { T("NEEDS YOU", fBody(10.5, .semibold), p.accText); T("Slice review · not yet", fSection(17), p.l1); T(sub, fBody(12), p.l2) }
            Spacer(); Btn(p: p, s: "Open Page", primary: true)
        }.padding(12).background(RoundedRectangle(cornerRadius: 14).fill(p.card).lift(0.08, 8, 3))
    }
}
func envRow(_ p: P, sel: Int = 2, hover: Int = -1, w: CGFloat = 268) -> some View {
    HStack(spacing: 18) {
        Card(p: p, img: "morning", name: "Morning light", fact: "iter-100 · 29 Nov", pin: "Locked", w: w, h: w * 0.564, sel: sel == 0, hover: hover == 0)
        Card(p: p, img: "noon", name: "Noon light", fact: "iter-101 · 29 Nov", pin: "Locked", w: w, h: w * 0.564, sel: sel == 1, hover: hover == 1)
        Card(p: p, img: "sunset", name: "Sunset light", fact: "iter-101 · 29 Nov", pin: "Locked", w: w, h: w * 0.564, sel: sel == 2, hover: hover == 2)
    }
}
func towerRow(_ p: P, sel: Int = -1) -> some View {
    HStack(spacing: 18) {
        Card(p: p, img: "glass", name: "Hairline glass", fact: "iter-92 · 29 Nov", pin: "Locked", sel: sel == 0)
        Card(p: p, img: "lobby", name: "Glass lobby", fact: "iter-93 · 29 Nov", pin: "Chosen", sel: sel == 1)
        Card(p: p, img: "crown", name: "Crown and spire", fact: "iter-93 · 29 Nov", pin: "Chosen", sel: sel == 2)
    }
}
struct LibraryTopic: View {
    let p: P; var search: String? = nil; var sel = 2; var hover = -1; var tsel = -1
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toolbar(p: p, sub: "27 locked · 14 chosen", search: search)
            VStack(alignment: .leading, spacing: 14) {
                Seg(p: p, items: ["By Topic", "By Date"], on: 0)
                NeedCard(p: p)
                sec(p, "Environment", "4 locked · 2 chosen").padding(.top, 6)
                envRow(p, sel: sel, hover: hover)
                sec(p, "Tower", "1 locked · 3 chosen").padding(.top, 8)
                towerRow(p, sel: tsel)
            }.padding(.horizontal, 24)
            Spacer(minLength: 0)
        }
    }
}
struct DateRow: View {
    let p: P; let id: String; let facts: String; let title: String; let sub: String; let imgs: [(String, String)]; var sel = -1
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) { T(id, fFact(12.5, .semibold), p.l1); T(facts, fFact(11), p.l3) }.frame(width: 88, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    T(title, fSection(15), p.l1); T(sub, fBody(12), p.l2).padding(.top, 3).padding(.bottom, 11)
                    HStack(spacing: 10) {
                        ForEach(imgs.indices, id: \.self) { i in
                            Thumb(name: imgs[i].0, w: 132, h: 76, r: 5).lift(0.12, 5, 2)
                                .overlay(alignment: .topTrailing) {
                                    if imgs[i].1 == "L" { Circle().fill(p.acc).frame(width: 9, height: 9).overlay(Circle().stroke(.white, lineWidth: 1.5)).padding(6) }
                                    if imgs[i].1 == "C" { Circle().strokeBorder(.white, lineWidth: 2).background(Circle().fill(.black.opacity(0.25))).frame(width: 10, height: 10).padding(6) }
                                }
                                .overlay { if sel == i { RoundedRectangle(cornerRadius: 8).stroke(p.acc, lineWidth: 3).padding(-4.5) } }
                        }
                    }
                }
                Spacer(); Sym(n: "chevron.right", s: 12).foregroundStyle(p.l3)
            }.padding(.vertical, 15)
            p.sep.frame(height: 1)
        }
    }
}
struct LibraryDate: View {
    let p: P
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toolbar(p: p, sub: "Every iteration · newest first")
            VStack(alignment: .leading, spacing: 0) {
                Seg(p: p, items: ["By Topic", "By Date"], on: 1)
                T("Today, 29 November", fBody(12, .semibold), p.l2).padding(.top, 18)
                DateRow(p: p, id: "iter-101", facts: "12 images", title: "Noon, late afternoon and sunset backdrops", sub: "Locked: the day passes as you climb.", imgs: [("pNoon", "L"), ("pLA", "L"), ("pSunset", "L"), ("pCity", ""), ("sea", "")], sel: 2)
                DateRow(p: p, id: "iter-96", facts: "7 images", title: "Time of day and weather", sub: "Chosen: haze, wind, then light rain as you climb.", imgs: [("morning", ""), ("noon", ""), ("sunset", "C"), ("rain", ""), ("night", "")])
                DateRow(p: p, id: "iter-95", facts: "6 images", title: "City setting and far horizon", sub: "Chosen: dense downtown; sea on one side, hazy city on the others.", imgs: [("downtown", "C"), ("sea", "C"), ("lowrise", ""), ("water", ""), ("mount", "")])
            }.padding(.horizontal, 24)
            Spacer(minLength: 0)
        }
    }
}

// MARK: canvas
struct Node: Identifiable { let id: String; let img: String; let name: String; let fact: String; let pin: String; var x: CGFloat; var y: CGFloat; var w: CGFloat }
let lookNodes = [
    Node(id: "pano", img: "pSunset", name: "Backdrop", fact: "iter-101 · S1", pin: "Locked", x: 140, y: 190, w: 176),
    Node(id: "light", img: "sunset", name: "Sunset light", fact: "Env_Sunset", pin: "Locked", x: 455, y: 190, w: 214),
    Node(id: "crown", img: "crown", name: "Crown and spire", fact: "iter-93 · C1", pin: "Chosen", x: 755, y: 150, w: 196),
    Node(id: "glass", img: "glass", name: "Hairline glass", fact: "iter-92", pin: "Locked", x: 755, y: 430, w: 196),
    Node(id: "lobby", img: "lobby", name: "Glass lobby", fact: "iter-93 · B1", pin: "Chosen", x: 440, y: 440, w: 180),
    Node(id: "sea", img: "sea", name: "Sea horizon", fact: "iter-95 · H2", pin: "Chosen", x: 140, y: 410, w: 176),
]
let lookEdges: [(String, String, String)] = [("pano", "light", "built from"), ("light", "crown", "lights"), ("sea", "pano", "shapes"), ("glass", "crown", "same glass"), ("glass", "lobby", "same glass")]

struct Dots: View { let p: P; var step: CGFloat = 22; var body: some View { Canvas { g, size in var y: CGFloat = 12; while y < size.height { var x: CGFloat = 12; while x < size.width { g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(p.sep)); x += step }; y += step } } } }
func curve(_ a: CGPoint, _ b: CGPoint) -> Path {
    var path = Path(); path.move(to: a); let dx = b.x - a.x, dy = b.y - a.y
    if abs(dx) > abs(dy) { path.addCurve(to: b, control1: CGPoint(x: a.x + dx / 2, y: a.y), control2: CGPoint(x: a.x + dx / 2, y: b.y)) }
    else { path.addCurve(to: b, control1: CGPoint(x: a.x, y: a.y + dy / 2), control2: CGPoint(x: b.x, y: a.y + dy / 2)) }
    return path
}
struct NodeCard: View {
    let p: P; let n: Node; var sel = false
    var body: some View {
        Card(p: p, img: n.img, name: n.name, fact: n.fact, pin: n.pin, w: n.w, h: n.w * 0.58, sel: sel)
            .padding(8).background(RoundedRectangle(cornerRadius: 12).fill(p.card).lift(p.dark ? 0.35 : 0.10, 10, 4))
    }
}
struct Note: View {
    let p: P; let text: String; var editing = false
    var body: some View {
        VStack(alignment: .leading, spacing: 5) { T("Note", fFact(10.5), p.l3); HStack(spacing: 1) { T(text, fLabel(13), p.l1).fixedSize(horizontal: false, vertical: true); if editing { p.acc.frame(width: 1.5, height: 15) } } }
            .padding(12).frame(width: 196, alignment: .leading).background(RoundedRectangle(cornerRadius: 8).fill(p.card).lift(0.10, 8, 3))
            .overlay(alignment: .leading) { p.acc.frame(width: 3).padding(.vertical, 10) }
    }
}
struct Board: View {
    let p: P; var nodes = lookNodes; var edges = lookEdges; var selected: Set<String> = ["light"]; var frame = true; var note = true
    func node(_ id: String) -> Node { nodes.first { $0.id == id }! }
    func at(_ id: String) -> CGPoint { CGPoint(x: node(id).x, y: node(id).y) }
    var body: some View {
        ZStack(alignment: .topLeading) {
            Dots(p: p)
            Canvas { g, _ in
                for (a, b, _) in edges where nodes.contains(where: { $0.id == a }) && nodes.contains(where: { $0.id == b }) {
                    let hot = selected.count == 1 && (selected.contains(a) || selected.contains(b))
                    g.stroke(curve(at(a), at(b)), with: .color(hot ? p.acc : p.l3), lineWidth: hot ? 2 : 1.2)
                }
            }
            if frame {
                RoundedRectangle(cornerRadius: 16).stroke(p.sep, lineWidth: 1.5).frame(width: 560, height: 240).offset(x: 28, y: 66)
                T("Times of day", fSection(16), p.l2).offset(x: 42, y: 76)
            }
            ForEach(edges.indices, id: \.self) { i in
                let (a, b, l) = edges[i]
                if nodes.contains(where: { $0.id == a }) && nodes.contains(where: { $0.id == b }) {
                    T(l, fFact(10.5), p.l2).padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(p.wall)).position(x: (at(a).x + at(b).x) / 2, y: (at(a).y + at(b).y) / 2)
                }
            }
            ForEach(nodes) { n in NodeCard(p: p, n: n, sel: selected.contains(n.id)).position(x: n.x, y: n.y + 14) }
            if note { Note(p: p, text: "The day passes as you climb. Finale at sunset.").offset(x: 120, y: 560) }
        }.frame(width: 900, height: 842, alignment: .topLeading)
    }
}
struct Tray: View {
    let p: P; var count = "+31"; var newOne: String? = nil; var lifted = false
    var body: some View {
        HStack(spacing: 10) {
            Sym(n: "tray", s: 13).foregroundStyle(p.l2); T("Not on this canvas", fBody(12, .semibold), p.l1)
            if let newOne { Thumb(name: newOne, w: 52, h: 32, r: 4).overlay { RoundedRectangle(cornerRadius: 6).stroke(p.acc, lineWidth: 2).padding(-3) }.overlay(alignment: .topTrailing) { Circle().fill(p.acc).frame(width: 9, height: 9).offset(x: 5, y: -5) } }
            ForEach(Array(["washer", "cradle", "downtown", "haze"].enumerated()), id: \.element) { i, n in Thumb(name: n, w: 52, h: 32, r: 4).opacity(lifted && i == 1 ? 0.25 : 1) }
            T(count, fFact(12), p.l2)
        }.padding(.horizontal, 12).frame(height: 48).background(RoundedRectangle(cornerRadius: 14).fill(p.card).lift(0.14, 12, 4)).fixedSize()
    }
}
struct Zoom: View { let p: P; var value = "100%"; var body: some View { HStack(spacing: 12) { Sym(n: "minus"); T(value, fFact(12), p.l1); Sym(n: "plus"); Sym(n: "arrow.up.left.and.arrow.down.right", s: 11) }.foregroundStyle(p.l1).padding(.horizontal, 12).frame(height: 32).background(Capsule().fill(p.card).lift(0.14, 8, 3)).fixedSize() } }
struct CanvasScreen<B: View>: View {
    let p: P; var sub = "Look · 6 on this canvas"; var tab = 0; var tabs = ["Look", "Finale", "Tools", "+"]; var tray = Tray(p: P(dark: false)); var zoom = "100%"; @ViewBuilder let board: () -> B
    var body: some View {
        VStack(spacing: 0) {
            Toolbar(p: p, mode: 1, sub: sub)
            ZStack(alignment: .bottom) {
                board()
                VStack { HStack { Seg(p: p, items: tabs, on: tab); Spacer() }.padding(.leading, 16).padding(.top, 6); Spacer() }
                HStack { tray; Spacer(); Zoom(p: p, value: zoom) }.padding(14)
            }.frame(width: 900, height: 842).clipped()
        }
    }
}

// MARK: overlays
struct Menu_: View {
    let p: P; let items: [(String, String, Int)]; var w: CGFloat = 250   // style: 0 normal, 1 highlighted, 2 divider, 3 checked
    var body: some View {
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                if items[i].2 == 2 { p.sep.frame(height: 1).padding(.horizontal, 8).padding(.vertical, 4) }
                else {
                    HStack(spacing: 6) { Sym(n: "checkmark", s: 10, w: .semibold).opacity(items[i].2 == 3 ? 1 : 0); Text(items[i].0).font(fBody(13)); Spacer(); Text(items[i].1).font(fBody(12.5)).opacity(0.55) }
                        .foregroundStyle(items[i].2 == 1 ? .white : p.l1).padding(.horizontal, 8).frame(height: 24).background(RoundedRectangle(cornerRadius: 5).fill(items[i].2 == 1 ? p.acc : .clear))
                }
            }
        }.padding(5).frame(width: w).panel(p, 10)
    }
}
struct Sheet<C: View>: View {
    let p: P; var w: CGFloat = 440; @ViewBuilder let content: () -> C
    var body: some View { ZStack { Color.black.opacity(p.dark ? 0.5 : 0.28); VStack(alignment: .leading, spacing: 0) { content() }.padding(22).frame(width: w, alignment: .leading).panel(p, 14) } }
}
struct QuickLook: View {
    let p = P(dark: true)
    var body: some View {
        ZStack { Color.black.opacity(0.82)
            VStack(spacing: 14) {
                HStack(spacing: 12) { T("Sunset light", fSection(19), .white); T("iter-101 · S1", fFact(12), .white.opacity(0.6)); Spacer(); T("← → versions   Space closes", fBody(12), .white.opacity(0.6)) }.frame(width: 1130)
                Thumb(name: "sunset-big", w: 1130, h: 636, r: 10)
                HStack(spacing: 8) { ForEach(["pSunset", "sunset", "pCity"], id: \.self) { n in Thumb(name: n, w: 90, h: 54).opacity(n == "sunset" ? 1 : 0.5).overlay { if n == "sunset" { RoundedRectangle(cornerRadius: 8).stroke(p.acc, lineWidth: 2).padding(-3) } } } }
            }
        }
    }
}
struct SearchPop: View {
    let p: P
    func row(_ img: String, _ text: String, _ tail: String, _ hl: Bool = false) -> some View {
        HStack(spacing: 10) { Thumb(name: img, w: 44, h: 28, r: 4); Text(text).font(fBody(13, hl ? .semibold : .regular)).foregroundStyle(hl ? .white : p.l1); Spacer(); Text(tail).font(fFact(11)).foregroundStyle(hl ? .white.opacity(0.8) : p.l3) }
            .padding(.horizontal, 9).frame(height: 38).background(RoundedRectangle(cornerRadius: 7).fill(hl ? p.acc : .clear))
    }
    func head(_ s: String) -> some View { T(s, fBody(11, .semibold), p.l3).padding(.horizontal, 9).padding(.top, 8).padding(.bottom, 3) }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            head("Decisions"); row("sunset", "Sunset light", "Locked", true); row("crown", "Crown finale at sunset", "Chosen")
            head("Iterations"); row("pSunset", "Noon, late afternoon and sunset", "iter-101"); row("morning", "Time of day and weather", "iter-96")
            head("Canvases"); row("crown", "Finale", "5 cards")
        }.padding(6).frame(width: 390).panel(p)
    }
}
struct Toast: View {
    let p: P
    var body: some View { HStack(spacing: 12) { Thumb(name: "haze", w: 54, h: 34, r: 5); VStack(alignment: .leading, spacing: 2) { T("main locked Haze districts", fBody(12.5, .semibold), p.l1); T("Your words and the page are attached · just now", fFact(11.5), p.l2) }; Btn(p: p, s: "Show"); Btn(p: p, s: "Undo") }.padding(10).panel(p, 14).fixedSize() }
}

// MARK: window assembly
struct Win<M: View, I: View>: View {
    let p: P; var sel = "Everything"; var need = 1; @ViewBuilder let main: () -> M; @ViewBuilder let insp: () -> I
    var body: some View {
        HStack(spacing: 0) { Sidebar(p: p, sel: sel, need: need); main().frame(width: 900, height: 900, alignment: .top); insp() }
            .frame(width: 1448, height: 900).background(p.wall).clipped()
    }
}
func decisionInsp(_ p: P) -> some View { Inspector(p: p) { InfoDecision(p: p) } }
func canvasInsp(_ p: P) -> some View { Inspector(p: p) { InfoDecision(p: p, rows: [("Iteration", "iter-101 · S1 + S2"), ("In Unity", "Env_Sunset"), ("On canvases", "Look · Finale")], links: [("arrow.down.left", "built from", "Backdrop"), ("arrow.up.right", "lights", "Crown and spire")]) } }
func nowWin(_ p: P, hover: Int = 0) -> some View { Win(p: p) { LibraryTopic(p: p, hover: hover) } insp: { decisionInsp(p) } }

// MARK: first launch, import, settings, sheet
struct FirstLaunch: View {
    let p: P
    func game(_ on: Bool, _ n: String, _ path: String) -> some View { HStack(spacing: 11) { Check(p: p, on: on); T(n, fBody(13, .medium), p.l1); Spacer(); T(path, fFact(11.5), p.l3) }.padding(.vertical, 11) }
    var body: some View {
        ZStack(alignment: .topLeading) {
            p.wall; Lights().padding(18)
            VStack(spacing: 0) {
                Sym(n: "rectangle.on.rectangle.angled", s: 30).foregroundStyle(p.acc).frame(width: 66, height: 66).background(RoundedRectangle(cornerRadius: 16).fill(p.accSoft))
                T("Add your first game", fDisplay(), p.l1).padding(.top, 18)
                T("Game Canvas keeps its own board file. Your game folders are only read.", fBody(14), p.l2).padding(.top, 8)
                VStack(spacing: 0) { game(true, "Skyscraper Cleaners", "~/Repositories/game/games/skyscraper-cleaners"); p.sep.frame(height: 1); game(false, "Kurye Kulesi", "paused"); p.sep.frame(height: 1); game(false, "End of F World", "~/Repositories/game/games/end-of-f-world") }
                    .padding(.horizontal, 14).frame(width: 540).background(RoundedRectangle(cornerRadius: 12).fill(p.card).lift(0.08, 8, 3)).padding(.top, 24)
                T("or drop a game folder anywhere in this window", fBody(12), p.l3).padding(.top, 14)
                HStack(spacing: 8) { Btn(p: p, s: "Choose Folder…"); Btn(p: p, s: "Continue", primary: true) }.padding(.top, 20)
            }.frame(width: 1448, height: 900)
        }.frame(width: 1448, height: 900)
    }
}
struct ImportReview: View {
    let p: P
    func row(_ on: Bool, _ img: String, _ title: String, _ source: String, _ status: String) -> some View {
        VStack(spacing: 0) { HStack(spacing: 12) { Check(p: p, on: on); Thumb(name: img, w: 78, h: 46, r: 5); VStack(alignment: .leading, spacing: 3) { T(title, fLabel(), p.l1); T(source, fFact(11.5), p.l2) }; Spacer(); StatusMenu(p: p, value: status) }.padding(.vertical, 10); p.sep.frame(height: 1) }
    }
    var body: some View {
        ZStack(alignment: .topLeading) {
            p.wall; Lights().padding(18)
            VStack(alignment: .leading, spacing: 0) {
                T("Check what I found", fDisplay(), p.l1)
                T("Read from your iterations and decision log. Nothing is saved until you confirm it.", fBody(14), p.l2).padding(.top, 6)
                HStack(spacing: 10) { Seg(p: p, items: ["Clear · 36", "Needs your eye · 92"], on: 0); Spacer(); Btn(p: p, s: "Skip for Now") ; Btn(p: p, s: "Confirm Selected", primary: true) }.padding(.top, 18).padding(.bottom, 8)
                row(true, "sunset", "Four light sets", "direction log: “Four light sets LOCKED (owner, 2026-11-29…)”", "Locked")
                row(true, "glass", "Pure glass with hairline seams", "direction log: “Facade locked: pure glass with hairline seams”", "Locked")
                row(true, "downtown", "Dense downtown around the tower", "direction log: “City around the tower: dense downtown”", "Chosen")
                row(true, "sea", "Sea on one side, hazy city on the others", "direction log: “Horizon: sea on one side…”", "Chosen")
                row(true, "pSunset", "iter-101 backdrops", "iter-101 notes: “Decision (owner, 2026-11-29…)”", "Locked")
                row(false, "night", "Night", "iter-96: shown as an option, no decision recorded", "Candidate")
            }.frame(width: 900).padding(.leading, 274).padding(.top, 70)
        }.frame(width: 1448, height: 900)
    }
}
struct Settings_<C: View>: View {
    let p: P; let tab: Int; @ViewBuilder let content: () -> C
    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                VStack(spacing: 10) {
                    T(["General", "Games", "Agents"][tab], fBody(13, .semibold), p.l1)
                    HStack(spacing: 4) { ForEach(Array([("gearshape", "General"), ("gamecontroller", "Games"), ("terminal", "Agents")].enumerated()), id: \.offset) { i, t in
                        VStack(spacing: 4) { Sym(n: t.0, s: 18); Text(t.1).font(fBody(11)) }.foregroundStyle(i == tab ? p.accText : p.l2).frame(width: 74, height: 50).background(RoundedRectangle(cornerRadius: 8).fill(i == tab ? p.fill : .clear)) } }
                }.frame(width: 720).padding(.top, 12).padding(.bottom, 10)
                Lights().padding(14)
            }
            p.sep.frame(height: 1)
            VStack(alignment: .leading, spacing: 0) { content() }.padding(.horizontal, 32).padding(.top, 20).frame(width: 720, alignment: .leading)
            Spacer(minLength: 0)
        }.frame(width: 720, height: 540).background(p.wall)
    }
}
struct Group_<C: View>: View { let p: P; let title: String; @ViewBuilder let content: () -> C; var body: some View { VStack(alignment: .leading, spacing: 6) { T(title, fBody(12, .semibold), p.l2).padding(.leading, 4); VStack(spacing: 0) { content() }.padding(.horizontal, 13).background(RoundedRectangle(cornerRadius: 10).fill(p.fill)) }.padding(.bottom, 16) } }
struct Line<R: View>: View { let p: P; let title: String; var sub: String? = nil; var last = false; @ViewBuilder let trailing: () -> R
    var body: some View { VStack(spacing: 0) { HStack { VStack(alignment: .leading, spacing: 2) { T(title, fBody(13), p.l1); if let sub { T(sub, fFact(11.5), p.l3) } }; Spacer(); trailing() }.padding(.vertical, 9); if !last { p.sep.frame(height: 1) } } } }
func okDot(_ p: P, _ s: String, _ on: Bool = true) -> some View { HStack(spacing: 6) { Circle().fill(on ? hex(0x30B45A) : p.l3).frame(width: 8, height: 8); T(s, fBody(12.5), p.l2) } }

struct DesignSheet: View {
    let p: P
    func head(_ s: String) -> some View { T(s.uppercased(), fBody(11, .semibold), p.l3).tracking(0.6) }
    func swatch(_ c: Color, _ n: String, _ d: String) -> some View { VStack(alignment: .leading, spacing: 4) { RoundedRectangle(cornerRadius: 8).fill(c).frame(width: 92, height: 44).overlay(RoundedRectangle(cornerRadius: 8).stroke(p.sep)); T(n, fBody(11, .semibold), p.l1); T(d, fFact(10), p.l3) } }
    func type(_ spec: String, _ sample: String, _ f: Font, _ c: Color) -> some View { VStack(spacing: 0) { HStack(alignment: .firstTextBaseline) { T(spec, fFact(10.5), p.l3).frame(width: 128, alignment: .leading); T(sample, f, c); Spacer() }.padding(.vertical, 7); p.sep.frame(height: 1) } }
    var body: some View {
        HStack(alignment: .top, spacing: 34) {
            VStack(alignment: .leading, spacing: 12) {
                head("Colour · \(p.dark ? "dark" : "light")")
                HStack(spacing: 10) { swatch(p.wall, "Wall", "60 · ground"); swatch(p.card, "Card", "30 · surface"); swatch(p.side, "Sidebar", "30 · glass"); swatch(p.acc, "Vermilion", p.dark ? "10 · #FF5A3C" : "10 · #E8432A") }
                HStack(spacing: 10) { swatch(p.l1, "Primary", "text"); swatch(p.l2, "Secondary", "text"); swatch(p.l3, "Tertiary", "text"); swatch(p.fill, "Fill", "groups") }
                head("Type · SF Pro (B · System)").padding(.top, 10)
                VStack(spacing: 0) {
                    type("Display 28 Bold", "Add your first game", fDisplay(), p.l1); type("Section 19 Bold", "Environment", fSection(), p.l1); type("Label 13.5 Semibold", "Sunset light", fLabel(), p.l1)
                    type("Body 13 Regular", "The slice session asks what’s missing.", fBody(), p.l1); type("Caption 12 Regular", "4 locked · 2 chosen", fBody(12), p.l2); type("Facts 11, even digits", "iter-101 · 29 Nov · $0.42 · 0123456789", fFact(), p.l3)
                }
                head("Shape").padding(.top, 10)
                T("4-pt grid. Corners: picture 6 · row 7 · group 10 · sidebar 12 · card 14 · controls capsule.\nShadow only under pictures, cards and floating panels. Chrome stays flat.", fBody(12), p.l2).lineSpacing(5)
            }.frame(width: 440, alignment: .leading)
            VStack(alignment: .leading, spacing: 12) {
                head("Sidebar"); Sidebar(p: p).frame(height: 500).padding(.leading, -8)
                head("SF Symbols")
                LazyIcons(p: p)
            }.frame(width: 300, alignment: .leading)
            VStack(alignment: .leading, spacing: 12) {
                head("Switchers"); Seg(p: p, items: ["Library", "Canvas"], on: 0, icons: ["square.grid.2x2", "point.3.connected.trianglepath.dotted"]); Seg(p: p, items: ["By Topic", "By Date"], on: 0)
                head("Buttons and marks").padding(.top, 6)
                HStack(spacing: 8) { Btn(p: p, s: "Open Page", primary: true); Btn(p: p, s: "Choose Folder…"); RoundButton(p: p, icon: "plus"); RoundButton(p: p, icon: "sidebar.right", on: true) }
                HStack(spacing: 14) { Pin(p: p, kind: "Locked"); Pin(p: p, kind: "Chosen"); Pin(p: p, kind: "Candidate"); StatusMenu(p: p, value: "Chosen") }
                HStack(spacing: 12) { Toggle_(p: p, on: true); Toggle_(p: p, on: false); Check(p: p, on: true); Check(p: p, on: false) }
                head("Picture states").padding(.top, 6)
                HStack(alignment: .top, spacing: 16) { Card(p: p, img: "noon", name: "Default", fact: "iter-101", pin: "Locked", w: 196, h: 110); Card(p: p, img: "sunset", name: "Selected", fact: "iter-101", pin: "Locked", w: 196, h: 110, sel: true) }
                HStack(alignment: .top, spacing: 16) { Card(p: p, img: "morning", name: "Hover", fact: "iter-100", pin: "Locked", w: 196, h: 110, hover: true); Card(p: p, img: "haze", name: "New", fact: "just now", pin: "Chosen", w: 196, h: 110, new: true) }
                HStack(alignment: .top, spacing: 16) { Card(p: p, img: "lowrise", name: "Not chosen", fact: "iter-95", pin: "Candidate", w: 196, h: 110); Card(p: p, img: "brush", name: "Moved", fact: "iter-89", pin: "Locked", w: 196, h: 110, missing: false).overlay(alignment: .top) { ZStack { RoundedRectangle(cornerRadius: 6).fill(.black.opacity(0.45)); VStack(spacing: 4) { Sym(n: "exclamationmark.triangle", s: 16); Text("Original moved").font(fBody(11, .semibold)) }.foregroundStyle(.white) }.frame(width: 196, height: 110) } }
            }.frame(width: 420, alignment: .leading)
        }.padding(36).frame(width: 1448, height: 900, alignment: .topLeading).background(p.wall).clipped()
    }
}
struct LazyIcons: View {
    let p: P
    let names = ["exclamationmark.circle", "square.grid.2x2", "point.3.connected.trianglepath.dotted", "sun.max", "building.2", "rectangle.split.3x1", "wrench.and.screwdriver", "macwindow", "person", "gamecontroller", "magnifyingglass", "plus", "sidebar.left", "sidebar.right", "tray", "exclamationmark.triangle", "gearshape", "terminal"]
    var body: some View { VStack(alignment: .leading, spacing: 14) { ForEach(0..<3, id: \.self) { r in HStack(spacing: 22) { ForEach(0..<6, id: \.self) { c in Sym(n: names[r * 6 + c], s: 16).foregroundStyle(p.l1).frame(width: 24) } } } } }
}

// MARK: screens
@MainActor func screens() -> [(String, AnyView)] {
    let l = P(dark: false), d = P(dark: true)
    var out: [(String, AnyView)] = []
    func add<V: View>(_ n: String, _ v: V) { out.append((n, AnyView(v))) }

    add("01-system-light", DesignSheet(p: l)); add("02-system-dark", DesignSheet(p: d))
    add("03-first-launch", FirstLaunch(p: l)); add("04-import-review", ImportReview(p: l))
    add("05-library-topic", nowWin(l))
    add("06-library-tools-quiet", Win(p: d, sel: "Tools", need: 0) {
        VStack(alignment: .leading, spacing: 0) {
            Toolbar(p: d, title: "Tools", sub: "5 locked · nothing needs you")
            VStack(alignment: .leading, spacing: 14) {
                Seg(p: d, items: ["By Topic", "By Date"], on: 0); sec(d, "Tools", "5 locked").padding(.top, 6)
                HStack(spacing: 18) { Card(p: d, img: "washer", name: "Washer", fact: "iter-85 · 28 Nov", pin: "Locked"); Card(p: d, img: "squeegee", name: "Squeegee", fact: "iter-86 · 28 Nov", pin: "Locked"); Card(p: d, img: "spray", name: "Spray and cloth", fact: "iter-87 · 28 Nov", pin: "Locked", sel: true) }
                HStack(spacing: 18) { Card(p: d, img: "brush", name: "Big brush", fact: "iter-89 · 28 Nov", pin: "Locked", missing: true); Card(p: d, img: "tiers88", name: "Washer tiers", fact: "iter-88 · 28 Nov", pin: "Locked") }.padding(.top, 8)
            }.padding(.horizontal, 24)
        } } insp: { Inspector(p: d) { InfoDecision(p: d, image: "spray", variants: [], name: "Spray and cloth", quote: "“Lock them.”", by: "You · 28 Nov · Polish page", rows: [("Iteration", "iter-87"), ("Decided on", "Polish ↗")]) } })
    add("07-library-candidates", Win(p: l, sel: "Environment") {
        VStack(alignment: .leading, spacing: 0) {
            Toolbar(p: l, title: "Environment", sub: "Showing candidates too")
            VStack(alignment: .leading, spacing: 14) {
                Seg(p: l, items: ["By Topic", "By Date"], on: 0); sec(l, "Decided", "4 locked · 2 chosen").padding(.top, 6); envRow(l, sel: -1)
                sec(l, "Not chosen", "kept for reference").padding(.top, 12)
                HStack(spacing: 18) { Card(p: l, img: "night", name: "Night", fact: "iter-96 · T4", pin: "Candidate", sel: true); Card(p: l, img: "lowrise", name: "Over a low-rise city", fact: "iter-95 · E2", pin: "Candidate"); Card(p: l, img: "mount", name: "Mountains", fact: "iter-95 · H3", pin: "Candidate") }
            }.padding(.horizontal, 24)
        } } insp: { Inspector(p: l) { VStack(alignment: .leading, spacing: 0) { InfoDecision(p: l, image: "night", variants: [], name: "Night", status: "Candidate", quote: nil, rows: [("Iteration", "iter-96 · T4"), ("Shown on", "Time And Weather ↗"), ("Model", "Seedream 5.5 Edit")]); Prompt(p: l, title: "Prompt", text: "…Night: a deep blue night sky, the city lit with warm window lights and street lights…").padding(.top, 12) } } })
    add("08-library-date", Win(p: d) { LibraryDate(p: d) } insp: { Inspector(p: d, tab: 1) { Activity(p: d, rows: activityRows) } })
    add("09-iteration", Win(p: l) {
        VStack(alignment: .leading, spacing: 0) {
            Toolbar(p: l, title: "iter-101", sub: "Noon, late afternoon and sunset backdrops", back: true)
            let items: [(String, String, String)] = [("N1-noon-sea", "N1", "Locked"), ("N1-noon-sea--v2", "N1 v2", "Candidate"), ("N2-noon-city", "N2", "Candidate"), ("N2-noon-city--v2", "N2 v2", "Locked"), ("L1-lateafternoon-sea", "L1", "Locked"), ("L1-lateafternoon-sea--v2", "L1 v2", "Candidate"), ("L2-lateafternoon-city", "L2", "Locked"), ("L2-lateafternoon-city--v2", "L2 v2", "Candidate"), ("S1-sunset-sea", "S1", "Locked"), ("S1-sunset-sea--v2", "S1 v2", "Candidate"), ("S2-sunset-city", "S2", "Locked"), ("S2-sunset-city--v2", "S2 v2", "Candidate")]
            VStack(alignment: .leading, spacing: 22) { ForEach(0..<3, id: \.self) { r in HStack(spacing: 16) { ForEach(0..<4, id: \.self) { c in let it = items[r * 4 + c]; Card(p: l, img: "i101-" + it.0, name: it.1, fact: "3072 × 1384", pin: it.2, w: 200, h: 92, sel: r == 2 && c == 0) } } } }.padding(.horizontal, 24).padding(.top, 12)
        } } insp: { Inspector(p: l) { VStack(alignment: .leading, spacing: 0) { T("iter-101", fSection(20), l.l1); T("6 locked · 6 not chosen", fFact(12), l.l2).padding(.top, 4); Form_(p: l, rows: [("Date", "29 Nov 2026"), ("Made by", "main session"), ("Model", "Seedream 5.5 Edit"), ("Cost", "$0.42"), ("Folder", "Show in Finder")], linkKey: "Folder").padding(.top, 12); Prompt(p: l, title: "Notes", text: "Edits of the approved morning backdrop, so the coastline and skyline stay the same all day.").padding(.top, 12) } } })

    add("10-canvas-light", Win(p: l) { CanvasScreen(p: l, tray: Tray(p: l)) { Board(p: l) } } insp: { canvasInsp(l) })
    add("11-canvas-dark", Win(p: d) { CanvasScreen(p: d, tray: Tray(p: d)) { Board(p: d) } } insp: { canvasInsp(d) })
    add("12-canvas-connect", Win(p: l) { CanvasScreen(p: l, tray: Tray(p: l)) {
        ZStack(alignment: .topLeading) {
            Board(p: l, selected: ["lobby"], note: false)
            Canvas { g, _ in g.stroke(curve(CGPoint(x: 440, y: 535), CGPoint(x: 310, y: 646)), with: .color(l.acc), style: StrokeStyle(lineWidth: 2.5, dash: [6, 4])) }.frame(width: 900, height: 842)
            Circle().fill(l.acc).frame(width: 14, height: 14).overlay(Circle().stroke(.white, lineWidth: 3)).position(x: 440, y: 535)
            Note(p: l, text: "Tutorial job starts here").overlay { RoundedRectangle(cornerRadius: 9).stroke(l.acc, lineWidth: 2.5).padding(-4) }.offset(x: 110, y: 616)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 2) { T("starts", fBody(13), l.l1); l.acc.frame(width: 1.5, height: 15); Spacer() }.padding(.horizontal, 9).frame(height: 28).background(RoundedRectangle(cornerRadius: 6).fill(l.fill)).overlay(RoundedRectangle(cornerRadius: 6).stroke(l.acc, lineWidth: 1.5)).padding(.bottom, 5)
                ForEach(Array(["built from", "variant of", "replaces", "same glass"].enumerated()), id: \.element) { i, s in T(s, fBody(12.5), l.l1).padding(.horizontal, 9).frame(height: 23) }
            }.padding(6).frame(width: 170).panel(l, 10).position(x: 400, y: 690)
        } } } insp: { Inspector(p: l) { InfoDecision(p: l, image: "lobby", variants: [], name: "Glass lobby", status: "Chosen", quote: nil, rows: [("Iteration", "iter-93 · B1"), ("On canvases", "Look")], links: [("arrow.up.right", "same glass", "Hairline glass")]) } })
    add("13-canvas-drag-from-tray", Win(p: l) { CanvasScreen(p: l, tray: Tray(p: l, lifted: true)) {
        ZStack(alignment: .topLeading) {
            Board(p: l, selected: [], note: false)
            RoundedRectangle(cornerRadius: 12).stroke(l.acc, style: StrokeStyle(lineWidth: 2, dash: [7, 5])).background(RoundedRectangle(cornerRadius: 12).fill(l.accSoft)).frame(width: 196, height: 170).position(x: 440, y: 650)
            NodeCard(p: l, n: Node(id: "cradle", img: "cradle", name: "Cradle", fact: "iter-90", pin: "Locked", x: 0, y: 0, w: 180)).opacity(0.92).rotationEffect(.degrees(-2.5)).lift(0.3, 20, 14).position(x: 468, y: 676)
            Sym(n: "cursorarrow", s: 24).foregroundStyle(.black).position(x: 522, y: 706)
        } } } insp: { Inspector(p: l) { InfoDecision(p: l, image: "cradle", variants: [], name: "Cradle", quote: nil, rows: [("Iteration", "iter-90"), ("On canvases", "none yet")]) } })
    add("14-canvas-group-menu", Win(p: l) { CanvasScreen(p: l, tray: Tray(p: l)) {
        ZStack(alignment: .topLeading) {
            Board(p: l, selected: ["glass", "lobby"], note: true)
            RoundedRectangle(cornerRadius: 8).stroke(l.acc.opacity(0.7), lineWidth: 1).background(RoundedRectangle(cornerRadius: 8).fill(l.accSoft.opacity(0.5))).frame(width: 540, height: 205).position(x: 600, y: 452)
            Menu_(p: l, items: [("Show in Library", "↩", 0), ("Quick Look", "Space", 0), ("", "", 2), ("Group in a Frame", "⌘G", 1), ("Connect", "⌘L", 0), ("Tidy Selection", "⌃⌘T", 0), ("", "", 2), ("Remove from Canvas", "⌫", 0)], w: 232).position(x: 640, y: 640)
        } } } insp: { Inspector(p: l) { VStack(alignment: .leading, spacing: 0) { HStack(spacing: -34) { Thumb(name: "glass", w: 150, h: 96, r: 8).rotationEffect(.degrees(-4)); Thumb(name: "lobby", w: 150, h: 96, r: 8).rotationEffect(.degrees(4)).lift(0.2, 8, 4) }.padding(.top, 6); T("2 cards selected", fSection(18), l.l1).padding(.top, 20); T("Removing them from this canvas keeps them in Library.", fBody(12.5), l.l2).padding(.top, 6).frame(width: 264, alignment: .leading) } } })
    add("15-canvas-empty", Win(p: l) { CanvasScreen(p: l, sub: "Finale · empty", tab: 3, tabs: ["Look", "Finale", "Tools", "Untitled"], tray: Tray(p: l, count: "+37")) {
        ZStack { Dots(p: l)
            VStack(spacing: 10) { Sym(n: "rectangle.dashed", s: 34).foregroundStyle(l.l3); T("An empty canvas", fSection(20), l.l1); T("Drag pictures up from the tray, or double-click to write a note.", fBody(13), l.l2); HStack(spacing: 8) { Btn(p: l, s: "Add a Whole Topic…"); Btn(p: l, s: "New Note", icon: "note.text") }.padding(.top, 8) } }.frame(width: 900, height: 842)
        } } insp: { Inspector(p: l) { VStack(alignment: .leading, spacing: 6) { T("Nothing selected", fSection(17), l.l2); T("Select a card to see its decision.", fBody(12.5), l.l3) }.padding(.top, 10) } })
    add("16-canvas-overview", Win(p: d) { CanvasScreen(p: d, sub: "Look · fit to window", tray: Tray(p: d, count: "+12"), zoom: "42%") {
        ZStack(alignment: .topLeading) {
            Dots(p: d, step: 14)
            ForEach(Array([("Times of day", 40, 90, ["morning", "noon", "pLA", "sunset"]), ("Tower", 490, 90, ["glass", "lobby", "crown", "cradlefp"]), ("City and horizon", 40, 330, ["downtown", "sea", "hcity", "water"]), ("Tools", 490, 330, ["washer", "squeegee", "spray", "brush"]), ("Cradle and crew", 265, 565, ["cradle", "cradlefp", "tablet", "crate"])].enumerated()), id: \.offset) { _, f in
                VStack(alignment: .leading, spacing: 10) { T(f.0, fSection(17), d.l1); LazyGrid(names: f.3, p: d) }.padding(14).frame(width: 372, height: 214, alignment: .topLeading).background(RoundedRectangle(cornerRadius: 14).stroke(d.sep, lineWidth: 1.5)).offset(x: CGFloat(f.1), y: CGFloat(f.2))
            }
        } } } insp: { Inspector(p: d) { VStack(alignment: .leading, spacing: 6) { T("Look", fSection(20), d.l1); T("5 frames · 20 cards · 2 notes", fFact(12), d.l2); T("Double-click a frame to zoom to it. ⌘0 fits everything.", fBody(12.5), d.l3).frame(width: 264, alignment: .leading).padding(.top, 8) } } })

    add("17-add-art", ZStack { nowWin(l, hover: -1)
        RoundedRectangle(cornerRadius: 14).stroke(l.acc, style: StrokeStyle(lineWidth: 2.5, dash: [9, 6])).background(RoundedRectangle(cornerRadius: 14).fill(l.wall.opacity(0.88))).frame(width: 872, height: 760).position(x: 698, y: 500)
        VStack(spacing: 9) { Sym(n: "square.and.arrow.down", s: 36).foregroundStyle(l.acc); T("Drop to add 3 pictures", fSection(21), l.l1); T("They arrive as candidates. The originals stay where they are.", fBody(13), l.l2); HStack(spacing: -26) { ForEach(Array(["wind", "haze", "rain"].enumerated()), id: \.element) { i, n in Thumb(name: n, w: 170, h: 100, r: 8).rotationEffect(.degrees(Double(i - 1) * 6)).lift(0.28, 14, 8) } }.padding(.top, 18) }.position(x: 698, y: 470)
    }.frame(width: 1448, height: 900))
    add("18-status-menu", ZStack(alignment: .topLeading) { Win(p: l) { LibraryTopic(p: l, sel: -1, tsel: 1) } insp: { Inspector(p: l) { InfoDecision(p: l, image: "lobby", variants: [], name: "Glass lobby", status: "Chosen", quote: "“Tall glass lobby.”", by: "You · 29 Nov · Tower Shape page", rows: [("Iteration", "iter-93 · B1"), ("Decided on", "Tower Shape ↗")]) } }
        Menu_(p: l, items: [("Candidate", "", 0), ("Chosen", "", 3), ("Lock…", "⌘⇧L", 1), ("", "", 2), ("Replace With Another…", "", 0), ("Archive", "", 0)], w: 224).offset(x: 1166, y: 302) }.frame(width: 1448, height: 900))
    add("19-lock-sheet", ZStack { Win(p: l) { LibraryTopic(p: l, sel: -1, tsel: 1) } insp: { Inspector(p: l) { InfoDecision(p: l, image: "lobby", variants: [], name: "Glass lobby", status: "Chosen", quote: nil, rows: [("Iteration", "iter-93 · B1")]) } }
        Sheet(p: l) { HStack(spacing: 14) { Thumb(name: "lobby", w: 96, h: 62, r: 7); VStack(alignment: .leading, spacing: 4) { T("Lock “Glass lobby”?", fSection(16), l.l1); T("Sessions will treat it as final.", fBody(12.5), l.l2) } }
            T("A protected copy of the original is kept with the board. You can unlock it later; the history stays.", fBody(12.5), l.l2).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            T("Why (optional)", fBody(11, .semibold), l.l3).padding(.top, 14).padding(.bottom, 5)
            HStack(spacing: 1) { l.acc.frame(width: 1.5, height: 15); T("Add a few words for later", fBody(13), l.l3); Spacer() }.padding(.horizontal, 10).frame(height: 30).background(RoundedRectangle(cornerRadius: 7).fill(l.card)).overlay(RoundedRectangle(cornerRadius: 7).stroke(l.sep))
            HStack(spacing: 8) { Spacer(); Btn(p: l, s: "Cancel"); Btn(p: l, s: "Lock", primary: true) }.padding(.top, 18) } }.frame(width: 1448, height: 900))
    add("20-edit-conflict", ZStack { Win(p: d) { CanvasScreen(p: d, tray: Tray(p: d)) { Board(p: d, selected: []) } } insp: { canvasInsp(d) }
        Sheet(p: d, w: 520) { T("This note changed while you were editing", fSection(16), d.l1); T("The slice session saved a change a moment ago. Nothing has been overwritten.", fBody(12.5), d.l2).padding(.top, 6)
            HStack(alignment: .top, spacing: 12) { ForEach(Array([("Yours", "The day passes as you climb. Finale at sunset, crown last."), ("slice session", "The day passes as you climb. The slice runs in late afternoon.")].enumerated()), id: \.offset) { _, v in VStack(alignment: .leading, spacing: 6) { T(v.0, fBody(11, .semibold), d.l3); T(v.1, fBody(13), d.l1).fixedSize(horizontal: false, vertical: true) }.padding(12).frame(width: 232, height: 96, alignment: .topLeading).background(RoundedRectangle(cornerRadius: 10).fill(d.fill)) } }.padding(.top, 14)
            HStack(spacing: 8) { Btn(p: d, s: "Keep Both"); Spacer(); Btn(p: d, s: "Use Theirs"); Btn(p: d, s: "Keep Mine", primary: true) }.padding(.top, 18) } }.frame(width: 1448, height: 900))

    add("21-quick-look", ZStack { nowWin(d, hover: -1); QuickLook() }.frame(width: 1448, height: 900))
    add("22-search", ZStack(alignment: .topLeading) { Win(p: l) { LibraryTopic(p: l, search: "sunset", sel: -1) } insp: { decisionInsp(l) }; SearchPop(p: l).offset(x: 668, y: 54) }.frame(width: 1448, height: 900))
    add("23-live-update", ZStack(alignment: .topLeading) { Win(p: l) {
        VStack(alignment: .leading, spacing: 0) { Toolbar(p: l, sub: "28 locked · 14 chosen")
            VStack(alignment: .leading, spacing: 14) { Seg(p: l, items: ["By Topic", "By Date"], on: 0); NeedCard(p: l); sec(l, "Environment", "5 locked · 2 chosen").padding(.top, 6)
                HStack(spacing: 18) { Card(p: l, img: "haze", name: "Haze districts", fact: "iter-96 · just now", pin: "Locked", sel: true, new: true); Card(p: l, img: "morning", name: "Morning light", fact: "iter-100 · 29 Nov", pin: "Locked"); Card(p: l, img: "noon", name: "Noon light", fact: "iter-101 · 29 Nov", pin: "Locked") }
                sec(l, "Tower", "1 locked · 3 chosen").padding(.top, 8); towerRow(l) }.padding(.horizontal, 24) } } insp: { Inspector(p: l, tab: 1) { Activity(p: l, rows: [(true, "main locked Haze districts and attached your words", "just now", true)] + Array(activityRows.prefix(5))) } }
        Toast(p: l).offset(x: 480, y: 812) }.frame(width: 1448, height: 900))
    add("24-narrow", HStack(spacing: 0) { Sidebar(p: d)
        VStack(alignment: .leading, spacing: 0) { Toolbar(p: d, sub: "27 locked", inspector: false)
            VStack(alignment: .leading, spacing: 13) { Seg(p: d, items: ["By Topic", "By Date"], on: 0); NeedCard(p: d, sub: "Slice session"); sec(d, "Environment", "4 locked").padding(.top, 6)
                HStack(spacing: 16) { Card(p: d, img: "morning", name: "Morning light", fact: "iter-100", pin: "Locked", w: 336, h: 189); Card(p: d, img: "noon", name: "Noon light", fact: "iter-101", pin: "Locked", w: 336, h: 189) }
                HStack(spacing: 16) { Card(p: d, img: "pLA", name: "Late afternoon", fact: "iter-101", pin: "Locked", w: 336, h: 189); Card(p: d, img: "sunset", name: "Sunset light", fact: "iter-101", pin: "Locked", w: 336, h: 189) } }.padding(.horizontal, 22)
            Spacer(minLength: 0) }.frame(width: 732, height: 900) }.frame(width: 980, height: 900).background(d.wall))
    add("25-menus", ZStack(alignment: .topLeading) { nowWin(l, hover: -1).offset(y: 26)
        HStack(spacing: 20) { Sym(n: "apple.logo"); Text("Game Canvas").font(fBody(13, .bold)); ForEach(["File", "Edit"], id: \.self) { Text($0).font(fBody(13)) }; Text("View").font(fBody(13)).foregroundStyle(.white).padding(.horizontal, 8).frame(height: 20).background(RoundedRectangle(cornerRadius: 5).fill(l.acc)); ForEach(["Canvas", "Window", "Help"], id: \.self) { Text($0).font(fBody(13)) }; Spacer() }.foregroundStyle(l.l1).padding(.horizontal, 16).frame(width: 1448, height: 26).background(l.pop)
        Menu_(p: l, items: [("Library", "⌘1", 3), ("Canvas", "⌘2", 1), ("", "", 2), ("By Topic", "⌃⌘1", 3), ("By Date", "⌃⌘2", 0), ("Show Candidates", "⇧⌘C", 0), ("", "", 2), ("Show Sidebar", "⌃⌘S", 3), ("Show Inspector", "⌥⌘I", 3), ("Activity", "⌥⌘A", 0), ("", "", 2), ("Zoom to Fit", "⌘0", 0), ("Zoom to Selection", "⌘9", 0), ("Quick Look", "Space", 0)], w: 262).offset(x: 214, y: 28) }.frame(width: 1448, height: 926, alignment: .topLeading))

    add("26-settings-general", Settings_(p: l, tab: 0) {
        Group_(p: l, title: "Appearance") { Line(p: l, title: "Appearance", last: true) { Seg(p: l, items: ["System", "Light", "Dark"], on: 0) } }
        Group_(p: l, title: "Your boards") { Line(p: l, title: "Where boards are kept", sub: "~/Documents/Game Canvas") { Btn(p: l, s: "Change…") }; Line(p: l, title: "Keep a copy of every locked original", last: true) { Toggle_(p: l, on: true) } }
        Group_(p: l, title: "Notifications") { Line(p: l, title: "Tell me when something needs me", last: true) { Toggle_(p: l, on: true) } } })
    add("27-settings-games", Settings_(p: l, tab: 1) {
        Group_(p: l, title: "Games") { Line(p: l, title: "Skyscraper Cleaners", sub: "~/Repositories/game/games/skyscraper-cleaners") { okDot(l, "Watching") }; Line(p: l, title: "Kurye Kulesi", sub: "~/Repositories/game/games/kurye-kulesi", last: true) { HStack(spacing: 10) { T("Paused", fBody(12.5), l.l2); Toggle_(p: l, on: false) } } }
        Group_(p: l, title: "Skyscraper Cleaners") { Line(p: l, title: "Also look in session branches for art") { Toggle_(p: l, on: true) }; Line(p: l, title: "Session notes shown in Activity", sub: "skyscraper-cleaners-sessions.md") { Btn(p: l, s: "Change…") }; Line(p: l, title: "Import from old files", last: true) { Btn(p: l, s: "Review…") } }
        Btn(p: l, s: "Add Game…", icon: "plus") })
    add("28-settings-agents", Settings_(p: d, tab: 2) {
        Group_(p: d, title: "How sessions reach your board") { Line(p: d, title: "canvas command") { okDot(d, "Installed") }; Line(p: d, title: "MCP plug-in", sub: "Later, only if the command isn’t enough") { okDot(d, "Not added", false) }; Line(p: d, title: "Sessions may add Needs You items") { Toggle_(p: d, on: true) }; Line(p: d, title: "Sessions may lock, quoting your words", sub: "Each lock appears in Activity with Undo", last: true) { Toggle_(p: d, on: true) } }
        T("Example", fBody(12, .semibold), d.l2).padding(.leading, 4).padding(.bottom, 6)
        VStack(alignment: .leading, spacing: 5) { ForEach(Array(["$ canvas find --topic tower --status locked --json", "$ canvas decide <id> --lock --owner-said \"Yes, lock them\" --page <url>", "$ canvas need \"Slice review\" --page <url>"].enumerated()), id: \.offset) { _, s in Text(s).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(.white.opacity(0.9)) } }.padding(13).frame(width: 656, alignment: .leading).background(RoundedRectangle(cornerRadius: 10).fill(hex(0x121214))) })
    return out
}
struct LazyGrid: View { let names: [String]; let p: P; var body: some View { VStack(spacing: 8) { ForEach(0..<2, id: \.self) { r in HStack(spacing: 8) { ForEach(0..<2, id: \.self) { c in Thumb(name: names[r * 2 + c], w: 166, h: 76, r: 5).overlay(alignment: .topTrailing) { if ["morning", "noon", "pLA", "sunset", "glass", "washer", "squeegee", "spray", "brush", "cradle", "cradlefp", "tablet"].contains(names[r * 2 + c]) { Circle().fill(p.acc).frame(width: 7, height: 7).overlay(Circle().stroke(.white, lineWidth: 1)).padding(5) } } } } } } } }

@main struct Main {
    @MainActor static func main() {
        let a = CommandLine.arguments; thumbs = a[1]; let outDir = a[2]
        for (name, view) in screens() {
            let r = ImageRenderer(content: view); r.scale = 1.5
            guard let cg = r.cgImage, let data = NSBitmapImageRep(cgImage: cg).representation(using: .jpeg, properties: [.compressionFactor: 0.9]) else { fatalError("render failed \(name)") }
            try! data.write(to: URL(fileURLWithPath: "\(outDir)/\(name).jpg"))
        }
        let missing = usedSymbols.sorted().filter { NSImage(systemSymbolName: $0, accessibilityDescription: nil) == nil }
        print("screens:", screens().count, " SF Symbols used:", usedSymbols.count, " missing:", missing)
        let bold = NSFont.systemFont(ofSize: 19, weight: .bold)
        print("system font resolves to:", bold.fontName)
    }
}
