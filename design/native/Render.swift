// Design renderer (not the app): draws Game Canvas screens with SwiftUI so type and SF Symbols are real.
// Build: swiftc -O -parse-as-library Render.swift -o render && ./render <thumbDir> <outDir>
import SwiftUI
import AppKit

nonisolated(unsafe) var thumbs = ""

func hex(_ v: UInt32, _ a: Double = 1) -> Color {
    Color(.sRGB, red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255, opacity: a)
}

struct Palette {
    let wall, side, card, segOn, l1, l2, l3, sep, fill, acc, accText: Color
    static let light = Palette(wall: hex(0xF7F6F3), side: hex(0xECEBE7), card: .white, segOn: .white, l1: .black.opacity(0.88), l2: .black.opacity(0.56),
        l3: .black.opacity(0.38), sep: .black.opacity(0.09), fill: .black.opacity(0.045), acc: hex(0xE8432A), accText: hex(0xC9351F))
    static let dark = Palette(wall: hex(0x1E1E20), side: hex(0x2A2A2D), card: hex(0x2A2A2D), segOn: .white.opacity(0.17), l1: .white.opacity(0.92), l2: .white.opacity(0.58),
        l3: .white.opacity(0.38), sep: .white.opacity(0.09), fill: .white.opacity(0.06), acc: hex(0xFF5A3C), accText: hex(0xFF6E52))
}

enum TypeSet: String, CaseIterable {
    case studio, system, editorial, rounded
    var title: String { ["studio": "A · Studio", "system": "B · System", "editorial": "C · Editorial", "rounded": "D · Rounded"][rawValue]! }
    func section(_ s: CGFloat = 20) -> Font {
        switch self {
        case .studio: return .system(size: s - 2, weight: .semibold).width(.expanded)
        case .system: return .system(size: s - 1, weight: .bold)
        case .editorial: return .system(size: s + 1, weight: .medium, design: .serif)
        case .rounded: return .system(size: s - 1, weight: .semibold, design: .rounded)
        }
    }
    func label(_ s: CGFloat = 14) -> Font {
        switch self {
        case .studio: return .system(size: s - 1, weight: .medium).width(.expanded)
        case .system: return .system(size: s - 0.5, weight: .semibold)
        case .editorial: return .system(size: s + 1, weight: .medium, design: .serif)
        case .rounded: return .system(size: s, weight: .semibold, design: .rounded)
        }
    }
    func fact(_ s: CGFloat = 11) -> Font {
        switch self {
        case .studio: return .system(size: s, weight: .regular).monospacedDigit()
        case .system: return .system(size: s).monospacedDigit()
        case .editorial: return .system(size: s - 0.5, design: .monospaced)
        case .rounded: return .system(size: s, weight: .medium, design: .rounded).monospacedDigit()
        }
    }
    func body(_ s: CGFloat = 13, _ w: Font.Weight = .regular) -> Font {
        self == .rounded ? .system(size: s, weight: w, design: .rounded) : .system(size: s, weight: w)
    }
}

struct Env { let p: Palette; let t: TypeSet }

struct Thumb: View {
    let name: String; let w: CGFloat; let h: CGFloat; var r: CGFloat = 6
    var body: some View {
        Group {
            if let i = NSImage(contentsOfFile: "\(thumbs)/\(name).jpg") { Image(nsImage: i).resizable().aspectRatio(contentMode: .fill) }
            else { Color.gray }
        }.frame(width: w, height: h).clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
    }
}

struct Sym: View { let n: String; var s: CGFloat = 13; var body: some View { Image(systemName: n).font(.system(size: s)) } }

struct Pin: View {
    let e: Env; let kind: String
    var body: some View {
        HStack(spacing: 5) {
            if kind == "Locked" { Circle().fill(e.p.acc).frame(width: 7, height: 7) } else { Circle().strokeBorder(e.p.l2, lineWidth: 1.5).frame(width: 7, height: 7) }
            Text(kind).font(e.t.body(11, .semibold)).foregroundStyle(kind == "Locked" ? e.p.accText : e.p.l2)
        }
    }
}

struct Sidebar: View {
    let e: Env
    func row(_ icon: String, _ name: String, _ trailing: String = "", sel: Bool = false, accent: Bool = false, badge: Bool = false) -> some View {
        HStack(spacing: 9) {
            Sym(n: icon).foregroundStyle(accent ? e.p.acc : e.p.l2).frame(width: 18)
            Text(name).font(e.t.body(13)).foregroundStyle(e.p.l1)
            Spacer()
            if badge { Text(trailing).font(e.t.body(11, .semibold)).foregroundStyle(.white).frame(width: 18, height: 18).background(Circle().fill(e.p.acc)) }
            else { Text(trailing).font(e.t.fact(12)).foregroundStyle(e.p.l3) }
        }.padding(.horizontal, 10).frame(height: 28).background(RoundedRectangle(cornerRadius: 7).fill(sel ? e.p.fill : .clear))
    }
    func head(_ s: String) -> some View { Text(s).font(e.t.body(11, .semibold)).foregroundStyle(e.p.l3).padding(.leading, 10).padding(.top, 12).padding(.bottom, 4) }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) { ForEach([0xFF5F57, 0xFEBC2E, 0x28C840] as [UInt32], id: \.self) { Circle().fill(hex($0)).frame(width: 12, height: 12) } }.padding(.leading, 8).padding(.bottom, 16)
            row("exclamationmark.circle", "Needs You", "1", accent: true, badge: true)
            row("square.grid.2x2", "Everything", "101", sel: true)
            head("Topics")
            row("sun.max", "Environment", "6"); row("building.2", "Tower", "4"); row("rectangle.split.3x1", "Platform", "2")
            row("wrench.and.screwdriver", "Tools", "5"); row("macwindow", "HUD & UI", "9"); row("person", "Characters", "6")
            Spacer()
            e.p.sep.frame(height: 1)
            head("Games")
            row("gamecontroller", "Skyscraper Cleaners", sel: true); row("gamecontroller", "Kurye Kulesi", "paused")
        }.padding(8).frame(width: 232).background(RoundedRectangle(cornerRadius: 12).fill(e.p.side)).padding(8)
    }
}

struct Seg: View {
    let e: Env; let items: [String]; let on: Int; var icons: [String] = []
    var body: some View {
        HStack(spacing: 2) {
            ForEach(items.indices, id: \.self) { i in
                HStack(spacing: 5) { if i < icons.count { Sym(n: icons[i], s: 12) }; Text(items[i]).font(e.t.body(12.5, .medium)) }
                    .foregroundStyle(e.p.l1).padding(.horizontal, 13).frame(height: 26)
                    .background(Capsule().fill(i == on ? e.p.segOn : .clear).shadow(color: .black.opacity(i == on ? 0.16 : 0), radius: 1.5, y: 0.5))
            }
        }.padding(3).background(Capsule().fill(e.p.fill))
    }
}

struct RoundButton: View { let e: Env; let icon: String; var body: some View { Sym(n: icon, s: 14).foregroundStyle(e.p.l1).frame(width: 32, height: 32).background(Circle().fill(e.p.fill)) } }

struct Toolbar: View {
    let e: Env; let mode: Int; let sub: String
    var body: some View {
        HStack(spacing: 10) {
            RoundButton(e: e, icon: "sidebar.left")
            VStack(alignment: .leading, spacing: 1) {
                Text("Skyscraper Cleaners").font(e.t.body(14, .bold)).foregroundStyle(e.p.l1)
                Text(sub).font(e.t.fact(11)).foregroundStyle(e.p.l2)
            }
            Spacer()
            Seg(e: e, items: ["Library", "Canvas"], on: mode, icons: ["square.grid.2x2", "point.3.connected.trianglepath.dotted"])
            Spacer()
            RoundButton(e: e, icon: "magnifyingglass"); RoundButton(e: e, icon: "sidebar.right")
        }.padding(.horizontal, 14).frame(height: 58)
    }
}

struct Inspector: View {
    let e: Env; var canvas = false
    func kv(_ k: String, _ v: String, link: Bool = false) -> some View {
        HStack { Text(k).font(e.t.body(12.5)).foregroundStyle(e.p.l2); Spacer(); Text(v).font(e.t.fact(12)).foregroundStyle(link ? e.p.accText : e.p.l1) }.padding(.vertical, 8)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Spacer(); Seg(e: e, items: ["Info", "Activity"], on: 0); Spacer() }.frame(height: 58)
            VStack(alignment: .leading, spacing: 0) {
                Thumb(name: "sunset", w: 264, h: 160, r: 8)
                HStack(spacing: 6) { ForEach(["pSunset", "sunset", "pCity"], id: \.self) { n in Thumb(name: n, w: 60, h: 38, r: 5) } }.padding(.top, 10)
                Text("Sunset light").font(e.t.section(21)).foregroundStyle(e.p.l1).padding(.top, 16)
                Pin(e: e, kind: "Locked").padding(.top, 6)
                Text("“Yes, lock them.”").font(e.t == .editorial ? .system(size: 14, design: .serif).italic() : e.t.body(14)).foregroundStyle(e.p.l1).padding(.top, 14)
                Text("You · 29 Nov · Times Of Day page").font(e.t.fact(11)).foregroundStyle(e.p.l3).padding(.top, 4)
                VStack(spacing: 0) {
                    kv("Iteration", "iter-101 · S1 + S2"); e.p.sep.frame(height: 1)
                    kv("In Unity", "Env_Sunset"); e.p.sep.frame(height: 1)
                    kv(canvas ? "On boards" : "Decided on", canvas ? "Look · Finale" : "Times Of Day ↗", link: !canvas); e.p.sep.frame(height: 1)
                    kv("Cost", "$0.07")
                }.padding(.horizontal, 12).background(RoundedRectangle(cornerRadius: 10).fill(e.p.fill)).padding(.top, 14)
                if canvas {
                    Text("Connections").font(e.t.body(11, .semibold)).foregroundStyle(e.p.l3).padding(.top, 16).padding(.bottom, 4)
                    ForEach([("arrow.down.right", "built from", "iter-101 backdrop"), ("arrow.up.right", "lights", "Glass crown and spire")], id: \.2) { c in
                        HStack(spacing: 8) { Sym(n: c.0, s: 11).foregroundStyle(e.p.l2); Text(c.1).font(e.t.body(12)).foregroundStyle(e.p.l2); Text(c.2).font(e.t.body(12, .medium)).foregroundStyle(e.p.l1) }.padding(.vertical, 3)
                    }
                }
            }.padding(.horizontal, 18)
            Spacer()
        }.frame(width: 300).overlay(alignment: .leading) { e.p.sep.frame(width: 1) }
    }
}

struct Print_: View {
    let e: Env; let img: String; let name: String; let fact: String; let pin: String; var w: CGFloat = 270; var h: CGFloat = 152; var sel = false
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Thumb(name: img, w: w, h: h)
                .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
                .overlay { if sel { RoundedRectangle(cornerRadius: 9).stroke(e.p.acc, lineWidth: 3).padding(-4.5) } }
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) { Text(name).font(e.t.label()).foregroundStyle(e.p.l1).lineLimit(1); Text(fact).font(e.t.fact()).foregroundStyle(e.p.l3) }
                Spacer(minLength: 6)
                Pin(e: e, kind: pin)
            }.frame(width: w)
        }
    }
}

struct Library: View {
    let e: Env
    func sec(_ n: String, _ c: String) -> some View { HStack(alignment: .firstTextBaseline, spacing: 10) { Text(n).font(e.t.section()).foregroundStyle(e.p.l1); Text(c).font(e.t.fact(12)).foregroundStyle(e.p.l3) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toolbar(e: e, mode: 0, sub: "27 locked · 14 chosen")
            VStack(alignment: .leading, spacing: 14) {
                HStack { Seg(e: e, items: ["By Topic", "By Date"], on: 0); Spacer() }
                HStack(spacing: 14) {
                    Thumb(name: "pLA", w: 120, h: 68, r: 8)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("NEEDS YOU").font(e.t.body(10.5, .semibold)).foregroundStyle(e.p.accText)
                        Text("Slice review · not yet").font(e.t.section(18)).foregroundStyle(e.p.l1)
                        Text("The slice session asks what’s missing.").font(e.t.body(12)).foregroundStyle(e.p.l2)
                    }
                    Spacer()
                    Text("Open Page").font(e.t.body(12.5, .semibold)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 30).background(Capsule().fill(e.p.acc))
                }.padding(12).background(RoundedRectangle(cornerRadius: 14).fill(e.p.card).shadow(color: .black.opacity(0.08), radius: 8, y: 3))
                sec("Environment", "4 locked · 2 chosen").padding(.top, 8)
                HStack(spacing: 18) {
                    Print_(e: e, img: "morning", name: "Morning light", fact: "iter-100 · 29 Nov", pin: "Locked")
                    Print_(e: e, img: "noon", name: "Noon light", fact: "iter-101 · 29 Nov", pin: "Locked")
                    Print_(e: e, img: "sunset", name: "Sunset light", fact: "iter-101 · 29 Nov", pin: "Locked", sel: true)
                }
                sec("Tower", "1 locked · 3 chosen").padding(.top, 10)
                HStack(spacing: 18) {
                    Print_(e: e, img: "glass", name: "Hairline glass", fact: "iter-92 · 29 Nov", pin: "Locked")
                    Print_(e: e, img: "lobby", name: "Glass lobby", fact: "iter-93 · 29 Nov", pin: "Chosen")
                    Print_(e: e, img: "crown", name: "Crown and spire", fact: "iter-93 · 29 Nov", pin: "Chosen")
                }
            }.padding(.horizontal, 24)
            Spacer(minLength: 0)
        }
    }
}

struct Node: Identifiable { let id: String; let img: String; let name: String; let fact: String; let pin: String; let x: CGFloat; let y: CGFloat; let w: CGFloat }

struct Board: View {
    let e: Env
    let nodes = [
        Node(id: "pano", img: "pSunset", name: "Backdrop", fact: "iter-101 · S1", pin: "Locked", x: 140, y: 190, w: 176),
        Node(id: "light", img: "sunset", name: "Sunset light", fact: "Env_Sunset", pin: "Locked", x: 455, y: 190, w: 214),
        Node(id: "crown", img: "crown", name: "Crown and spire", fact: "iter-93 · C1", pin: "Chosen", x: 755, y: 150, w: 196),
        Node(id: "glass", img: "glass", name: "Hairline glass", fact: "iter-92", pin: "Locked", x: 755, y: 430, w: 196),
        Node(id: "lobby", img: "lobby", name: "Glass lobby", fact: "iter-93 · B1", pin: "Chosen", x: 440, y: 440, w: 180),
        Node(id: "sea", img: "sea", name: "Sea horizon", fact: "iter-95 · H2", pin: "Chosen", x: 140, y: 410, w: 176),
    ]
    func at(_ id: String) -> CGPoint { let n = nodes.first { $0.id == id }!; return CGPoint(x: n.x, y: n.y) }
    var edges: [(String, String, String)] { [("pano", "light", "built from"), ("light", "crown", "lights"), ("sea", "pano", "shapes"), ("glass", "crown", "same glass"), ("glass", "lobby", "same glass")] }
    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { g, size in
                var y: CGFloat = 12
                while y < size.height { var x: CGFloat = 12; while x < size.width { g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2, height: 2)), with: .color(e.p.sep)); x += 22 }; y += 22 }
                for (a, b, _) in edges {
                    let p = at(a), q = at(b); var path = Path(); path.move(to: p)
                    let dx = q.x - p.x, dy = q.y - p.y
                    if abs(dx) > abs(dy) { path.addCurve(to: q, control1: CGPoint(x: p.x + dx / 2, y: p.y), control2: CGPoint(x: p.x + dx / 2, y: q.y)) }
                    else { path.addCurve(to: q, control1: CGPoint(x: p.x, y: p.y + dy / 2), control2: CGPoint(x: q.x, y: p.y + dy / 2)) }
                    let hot = a == "light" || b == "light"
                    g.stroke(path, with: .color(hot ? e.p.acc : e.p.l3), lineWidth: hot ? 2 : 1.2)
                }
            }
            // group frame
            RoundedRectangle(cornerRadius: 16).stroke(e.p.sep, lineWidth: 1.5).frame(width: 560, height: 240).offset(x: 28, y: 66)
            Text("Times of day").font(e.t.section(17)).foregroundStyle(e.p.l2).offset(x: 42, y: 76)
            ForEach(edges.indices, id: \.self) { i in
                let (a, b, l) = edges[i]; let p = at(a), q = at(b)
                Text(l).font(e.t.fact(10.5)).foregroundStyle(e.p.l2).padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(e.p.wall))
                    .position(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)
            }
            ForEach(nodes) { n in
                Print_(e: e, img: n.img, name: n.name, fact: n.fact, pin: n.pin, w: n.w, h: n.w * 0.58, sel: n.id == "light")
                    .padding(8).background(RoundedRectangle(cornerRadius: 12).fill(e.p.card).shadow(color: .black.opacity(0.10), radius: 10, y: 4))
                    .position(x: n.x, y: n.y + 14)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("Note · you").font(e.t.fact(10.5)).foregroundStyle(e.p.l3)
                Text("The day passes as you climb. Finale at sunset.").font(e.t.label(13)).foregroundStyle(e.p.l1).fixedSize(horizontal: false, vertical: true)
            }.padding(12).frame(width: 190, alignment: .leading).background(RoundedRectangle(cornerRadius: 8).fill(e.p.card)).overlay(alignment: .leading) { e.p.acc.frame(width: 3).padding(.vertical, 10) }
                .shadow(color: .black.opacity(0.10), radius: 8, y: 3).offset(x: 120, y: 560)
        }
    }
}

struct CanvasView: View {
    let e: Env
    var body: some View {
        VStack(spacing: 0) {
            Toolbar(e: e, mode: 1, sub: "Board: Look · 6 of 41 decisions placed")
            ZStack(alignment: .bottom) {
                Board(e: e).frame(width: 900, height: 842, alignment: .topLeading)
                VStack {
                    HStack { Seg(e: e, items: ["Look", "Finale", "Tools", "+"], on: 0); Spacer() }.padding(.leading, 16).padding(.top, 6)
                    Spacer()
                }
                HStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Sym(n: "tray", s: 13).foregroundStyle(e.p.l2)
                        Text("Not on this board").font(e.t.body(12, .semibold)).foregroundStyle(e.p.l1)
                        ForEach(["washer", "cradle", "downtown", "haze"], id: \.self) { n in Thumb(name: n, w: 52, h: 32, r: 4) }
                        Text("+31").font(e.t.fact(12)).foregroundStyle(e.p.l2)
                    }.padding(.horizontal, 12).frame(height: 48).background(RoundedRectangle(cornerRadius: 14).fill(e.p.card).shadow(color: .black.opacity(0.14), radius: 12, y: 4))
                    Spacer()
                    HStack(spacing: 12) { Sym(n: "minus"); Text("100%").font(e.t.fact(12)); Sym(n: "plus"); Sym(n: "arrow.up.left.and.arrow.down.right", s: 11) }
                        .foregroundStyle(e.p.l1).padding(.horizontal, 12).frame(height: 32).background(Capsule().fill(e.p.card).shadow(color: .black.opacity(0.14), radius: 8, y: 3))
                }.padding(14)
            }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
        }
    }
}

struct Window<C: View>: View {
    let e: Env; var canvas = false; @ViewBuilder let content: () -> C
    var body: some View {
        HStack(spacing: 0) { Sidebar(e: e); content().frame(width: 900); Inspector(e: e, canvas: canvas) }
            .frame(width: 1448, height: 900).background(e.p.wall)
    }
}

struct Specimen: View {
    let e: Env
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(e.t.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(e.p.l3)
            Text("Environment").font(e.t.section(28)).foregroundStyle(e.p.l1)
            Text("Pure glass, hairline seams").font(e.t.label(18)).foregroundStyle(e.p.l1)
            Text("Noon, late afternoon and sunset backdrops. Locked: the day passes as you climb.").font(e.t.body(13)).foregroundStyle(e.p.l2)
            Text("iter-101 · 29 Nov · 12 images · $0.42 · 0123456789").font(e.t.fact(12)).foregroundStyle(e.p.l3)
        }.padding(26).frame(width: 720, height: 200, alignment: .leading).background(e.p.wall)
    }
}

@MainActor func save<V: View>(_ v: V, _ path: String, scale: CGFloat) {
    let r = ImageRenderer(content: v); r.scale = scale
    guard let cg = r.cgImage, let data = NSBitmapImageRep(cgImage: cg).representation(using: .jpeg, properties: [.compressionFactor: 0.88]) else { fatalError("render failed \(path)") }
    try! data.write(to: URL(fileURLWithPath: path))
}

@main struct Main {
    @MainActor static func main() {
        let a = CommandLine.arguments; thumbs = a[1]; let out = a[2]
        // Proof of which faces macOS really resolves.
        func name(_ f: NSFont) -> String { f.fontName }
        let sys = NSFont.systemFont(ofSize: 20, weight: .semibold)
        print("system     ->", name(sys))
        print("expanded   ->", name(NSFont.systemFont(ofSize: 20, weight: .semibold, width: .expanded)))
        for (n, d) in [("serif", NSFontDescriptor.SystemDesign.serif), ("rounded", .rounded), ("monospaced", .monospaced)] {
            print(n.padding(toLength: 10, withPad: " ", startingAt: 0), "->", name(NSFont(descriptor: sys.fontDescriptor.withDesign(d)!, size: 20)!))
        }
        for t in TypeSet.allCases {
            let e = Env(p: .light, t: t)
            save(Window(e: e) { Library(e: e) }, "\(out)/library-\(t.rawValue).jpg", scale: 1.5)
            save(Specimen(e: e), "\(out)/specimen-\(t.rawValue).jpg", scale: 2)
        }
        for (n, p) in [("light", Palette.light), ("dark", Palette.dark)] {
            let e = Env(p: p, t: .studio)
            save(Window(e: e, canvas: true) { CanvasView(e: e) }, "\(out)/canvas-\(n).jpg", scale: 1.5)
            if n == "dark" { save(Window(e: e) { Library(e: e) }, "\(out)/library-studio-dark.jpg", scale: 1.5) }
        }
    }
}
