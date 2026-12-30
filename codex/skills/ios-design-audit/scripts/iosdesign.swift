// iosdesign: look at one iOS Simulator screen under the settings people really use, and measure it.
// No dependencies beyond Xcode: simctl, CoreGraphics, ImageIO, Vision. Nothing leaves the Mac.
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

func die(_ s: String, _ code: Int32 = 1) -> Never { FileHandle.standardError.write(Data(("iosdesign: " + s + "\n").utf8)); exit(code) }

@discardableResult
func run(_ args: [String]) -> (out: String, ok: Bool) {
    let p = Process(), o = Pipe(), e = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun"); p.arguments = args
    p.standardOutput = o; p.standardError = e
    do { try p.run() } catch { return ("\(error)", false) }
    let d = o.fileHandleForReading.readDataToEndOfFile(), x = e.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    let ok = p.terminationStatus == 0
    return (String(decoding: ok ? d : x, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines), ok)
}

// MARK: Simulators

struct Sim { let udid, name, runtime: String }

func bootedSims() -> [Sim] {
    let r = run(["simctl", "list", "devices", "booted", "-j"])
    guard r.ok, let j = try? JSONSerialization.jsonObject(with: Data(r.out.utf8)) as? [String: Any],
          let groups = j["devices"] as? [String: [[String: Any]]] else { die("simctl failed: \(r.out)") }
    return groups.filter { $0.key.contains("iOS") }.flatMap { key, list in
        list.compactMap { d in
            guard let u = d["udid"] as? String, let n = d["name"] as? String else { return nil }
            return Sim(udid: u, name: n, runtime: key.components(separatedBy: "SimRuntime.").last ?? key)
        }
    }
}

func pickSim(_ wanted: String?) -> Sim {
    let all = bootedSims()
    if let w = wanted {
        let hit = all.filter { $0.udid == w || $0.name == w }
        if hit.count == 1 { return hit[0] }
        die(hit.isEmpty ? "no booted iOS simulator called \(w)" : "several booted simulators are called \(w). Use the UDID.")
    }
    if all.count == 1 { return all[0] }
    if all.isEmpty { die("no booted iOS simulator. Boot one and open the app on the screen you want to check.") }
    die("several simulators are booted. Pass --device with one of these:\n" + all.map { "  \($0.udid)  \($0.name)" }.joined(separator: "\n"))
}

// MARK: Images

func shot(_ sim: Sim, _ url: URL) -> CGImage {
    let r = run(["simctl", "io", sim.udid, "screenshot", "--type=png", url.path])
    guard r.ok, let bytes = try? Data(contentsOf: url), let s = CGImageSourceCreateWithData(bytes as CFData, nil), let i = CGImageSourceCreateImageAtIndex(s, 0, nil) else { die("screenshot failed: \(r.out)") }
    return i
}

struct Pixels {
    let w, h: Int; let d: [UInt8]
    init(_ i: CGImage) {
        w = i.width; h = i.height
        var b = [UInt8](repeating: 0, count: w * h * 4)
        let c = CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); d = b
    }
    func at(_ x: Int, _ y: Int) -> (Int, Int, Int) { let k = (y * w + x) * 4; return (Int(d[k]), Int(d[k + 1]), Int(d[k + 2])) }
}

let statusStrip = 0.065

/// Share of pixels below the status bar that differ visibly.
func changed(_ a: Pixels, _ b: Pixels) -> Double {
    guard a.w == b.w, a.h == b.h else { return 1 }
    var n = 0, total = 0
    for y in stride(from: Int(Double(a.h) * statusStrip), to: a.h, by: 2) {
        for x in stride(from: 0, to: a.w, by: 2) {
            let p = a.at(x, y), q = b.at(x, y); total += 1
            if max(abs(p.0 - q.0), abs(p.1 - q.1), abs(p.2 - q.2)) > 12 { n += 1 }
        }
    }
    return Double(n) / Double(total)
}

/// One flat color below the status bar: the app is still starting, or its content is just fading in.
func blank(_ a: Pixels) -> Bool {
    let c = a.at(a.w / 2, Int(Double(a.h) * 0.08))
    for y in stride(from: Int(Double(a.h) * statusStrip), to: Int(Double(a.h) * 0.97), by: 4) {
        for x in stride(from: 0, to: a.w, by: 4) {
            let p = a.at(x, y); if max(abs(p.0 - c.0), abs(p.1 - c.1), abs(p.2 - c.2)) > 40 { return false }
        }
    }
    return true
}

func luminance(_ c: (Int, Int, Int)) -> Double {
    func f(_ v: Int) -> Double { let s = Double(v) / 255; return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
    return 0.2126 * f(c.0) + 0.7152 * f(c.1) + 0.0722 * f(c.2)
}
func ratio(_ a: (Int, Int, Int), _ b: (Int, Int, Int)) -> Double {
    let x = luminance(a), y = luminance(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05)
}

// MARK: Text on screen

struct Line { let text: String; let box: CGRect } // box in pixels, origin top left

func readText(_ i: CGImage, languages: [String]) -> [Line] {
    let r = VNRecognizeTextRequest(); r.recognitionLevel = .accurate; r.usesLanguageCorrection = false
    if !languages.isEmpty { r.recognitionLanguages = languages } else { r.automaticallyDetectsLanguage = true }
    try? VNImageRequestHandler(cgImage: i).perform([r])
    let W = Double(i.width), H = Double(i.height)
    return (r.results ?? []).compactMap { o in
        guard let t = o.topCandidates(1).first, t.confidence > 0.4 else { return nil }
        let b = o.boundingBox
        return Line(text: t.string, box: CGRect(x: b.minX * W, y: (1 - b.maxY) * H, width: b.width * W, height: b.height * H))
    }
}

/// Contrast between the most common color in the box (background) and the strongest color that covers enough of it (text).
func contrast(_ p: Pixels, _ box: CGRect) -> Double? {
    let r = box.integral.intersection(CGRect(x: 0, y: 0, width: p.w, height: p.h))
    guard r.width > 8, r.height > 8 else { return nil }
    var bins: [Int: (n: Int, r: Int, g: Int, b: Int)] = [:]; var total = 0
    for y in Int(r.minY)..<Int(r.maxY) { for x in Int(r.minX)..<Int(r.maxX) {
        let c = p.at(x, y), k = (c.0 >> 4) << 8 | (c.1 >> 4) << 4 | (c.2 >> 4)
        var e = bins[k] ?? (0, 0, 0, 0); e.n += 1; e.r += c.0; e.g += c.1; e.b += c.2; bins[k] = e; total += 1
    } }
    func mean(_ e: (n: Int, r: Int, g: Int, b: Int)) -> (Int, Int, Int) { (e.r / e.n, e.g / e.n, e.b / e.n) }
    guard let back = bins.values.max(by: { $0.n < $1.n }), Double(back.n) / Double(total) > 0.35 else { return nil } // photos, gradients and glass: not measurable
    let bg = mean(back)
    return bins.values.filter { Double($0.n) / Double(total) > 0.015 }.map { ratio(mean($0), bg) }.max()
}

// MARK: Variants

struct Variant { let key, title: String; let apply: (Sim) -> Void }
let reduceKey = ["defaults", "write", "com.apple.Accessibility", "EnhancedBackgroundContrastEnabled", "-bool"]
func ui(_ s: Sim, _ a: String...) { run(["simctl", "ui", s.udid] + a) }

struct Saved {
    let appearance, size, contrast: String
    init(_ s: Sim) {
        appearance = run(["simctl", "ui", s.udid, "appearance"]).out
        size = run(["simctl", "ui", s.udid, "content_size"]).out
        contrast = run(["simctl", "ui", s.udid, "increase_contrast"]).out
    }
    func restore(_ s: Sim) {
        if ["light", "dark"].contains(appearance) { ui(s, "appearance", appearance) }
        if !["unknown", "unsupported", ""].contains(size) { ui(s, "content_size", size) }
        if ["enabled", "disabled"].contains(contrast) { ui(s, "increase_contrast", contrast) }
    }
}
func base(_ s: Sim) { ui(s, "appearance", "light"); ui(s, "content_size", "large"); ui(s, "increase_contrast", "disabled") }

var cleanup: (() -> Void)?
signal(SIGINT) { _ in cleanup?(); exit(130) }
signal(SIGTERM) { _ in cleanup?(); exit(143) }

// MARK: Sheet

func sheet(_ items: [(String, CGImage)], _ url: URL) {
    let w = 420.0, gap = 28.0, head = 52.0
    let h = items.map { w * Double($0.1.height) / Double($0.1.width) }.max()!
    let W = Int(gap + Double(items.count) * (w + gap)), H = Int(head + h + gap)
    let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.interpolationQuality = .high
    c.setFillColor(CGColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    for (k, it) in items.enumerated() {
        let x = gap + Double(k) * (w + gap), ih = w * Double(it.1.height) / Double(it.1.width)
        let r = CGRect(x: x, y: Double(H) - head - ih, width: w, height: ih)
        c.saveGState(); c.addPath(CGPath(roundedRect: r, cornerWidth: 34, cornerHeight: 34, transform: nil)); c.clip(); c.draw(it.1, in: r); c.restoreGState()
        (it.0 as NSString).draw(at: CGPoint(x: x + 6, y: Double(H) - 40), withAttributes: [.font: NSFont.systemFont(ofSize: 22, weight: .semibold), .foregroundColor: NSColor.black])
    }
    guard let i = c.makeImage(), let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { die("could not write \(url.path)") }
    CGImageDestinationAddImage(d, i, nil); CGImageDestinationFinalize(d)
}

// MARK: check

func check(_ name: String, device: String?, bundle: String?, launchArgs: [String], delay: Double, out: String, languages: [String]) {
    let sim = pickSim(device), saved = Saved(sim)
    let dir = URL(fileURLWithPath: out).appendingPathComponent(name)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let oldSheet = dir.appendingPathComponent("sheet.png"), keep = dir.appendingPathComponent("sheet-previous.png")
    if FileManager.default.fileExists(atPath: oldSheet.path) { try? FileManager.default.removeItem(at: keep); try? FileManager.default.moveItem(at: oldSheet, to: keep) }
    let ignore = URL(fileURLWithPath: out).appendingPathComponent(".gitignore")
    if !FileManager.default.fileExists(atPath: ignore.path) { try? "*\n".write(to: ignore, atomically: true, encoding: .utf8) }
    var glassWas: String?
    cleanup = {
        saved.restore(sim)
        if let g = glassWas {
            if g == "1" { run(["simctl", "spawn", sim.udid] + reduceKey + ["true"]) }
            else if g == "0" { run(["simctl", "spawn", sim.udid] + reduceKey + ["false"]) }
            else { run(["simctl", "spawn", sim.udid, "defaults", "delete", "com.apple.Accessibility", "EnhancedBackgroundContrastEnabled"]) }
        }
    }
    func relaunch() {
        guard let b = bundle else { return }
        run(["simctl", "terminate", sim.udid, b])
        let r = run(["simctl", "launch", sim.udid, b] + launchArgs)
        if !r.ok { cleanup?(); die("could not launch \(b): \(r.out)") }
        // Wait for the launch screen to go: something on screen, and two shots in a row that match. 20 tries at most.
        Thread.sleep(forTimeInterval: 2)
        let tmp = dir.appendingPathComponent(".launch.png"); var last: Pixels?
        for _ in 0..<20 {
            let now = Pixels(shot(sim, tmp))
            if !blank(now), let l = last, changed(l, now) < 0.002 { break }
            last = now; Thread.sleep(forTimeInterval: 0.8)
        }
        try? FileManager.default.removeItem(at: tmp)
    }
    // Settings change with an animation. Shoot until two shots in a row match, so no capture catches it halfway.
    func take(_ key: String) -> CGImage {
        Thread.sleep(forTimeInterval: delay)
        let url = dir.appendingPathComponent(key + ".png")
        var img = shot(sim, url), last = Pixels(img)
        for _ in 0..<5 {
            Thread.sleep(forTimeInterval: 0.4)
            img = shot(sim, url); let now = Pixels(img)
            if changed(last, now) < 0.002 { break }
            last = now
        }
        return img
    }

    base(sim); if bundle != nil { relaunch() }
    var shots: [(key: String, title: String, img: CGImage)] = []
    let first = take("light")
    if blank(Pixels(first)) { cleanup?(); die("the screen is blank. Wait until the app has loaded and try again.") }
    shots.append(("light", "Light", first))
    ui(sim, "appearance", "dark"); shots.append(("dark", "Dark", take("dark"))); ui(sim, "appearance", "light")
    ui(sim, "content_size", "extra-extra-extra-large"); shots.append(("large-text", "Large text", take("large-text")))
    ui(sim, "content_size", "accessibility-extra-extra-extra-large"); shots.append(("largest-text", "Largest text", take("largest-text")))
    ui(sim, "content_size", "large")
    ui(sim, "increase_contrast", "enabled"); shots.append(("contrast", "Increase Contrast", take("contrast"))); ui(sim, "increase_contrast", "disabled")
    let again = take("light-again")
    if bundle != nil {
        let g = run(["simctl", "spawn", sim.udid, "defaults", "read", "com.apple.Accessibility", "EnhancedBackgroundContrastEnabled"]); glassWas = g.ok ? g.out : "unset"
        run(["simctl", "spawn", sim.udid] + reduceKey + ["true"]); relaunch()
        shots.append(("reduce-transparency", "Reduce Transparency", take("reduce-transparency")))
        run(["simctl", "spawn", sim.udid] + reduceKey + ["false"]); relaunch()
    }
    cleanup?(); cleanup = nil
    try? FileManager.default.removeItem(at: dir.appendingPathComponent("light-again.png"))

    let sheetURL = dir.appendingPathComponent("sheet.png")
    sheet(shots.map { ($0.title, $0.img) }, sheetURL)

    // Findings
    let px = Dictionary(uniqueKeysWithValues: shots.map { ($0.key, Pixels($0.img)) })
    let ref = px["light"]!, noise = changed(ref, Pixels(again))
    let scale = Double(first.width) >= 1000 ? 3.0 : 2.0
    var found: [String] = [], notes: [String] = []
    if noise > 0.02 { notes.append(String(format: "The screen moved by itself between two identical shots (%.1f%%). Animation or live data can hide or fake a result.", noise * 100)) }
    func delta(_ k: String) -> Double { changed(ref, px[k]!) }
    if delta("dark") < max(0.01, noise * 1.5) { found.append("[dark] Dark Mode changes nothing on this screen. Look for fixed colors, or .preferredColorScheme(.light).") }
    if delta("largest-text") < max(0.004, noise * 1.5) { found.append("[text] The text size setting changes nothing. Look for .font(.system(size:)) and fixed custom fonts.") }

    var read = [[Line]](repeating: [], count: shots.count); let lock = NSLock()
    DispatchQueue.concurrentPerform(iterations: shots.count) { k in
        let t = readText(shots[k].img, languages: languages); lock.lock(); read[k] = t; lock.unlock()
    }
    let lines = Dictionary(uniqueKeysWithValues: zip(shots.map(\.key), read))
    let W = Double(first.width), H = Double(first.height)
    func body(_ k: String) -> [Line] { lines[k]!.filter { $0.box.midY > H * statusStrip } }
    func short(_ s: String) -> String { "“" + (s.count > 44 ? s.prefix(42) + "…" : s) + "”" }

    for s in shots {
        for l in body(s.key) {
            let t = l.text.trimmingCharacters(in: .whitespaces)
            if t.count > 3, t.hasSuffix("…") || t.hasSuffix("...") || t.hasSuffix("..") { found.append("[cut] \(s.title): \(short(t)) is cut off with an ellipsis.") }
            if t.count > 2, l.box.minX < W * 0.004 || l.box.maxX > W * 0.996 { found.append("[edge] \(s.title): \(short(t)) touches the edge of the screen.") }
        }
    }
    // Text you can read in Light that blends into the background in the same place with another setting.
    for key in ["dark", "contrast"] {
        let title = shots.first { $0.key == key }!.title
        for l in body("light") {
            guard let was = contrast(ref, l.box), let now = contrast(px[key]!, l.box) else { continue }
            if was >= 1.6, now < 1.25 { found.append("[gone] \(title): \(short(l.text)) disappears. It has the same color as its background.") }
        }
    }
    // One line for each text, with the settings where it fails.
    var low: [(text: String, where_: [String])] = []
    for key in ["light", "dark", "contrast"] {
        let title = shots.first { $0.key == key }!.title
        for l in body(key) where l.text.filter(\.isLetter).count > 1 {
            guard let c = contrast(px[key]!, l.box) else { continue }
            let need = l.box.height / scale >= 24 ? 3.0 : 4.5 // a 24 pt tall line is roughly large text
            guard c < need else { continue }
            let hit = String(format: "%@ %.1f:1", title, c)
            if let k = low.firstIndex(where: { $0.text == l.text }) { low[k].where_.append(hit) } else { low.append((l.text, [hit])) }
        }
    }
    for l in low { found.append("[contrast] \(short(l.text)) is hard to read: \(l.where_.joined(separator: ", ")). Aim for 4.5:1, or 3:1 for large text. Fine if the control is disabled.") }
    let small = body("light").filter { $0.text.filter(\.isLetter).count > 2 && $0.box.height / scale < 6.5 }
    for l in small { found.append(String(format: "[small] Light: %@ is very small (about %.0f pt tall on screen). Apple's minimum text size on iOS is 11 pt.", short(l.text), l.box.height / scale)) }

    var seen = Set<String>(); found = found.filter { seen.insert($0).inserted }

    // Compare with the previous run of the same screen. The numbers are left out, so 2.4:1 and 2.5:1 count as the same finding.
    func id(_ s: String) -> String { (s.hasPrefix("[contrast]") ? s.components(separatedBy: " is hard to read").first! : s).replacingOccurrences(of: #"\d+(\.\d+)?"#, with: "#", options: .regularExpression) }
    let store = dir.appendingPathComponent("findings.json")
    let before = (try? JSONDecoder().decode([String].self, from: Data(contentsOf: store)))
    try? JSONEncoder().encode(found).write(to: store)
    var trend = ""
    if let b = before {
        let old = Set(b.map(id)), now = Set(found.map(id))
        let fixed = b.filter { !now.contains(id($0)) }, new = found.filter { !old.contains(id($0)) }
        trend = "since the last run: \(fixed.count) gone, \(new.count) new, \(found.count - new.count) still there"
        for f in new { notes.append("NEW since the last run: \(f)") }
        for f in fixed { notes.append("Gone since the last run: \(f)") }
    }
    var md = "# iOS design check: \(name)\n\n\(sim.name), \(sim.runtime.replacingOccurrences(of: "-", with: " "))\n\n![](sheet.png)\n\n## Measured\n\n"
    md += found.isEmpty ? "Nothing measurable failed. That doesn't mean the design is good: look at the sheet.\n" : found.map { "- \($0)\n" }.joined()
    if !notes.isEmpty { md += "\n## Notes\n\n" + notes.map { "- \($0)\n" }.joined() }
    if bundle == nil { md += "\nReduce Transparency was not checked. Pass --bundle <id> to relaunch the app with it (the app must open on this screen).\n" }
    try? md.write(to: dir.appendingPathComponent("report.md"), atomically: true, encoding: .utf8)

    print("\(name): \(found.count) measured finding\(found.count == 1 ? "" : "s")")
    if !trend.isEmpty { print("  \(trend)") }
    for f in found { print("  \(f)") }
    for n in notes { print("  note: \(n)") }
    print("sheet:  \(sheetURL.path)\nreport: \(dir.appendingPathComponent("report.md").path)")
    print("Your simulator settings are back as they were. Now open the sheet and look at it.")
    exit(found.isEmpty ? 0 : 3)
}

// MARK: scan

func scan(_ path: String) {
    let rules: [(String, String)] = [
        (#"\.font\(\s*\.system\(\s*size:"#, "fixed font size: ignores the text size setting. Use a text style such as .body or .headline"),
        (#"\.custom\([^)]*fixedSize:"#, "custom font with a fixed size: use relativeTo:"),
        (#"\.fixedSize\(\)"#, "fixedSize() on text can push it off the screen"),
        (#"\.lineLimit\(1\)"#, "one line only: check it at the largest text size"),
        (#"\.preferredColorScheme\(\s*\.light"#, "forces Light Mode"),
        (#"(foregroundStyle|foregroundColor|background)\(\s*(Color)?\.(black|white)\s*\)"#, "fixed black or white: check it in Dark Mode"),
        (#"UIScreen\.main"#, "UIScreen.main: use the size of the container instead"),
        (#"\.opacity\([^)]*\)[\s\n]*\.glassEffect|\.glassEffect\([^\n]*\)[\s\n]*\.opacity\("#, "opacity on glass: it can lose the glass look"),
        (#"\.toolbarBackground\((?!\s*\.hidden)"#, "custom bar background: can cover the system glass on iOS 26 and later"),
        (#"sparkles|wand\.and\.(stars|rays)"#, "AI-style icon: use one that says what the button does"),
        (#"LinearGradient\([^)]*\.(purple|indigo)"#, "purple gradient: a common sign of generated UI. Keep it only if it's your brand"),
    ]
    var files: [URL] = []; let root = URL(fileURLWithPath: path)
    var isDir: ObjCBool = false
    guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { die("no such path: \(path)") }
    if isDir.boolValue {
        for case let u as URL in FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])! where u.pathExtension == "swift"
            && !["/.build/", "/Pods/", "/DerivedData/", "/Carthage/", "/checkouts/"].contains(where: u.path.contains) { files.append(u) }
    } else { files = [root] }
    var n = 0
    for f in files.sorted(by: { $0.path < $1.path }) {
        guard let s = try? String(contentsOf: f, encoding: .utf8) else { continue }
        let ns = s as NSString
        for (rx, why) in rules {
            for m in (try! NSRegularExpression(pattern: rx)).matches(in: s, range: NSRange(location: 0, length: ns.length)) {
                let line = ns.substring(to: m.range.location).components(separatedBy: "\n").count
                let raw = ns.substring(with: ns.lineRange(for: NSRange(location: m.range.location, length: 0))).trimmingCharacters(in: .whitespaces)
                if raw.hasPrefix("//") { continue }
                print("\(f.path):\(line): \(why)"); n += 1
            }
        }
    }
    print("\(files.count) Swift files, \(n) places to look at. These are hints, not errors.")
}

// MARK: main

let help = """
iosdesign: check one iOS Simulator screen in Light, Dark, large text and Increase Contrast, and measure it.

  iosdesign check <name> [--device <udid|name>] [--bundle <id>] [--launch-arg <arg>]... [--delay <s>] [--lang en-US] [--out <dir>]
  iosdesign scan <file or folder>
  iosdesign devices

check  The app must be open on the screen you want. With --bundle it relaunches the app, so it also checks Reduce Transparency.
       Exit code 0: nothing measurable failed. 3: there are findings. 1: it could not run.
scan   Lists Swift lines that often cause design problems. It reads files only.
"""
var a = Array(CommandLine.arguments.dropFirst())
guard let cmd = a.first else { print(help); exit(0) }
a.removeFirst()
var pos: [String] = [], opt: [String: [String]] = [:]
while !a.isEmpty {
    let x = a.removeFirst()
    if x.hasPrefix("--") {
        guard ["--device", "--bundle", "--launch-arg", "--delay", "--lang", "--out"].contains(x) else { die("unknown option \(x)\n\n\(help)") }
        guard !a.isEmpty else { die("\(x) needs a value") }
        opt[x, default: []].append(a.removeFirst())
    } else { pos.append(x) }
}
switch cmd {
case "check":
    guard let n = pos.first, n.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil, !n.hasPrefix(".") else { die("give the screen a short name: iosdesign check checkout") }
    check(n, device: opt["--device"]?.last ?? ProcessInfo.processInfo.environment["IOSDESIGN_DEVICE"], bundle: opt["--bundle"]?.last, launchArgs: opt["--launch-arg"] ?? [],
          delay: Double(opt["--delay"]?.last ?? "") ?? 1.2, out: opt["--out"]?.last ?? ".iosdesign", languages: opt["--lang"] ?? [])
case "scan": guard let p = pos.first else { die("give a file or folder") }; scan(p)
case "devices": for s in bootedSims() { print("\(s.udid)  \(s.name)  \(s.runtime)") }
case "help", "--help", "-h": print(help)
default: die("unknown command \(cmd)\n\n\(help)")
}
