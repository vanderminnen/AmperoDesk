import SwiftUI

/// Which pedal a chain slot holds, worked out from the effect module and group
/// in Hotone's Effect List (for example DRV + Overdrive = overdrive pedal,
/// MOD + Chorus = chorus pedal, DLY = delay, RVB = reverb).
enum PedalKind: String, CaseIterable {
    case overdrive, distortion, fuzz
    case chorus, flanger, phaser, tremolo, vibrato
    case delay, reverb
    case compressor, boost, gate, wah, volume, filter, pitch
    case amp, cab, ir, eq, nam, loop, split
    case tapTempo, tuner
    case scene, patch, bypass
    case pedal

    static func of(module: String?, group: String? = nil, name: String? = nil) -> PedalKind {
        guard let module else { return .pedal }
        let m = module.uppercased()
        let g = (group ?? "").lowercased()
        let n = (name ?? "").lowercased()
        switch m {
        case "DRV":
            if g.contains("fuzz") { return .fuzz }
            if g.contains("distortion") { return .distortion }
            if g.contains("overdrive") { return .overdrive }
            // Bass drives: the lighter ones are overdrives, the heavy ones distortions.
            if n.contains("grinder") || n.contains("behemoth") || n.contains("hammer") { return .distortion }
            return .overdrive
        case "MOD":
            if g.contains("flanger") { return .flanger }
            if g.contains("phaser") { return .phaser }
            if g.contains("tremolo") { return .tremolo }
            if g.contains("vibrato") { return .vibrato }
            if g.contains("slow attack") { return .tremolo }
            if g.contains("special") { return .pedal }
            return .chorus
        case "DLY": return .delay
        case "RVB": return .reverb
        case "DYN":
            if g.contains("boost") { return .boost }
            if g.contains("noise") { return .gate }
            return .compressor
        case "WAH": return .wah
        case "VOL": return .volume
        case "FREQ":
            if g.contains("pitch") || n.contains("octave") || n.contains("shift") { return .pitch }
            return .filter
        case "AMP", "PRE AMP", "CLONE": return .amp
        case "CAB": return .cab
        case "IR": return .ir
        case "EQ", "GLOBAL EQ": return .eq
        case "NAM": return .nam
        case "FX LOOP", "FX SND", "FX RTN": return .loop
        case "SPLIT MIXER": return .split
        default: return .pedal
        }
    }

    /// Short name of the pedal type, for labels and help text.
    var title: String {
        switch self {
        case .overdrive: return "Overdrive"
        case .distortion: return "Distortion"
        case .fuzz: return "Fuzz"
        case .chorus: return "Chorus"
        case .flanger: return "Flanger"
        case .phaser: return "Phaser"
        case .tremolo: return "Tremolo"
        case .vibrato: return "Vibrato"
        case .delay: return "Delay"
        case .reverb: return "Reverb"
        case .compressor: return "Compressor"
        case .boost: return "Boost"
        case .gate: return "Noise gate"
        case .wah: return "Wah"
        case .volume: return "Volume"
        case .filter: return "Filter"
        case .pitch: return "Pitch"
        case .amp: return "Amp"
        case .cab: return "Cabinet"
        case .ir: return "IR"
        case .eq: return "EQ"
        case .nam: return "NAM"
        case .loop: return "FX loop"
        case .split: return "Split mixer"
        case .tapTempo: return "Tap tempo"
        case .tuner: return "Tuner"
        case .scene: return "Scene"
        case .patch: return "Patch"
        case .bypass: return "Bypass"
        case .pedal: return "Pedal"
        }
    }

    /// Body colour of the pedal picture. These are the module colours of the
    /// Ampero II Stomp manual ("Function/Module Color" table): DYN/EQ cyan,
    /// FREQ/AMP blue, WAH/VOL purple, DRV/DLY red, IR/NAM/Tuner white,
    /// PRE AMP/MOD green, CAB/RVB/FX/CLONE yellow.
    var bodyColor: Color {
        switch self {
        case .overdrive, .distortion, .fuzz, .delay: return Color(hex: 0xE0433F)
        case .chorus, .flanger, .phaser, .tremolo, .vibrato: return Color(hex: 0x2FA85A)
        case .reverb, .cab, .loop: return Color(hex: 0xD9A21E)
        case .compressor, .boost, .gate, .eq: return Color(hex: 0x1FA3C4)
        case .filter, .pitch, .amp: return Color(hex: 0x3B7BE0)
        case .wah, .volume: return Color(hex: 0x8358DB)
        case .ir, .nam, .tuner, .scene, .patch: return Color(hex: 0xE8E8E8)
        case .tapTempo: return Color(hex: 0x3B82F6)
        case .split, .bypass, .pedal: return Color(hex: 0x6B7280)
        }
    }
}

/// Drawn pedal icons, one picture for each pedal type: a stomp box in the
/// module colour of the manual, with its knobs, LED, footswitch and the sound
/// shape in the middle. Overdrive = soft rounded clip; distortion = hard square
/// clip; fuzz = ragged spikes; chorus = two voices; flanger = wave with a
/// sweep; phaser = crossing waves; tremolo = pulsing bars; vibrato = wave with
/// wobble marks; delay = fading echoes; reverb = spreading arcs.
struct PedalTypeIcon: View {
    let kind: PedalKind
    /// Body colour. nil = the module colour of the manual for this pedal type.
    var color: Color? = nil
    var size: CGFloat = 28
    /// true = the pedal is off: grey body and dim glyph.
    var off: Bool = false

    var body: some View {
        Canvas { context, canvasSize in
            let side = min(canvasSize.width, canvasSize.height)
            guard side > 0 else { return }
            let lightBody = [PedalKind.ir, .nam, .tuner, .scene, .patch].contains(kind)
            let pen = IconPen(ctx: context, side: side, tint: color ?? kind.bodyColor, off: off, darkInk: lightBody && !off)
            pen.draw(kind)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Drawing helper that works in a 0...1 square and scales to the icon size.
private struct IconPen {
    let ctx: GraphicsContext
    let side: CGFloat
    let tint: Color
    let off: Bool
    let darkInk: Bool

    private var lw: CGFloat { max(1.0, side * 0.055) }
    private var glyphInk: Color { darkInk ? Color(hex: 0x26282D).opacity(0.92) : Color.white.opacity(off ? 0.72 : 0.96) }
    private var bodyBase: Color { off ? Color(hex: 0x5C636E) : tint }

    private func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    private func scaled(_ path: Path) -> Path {
        path.applying(CGAffineTransform(scaleX: side, y: side))
    }

    private func stroke(_ path: Path, _ width: CGFloat = 1, _ alpha: CGFloat = 1, _ color: Color? = nil) {
        ctx.stroke(scaled(path), with: .color((color ?? glyphInk).opacity(alpha)),
                   style: StrokeStyle(lineWidth: lw * width, lineCap: .round, lineJoin: .round))
    }

    private func fill(_ path: Path, _ color: Color) {
        ctx.fill(scaled(path), with: .color(color))
    }

    private func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ alpha: CGFloat = 1, _ color: Color? = nil) {
        fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), (color ?? glyphInk).opacity(alpha))
    }

    private func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ width: CGFloat = 1, _ alpha: CGFloat = 1) {
        stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), width, alpha)
    }

    private func line(_ points: [CGPoint], _ width: CGFloat = 1, _ alpha: CGFloat = 1) {
        guard let first = points.first else { return }
        var p = Path()
        p.move(to: first)
        for pt in points.dropFirst() { p.addLine(to: pt) }
        stroke(p, width, alpha)
    }

    private func roundedBox(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }

    /// Smooth sine wave in unit space, left to right.
    private func wave(y: CGFloat, amp: CGFloat, x0: CGFloat, x1: CGFloat, cycles: Int, up: Bool = true) -> Path {
        var p = Path()
        let half = (x1 - x0) / CGFloat(cycles * 2)
        var x = x0
        p.move(to: P(x, y))
        for i in 0..<(cycles * 2) {
            let goUp = (i % 2 == 0) == up
            let cy = y + (goUp ? -amp : amp) * 1.33
            p.addCurve(to: P(x + half, y),
                       control1: P(x + half * 0.36, cy),
                       control2: P(x + half * 0.64, cy))
            x += half
        }
        return p
    }

    // MARK: - Stomp box shell

    /// The pedal body: coloured case, three knobs, LED and the chrome
    /// footswitch at the bottom. `knobAngles` gives the pointer positions.
    private func shell(knobAngles: [CGFloat] = [-0.6, 0.0, 0.6], ledOn: Bool = true) {
        let rect = CGRect(x: 0.16, y: 0.05, width: 0.68, height: 0.90)
        let body = Path(roundedRect: rect, cornerRadius: 0.14)
        ctx.fill(scaled(body), with: .color(bodyBase))
        ctx.fill(scaled(body), with: .linearGradient(
            Gradient(colors: [Color.white.opacity(off ? 0.08 : 0.36), Color.white.opacity(0.0), Color.black.opacity(0.34)]),
            startPoint: P(side * 0.20, side * 0.06), endPoint: P(side * 0.80, side * 0.94)))
        ctx.stroke(scaled(body), with: .color(Color.black.opacity(0.48)), lineWidth: lw * 0.6)
        // Inner highlight so the case reads as a rounded box.
        ctx.stroke(scaled(Path(roundedRect: rect.insetBy(dx: 0.022, dy: 0.022), cornerRadius: 0.12)),
                   with: .color(Color.white.opacity(off ? 0.10 : 0.22)), lineWidth: lw * 0.35)

        // LED between the knobs and the top edge.
        let led = P(0.5, 0.125)
        dot(led.x, led.y, 0.034, 0.35, Color.black)
        let ledInk: Color = darkInk ? Color(hex: 0x26282D) : Color.white
        dot(led.x, led.y, 0.024, off ? 0.28 : (ledOn ? 1 : 0.35), ledInk)

        // Knobs.
        let xs: [CGFloat] = knobAngles.count == 1 ? [0.50] : (knobAngles.count == 2 ? [0.37, 0.63] : [0.32, 0.50, 0.68])
        for (i, a) in knobAngles.enumerated() where i < xs.count {
            let c = P(xs[i], 0.245)
            let r: CGFloat = 0.052
            fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), Color(hex: 0x16181C).opacity(0.92))
            ring(c.x, c.y, r, 0.4, 0.55)
            var tick = Path()
            tick.move(to: c)
            tick.addLine(to: P(c.x + sin(a) * r * 0.80, c.y - cos(a) * r * 0.80))
            stroke(tick, 0.55, 0.95)
        }

        // Chrome footswitch.
        let c = P(0.5, 0.795)
        let r: CGFloat = 0.105
        let outer = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.fill(scaled(outer), with: .linearGradient(
            Gradient(colors: [Color(white: 0.96), Color(white: 0.60)]),
            startPoint: P(side * (c.x - r), side * (c.y - r)), endPoint: P(side * (c.x + r), side * (c.y + r))))
        ctx.stroke(scaled(outer), with: .color(Color.black.opacity(0.50)), lineWidth: lw * 0.5)
        let inner = Path(ellipseIn: CGRect(x: c.x - 0.048, y: c.y - 0.048, width: 0.096, height: 0.096))
        ctx.fill(scaled(inner), with: .color(Color(white: off ? 0.38 : 0.30)))
        ctx.stroke(scaled(inner), with: .color(Color.black.opacity(0.45)), lineWidth: lw * 0.4)
    }

    // MARK: - Dispatch

    func draw(_ kind: PedalKind) {
        switch kind {
        case .overdrive:
            shell(knobAngles: [-0.7, 0.0, 0.7]); overdriveGlyph()
        case .distortion:
            shell(knobAngles: [-0.5, 0.1, 0.8]); distortionGlyph()
        case .fuzz:
            shell(knobAngles: [-0.8, 0.3]); fuzzGlyph()
        case .chorus:
            shell(knobAngles: [-0.6, 0.0, 0.6]); chorusGlyph()
        case .flanger:
            shell(knobAngles: [-0.6, 0.2, 0.7]); flangerGlyph()
        case .phaser:
            shell(knobAngles: [-0.4, 0.4]); phaserGlyph()
        case .tremolo:
            shell(knobAngles: [-0.5, 0.5]); tremoloGlyph()
        case .vibrato:
            shell(knobAngles: [-0.6, 0.0, 0.6]); vibratoGlyph()
        case .delay:
            shell(knobAngles: [-0.6, 0.0, 0.6]); delayGlyph()
        case .reverb:
            shell(knobAngles: [-0.6, 0.0, 0.6]); reverbGlyph()
        case .compressor:
            shell(knobAngles: [-0.5, 0.3]); compressorGlyph()
        case .boost:
            shell(knobAngles: [0.3]); boostGlyph()
        case .gate:
            shell(knobAngles: [-0.5, 0.2, 0.7]); gateGlyph()
        case .wah:
            shell(knobAngles: [-0.4, 0.4]); wahGlyph()
        case .volume:
            shell(knobAngles: [0.0]); volumeGlyph()
        case .filter:
            shell(knobAngles: [-0.4, 0.2, 0.7]); filterGlyph()
        case .pitch:
            shell(knobAngles: [-0.5, 0.0, 0.5]); pitchGlyph()
        case .amp:
            ampGlyph()
        case .cab:
            cabGlyph()
        case .ir:
            irGlyph()
        case .eq:
            shell(knobAngles: [-0.5, 0.5]); eqGlyph()
        case .nam:
            namGlyph()
        case .loop:
            shell(knobAngles: [0.2]); loopGlyph()
        case .split:
            shell(knobAngles: [0.2]); splitGlyph()
        case .tapTempo:
            shell(knobAngles: [0.4]); tapGlyph()
        case .tuner:
            shell(knobAngles: [], ledOn: false); tunerGlyph()
        case .scene:
            shell(knobAngles: [], ledOn: true); sceneGlyph()
        case .patch:
            shell(knobAngles: [], ledOn: true); patchGlyph()
        case .bypass:
            shell(knobAngles: [], ledOn: false); bypassGlyph()
        case .pedal:
            shell(knobAngles: [-0.6, 0.0, 0.6]); pedalGlyph()
        }
    }

    // MARK: - Sound glyphs (centre of the pedal, y ≈ 0.49)

    private func overdriveGlyph() {
        var p = Path()
        p.move(to: P(0.27, 0.50))
        p.addCurve(to: P(0.36, 0.385), control1: P(0.28, 0.445), control2: P(0.31, 0.385))
        p.addLine(to: P(0.43, 0.385))
        p.addCurve(to: P(0.50, 0.49), control1: P(0.47, 0.385), control2: P(0.46, 0.445))
        p.addCurve(to: P(0.57, 0.585), control1: P(0.54, 0.535), control2: P(0.53, 0.585))
        p.addLine(to: P(0.64, 0.585))
        p.addCurve(to: P(0.73, 0.48), control1: P(0.68, 0.585), control2: P(0.70, 0.535))
        stroke(p, 1.05)
    }

    private func distortionGlyph() {
        line([P(0.27, 0.50), P(0.39, 0.50), P(0.39, 0.385), P(0.50, 0.385),
              P(0.50, 0.60), P(0.61, 0.60), P(0.61, 0.455), P(0.73, 0.455)], 1.05)
    }

    private func fuzzGlyph() {
        let ys: [CGFloat] = [0.50, 0.38, 0.61, 0.37, 0.60, 0.385, 0.595, 0.40, 0.565, 0.47]
        var pts: [CGPoint] = []
        for (i, y) in ys.enumerated() {
            pts.append(P(0.27 + CGFloat(i) * (0.46 / CGFloat(ys.count - 1)), y))
        }
        line(pts, 0.95)
    }

    private func chorusGlyph() {
        stroke(wave(y: 0.425, amp: 0.075, x0: 0.27, x1: 0.73, cycles: 1, up: true), 0.95)
        stroke(wave(y: 0.565, amp: 0.075, x0: 0.27, x1: 0.73, cycles: 1, up: true), 0.95, 0.60)
    }

    private func flangerGlyph() {
        stroke(wave(y: 0.575, amp: 0.075, x0: 0.27, x1: 0.70, cycles: 1, up: true), 0.95)
        line([P(0.33, 0.60), P(0.69, 0.355)], 0.9, 0.9)
        line([P(0.59, 0.365), P(0.695, 0.35), P(0.675, 0.45)], 0.9, 0.9)
    }

    private func phaserGlyph() {
        stroke(wave(y: 0.49, amp: 0.135, x0: 0.27, x1: 0.73, cycles: 1, up: true), 0.95)
        stroke(wave(y: 0.49, amp: 0.135, x0: 0.27, x1: 0.73, cycles: 1, up: false), 0.95, 0.58)
    }

    private func tremoloGlyph() {
        let bars: [(CGFloat, CGFloat)] = [(0.30, 0.20), (0.435, 0.075), (0.565, 0.20), (0.70, 0.075)]
        for (x, h) in bars {
            fill(roundedBox(x - 0.038, 0.49 - h / 2, 0.076, h, 0.036), glyphInk)
        }
    }

    private func vibratoGlyph() {
        stroke(wave(y: 0.565, amp: 0.065, x0: 0.27, x1: 0.73, cycles: 2, up: true), 0.9)
        line([P(0.42, 0.375), P(0.355, 0.415), P(0.42, 0.455)], 0.85, 0.9)
        line([P(0.58, 0.375), P(0.645, 0.415), P(0.58, 0.455)], 0.85, 0.9)
    }

    private func delayGlyph() {
        dot(0.31, 0.49, 0.075, 1)
        dot(0.47, 0.49, 0.055, 0.80)
        dot(0.60, 0.49, 0.040, 0.62)
        dot(0.70, 0.49, 0.028, 0.46)
    }

    private func reverbGlyph() {
        dot(0.30, 0.49, 0.045, 1)
        let arcs: [(CGFloat, CGFloat)] = [(0.105, 0.95), (0.195, 0.72), (0.285, 0.46)]
        for (r, a) in arcs {
            var p = Path()
            p.addArc(center: P(0.30, 0.49), radius: r, startAngle: .degrees(-50), endAngle: .degrees(50), clockwise: false)
            stroke(p, 0.9, a)
        }
    }

    private func compressorGlyph() {
        stroke(wave(y: 0.49, amp: 0.042, x0: 0.27, x1: 0.73, cycles: 2, up: true), 0.9)
        line([P(0.50, 0.325), P(0.50, 0.415)], 0.85)
        line([P(0.445, 0.365), P(0.50, 0.418), P(0.555, 0.365)], 0.85)
        line([P(0.50, 0.655), P(0.50, 0.565)], 0.85)
        line([P(0.445, 0.615), P(0.50, 0.562), P(0.555, 0.615)], 0.85)
    }

    private func boostGlyph() {
        line([P(0.50, 0.60), P(0.50, 0.375)], 1.05)
        line([P(0.405, 0.465), P(0.50, 0.37), P(0.595, 0.465)], 1.05)
        line([P(0.32, 0.60), P(0.68, 0.60)], 0.9, 0.75)
    }

    private func gateGlyph() {
        stroke(wave(y: 0.49, amp: 0.125, x0: 0.27, x1: 0.47, cycles: 1, up: true), 0.95)
        line([P(0.56, 0.49), P(0.73, 0.49)], 0.95, 0.9)
        line([P(0.53, 0.36), P(0.53, 0.62)], 0.7, 0.55)
    }

    private func wahGlyph() {
        var arc = Path()
        arc.addArc(center: P(0.50, 0.61), radius: 0.245, startAngle: .degrees(-150), endAngle: .degrees(-30), clockwise: false)
        stroke(arc, 0.85, 0.7)
        let tread = Path(roundedRect: CGRect(x: -0.16, y: -0.085, width: 0.32, height: 0.17), cornerSize: CGSize(width: 0.06, height: 0.06))
            .applying(CGAffineTransform(rotationAngle: -0.38))
            .applying(CGAffineTransform(translationX: 0.50, y: 0.60))
        fill(tread, Color.black.opacity(0.35))
        stroke(tread, 0.9)
    }

    private func volumeGlyph() {
        ring(0.50, 0.49, 0.155, 1.0)
        line([P(0.50, 0.49), P(0.60, 0.375)], 0.85)
        dot(0.50, 0.49, 0.035, 0.9)
    }

    private func filterGlyph() {
        var p = Path()
        p.move(to: P(0.27, 0.395))
        p.addLine(to: P(0.46, 0.395))
        p.addCurve(to: P(0.73, 0.615), control1: P(0.57, 0.395), control2: P(0.61, 0.615))
        stroke(p, 1.0)
    }

    private func pitchGlyph() {
        line([P(0.38, 0.60), P(0.38, 0.37)], 0.95)
        line([P(0.31, 0.44), P(0.38, 0.365), P(0.45, 0.44)], 0.95)
        line([P(0.62, 0.38), P(0.62, 0.61)], 0.95)
        line([P(0.55, 0.54), P(0.62, 0.615), P(0.69, 0.54)], 0.95)
    }

    private func pedalGlyph() {
        line([P(0.33, 0.445), P(0.67, 0.445)], 0.8, 0.55)
        line([P(0.33, 0.525), P(0.67, 0.525)], 0.8, 0.55)
    }

    // MARK: - Units with their own shape

    private func ampGlyph() {
        // Amp head.
        let head = roundedBox(0.10, 0.12, 0.80, 0.34, 0.07)
        fill(head, bodyBase)
        fill(head, Color.black.opacity(0.10))
        stroke(head, 0.6, 1, Color.black.opacity(0.5))
        for (x, a) in [(CGFloat(0.26), CGFloat(-0.6)), (0.42, 0.2), (0.58, 0.6)] {
            dot(x, 0.25, 0.052, 0.9, Color(hex: 0x16181C))
            ring(x, 0.25, 0.052, 0.4, 0.6)
            var tick = Path()
            tick.move(to: P(x, 0.25))
            tick.addLine(to: P(x + sin(a) * 0.04, 0.25 - cos(a) * 0.04))
            stroke(tick, 0.5, 0.95)
        }
        // Power lamp and input jack.
        dot(0.78, 0.22, 0.03, 1, off ? Color.white.opacity(0.3) : Color.white)
        ring(0.78, 0.34, 0.032, 0.6, 0.8)
        // Speaker cabinet.
        let cab = roundedBox(0.20, 0.52, 0.60, 0.39, 0.07)
        fill(cab, bodyBase.opacity(0.96))
        fill(cab, Color.black.opacity(0.22))
        stroke(cab, 0.6, 1, Color.black.opacity(0.5))
        for x in [CGFloat(0.385), 0.615] {
            ring(x, 0.715, 0.115, 0.85)
            dot(x, 0.715, 0.035, 0.9)
        }
    }

    private func cabGlyph() {
        let cab = roundedBox(0.17, 0.08, 0.66, 0.84, 0.08)
        fill(cab, bodyBase)
        fill(cab, Color.black.opacity(0.16))
        stroke(cab, 0.6, 1, Color.black.opacity(0.5))
        for (x, y) in [(CGFloat(0.36), CGFloat(0.31)), (0.64, 0.31), (0.36, 0.69), (0.64, 0.69)] {
            ring(x, y, 0.125, 0.9)
            ring(x, y, 0.075, 0.7, 0.7)
            dot(x, y, 0.032, 0.95)
        }
    }

    private func irGlyph() {
        let cab = roundedBox(0.17, 0.08, 0.66, 0.84, 0.08)
        fill(cab, bodyBase)
        fill(cab, Color.black.opacity(0.16))
        stroke(cab, 0.6, 1, Color.black.opacity(0.5))
        ring(0.50, 0.50, 0.27, 0.95)
        stroke(wave(y: 0.50, amp: 0.085, x0: 0.32, x1: 0.68, cycles: 1, up: true), 0.8)
    }

    private func eqGlyph() {
        let faders: [(CGFloat, CGFloat)] = [(0.31, 0.40), (0.50, 0.60), (0.69, 0.44)]
        for (x, y) in faders {
            line([P(x, 0.335), P(x, 0.645)], 0.65, 0.55)
            dot(x, y, 0.058, 1)
        }
    }

    private func namGlyph() {
        let chip = roundedBox(0.28, 0.36, 0.44, 0.27, 0.05)
        fill(chip, bodyBase)
        stroke(chip, 0.6, 1, Color.black.opacity(0.55))
        for y in [CGFloat(0.39), 0.495, 0.60] {
            line([P(0.22, y), P(0.28, y)], 0.7)
            line([P(0.72, y), P(0.78, y)], 0.7)
            line([P(0.41, 0.325), P(0.41, 0.36)], 0.7)
            line([P(0.59, 0.325), P(0.59, 0.36)], 0.7)
            line([P(0.41, 0.63), P(0.41, 0.665)], 0.7)
            line([P(0.59, 0.63), P(0.59, 0.665)], 0.7)
        }
        stroke(wave(y: 0.495, amp: 0.05, x0: 0.35, x1: 0.65, cycles: 1, up: true), 0.75)
    }

    private func loopGlyph() {
        // Two arrows in a circle.
        var top = Path()
        top.addArc(center: P(0.50, 0.49), radius: 0.165, startAngle: .degrees(200), endAngle: .degrees(335), clockwise: false)
        stroke(top, 0.95)
        line([P(0.645, 0.405), P(0.665, 0.49), P(0.585, 0.505)], 0.9)
        var bottom = Path()
        bottom.addArc(center: P(0.50, 0.49), radius: 0.165, startAngle: .degrees(20), endAngle: .degrees(155), clockwise: false)
        stroke(bottom, 0.95)
        line([P(0.355, 0.575), P(0.335, 0.49), P(0.415, 0.475)], 0.9)
    }

    private func splitGlyph() {
        var p = Path()
        p.move(to: P(0.27, 0.49))
        p.addLine(to: P(0.40, 0.49))
        p.addCurve(to: P(0.56, 0.385), control1: P(0.47, 0.49), control2: P(0.47, 0.385))
        p.addLine(to: P(0.73, 0.385))
        stroke(p, 0.95)
        var q = Path()
        q.move(to: P(0.40, 0.49))
        q.addCurve(to: P(0.56, 0.595), control1: P(0.47, 0.49), control2: P(0.47, 0.595))
        q.addLine(to: P(0.73, 0.595))
        stroke(q, 0.95)
    }

    private func tapGlyph() {
        // A foot coming down, with tap marks.
        dot(0.44, 0.60, 0.068, 1)
        let arcs: [(CGFloat, CGFloat)] = [(0.17, 0.95), (0.26, 0.6)]
        for (r, a) in arcs {
            var p = Path()
            p.addArc(center: P(0.44, 0.60), radius: r, startAngle: .degrees(-72), endAngle: .degrees(-8), clockwise: false)
            stroke(p, 0.9, a)
        }
        line([P(0.28, 0.615), P(0.60, 0.615)], 0.8, 0.7)
    }

    private func tunerGlyph() {
        line([P(0.395, 0.355), P(0.395, 0.47)], 1.0)
        line([P(0.605, 0.355), P(0.605, 0.47)], 1.0)
        var p = Path()
        p.move(to: P(0.395, 0.47))
        p.addCurve(to: P(0.50, 0.575), control1: P(0.395, 0.54), control2: P(0.44, 0.575))
        p.addCurve(to: P(0.605, 0.47), control1: P(0.56, 0.575), control2: P(0.605, 0.54))
        stroke(p, 1.0)
        line([P(0.50, 0.575), P(0.50, 0.625)], 1.0)
    }

    private func sceneGlyph() {
        // Three stacked scenes; the front one is lit.
        stroke(roundedBox(0.40, 0.355, 0.26, 0.20, 0.045), 0.85, 0.45)
        stroke(roundedBox(0.35, 0.41, 0.26, 0.20, 0.045), 0.85, 0.70)
        stroke(roundedBox(0.30, 0.465, 0.26, 0.20, 0.045), 0.95, 1)
        dot(0.43, 0.565, 0.03, 0.95)
    }

    private func patchGlyph() {
        // Three patches in a bank: a 2 + 1 grid.
        stroke(roundedBox(0.30, 0.36, 0.17, 0.16, 0.035), 0.85, 0.95)
        stroke(roundedBox(0.53, 0.36, 0.17, 0.16, 0.035), 0.85, 0.95)
        stroke(roundedBox(0.30, 0.57, 0.17, 0.16, 0.035), 0.85, 0.45)
        line([P(0.56, 0.60), P(0.70, 0.60)], 0.8, 0.8)
        line([P(0.56, 0.68), P(0.70, 0.68)], 0.8, 0.55)
    }

    private func bypassGlyph() {
        var arc = Path()
        arc.addArc(center: P(0.50, 0.50), radius: 0.135, startAngle: .degrees(-58), endAngle: .degrees(238), clockwise: false)
        stroke(arc, 1.0)
        line([P(0.50, 0.355), P(0.50, 0.49)], 1.0)
    }
}

// MARK: - Stomp screen block icons

/// White pictogram of one FX module, drawn like the icons on the Stomp's own
/// FX Chain View screen (Ampero II Stomp manual, "Stomp Mode (FX Chain View)"):
/// DYN = stacked waves, WAH = wah pedal, DRV = clipped wave, AMP = amp head,
/// CAB = speaker, VOL = rising ramp, DLY = echoing circles, RVB = room with
/// sound waves. The others follow the same lineup style.
struct FxModuleIcon: View {
    let kind: PedalKind
    var size: CGFloat = 32
    /// true = the slot is off: dim white, like the grey blocks on the Stomp screen.
    var dim: Bool = false

    var body: some View {
        Canvas { context, canvasSize in
            let side = min(canvasSize.width, canvasSize.height)
            guard side > 0 else { return }
            let pen = FxGlyphPen(ctx: context, side: side, ink: Color.white.opacity(dim ? 0.45 : 0.96))
            pen.draw(kind)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// One block of the Stomp-screen FX chain: dark tile, coloured outline, module
/// name in the top-left corner and the white module icon in the middle.
/// On = outline in the module colour and a bright icon; off = grey outline and
/// a dim icon; empty = grey tile with "+".
struct FxChainTile: View {
    let module: String          // short module name, for example "DYN"
    let kind: PedalKind
    let color: Color
    let on: Bool
    let empty: Bool
    var tile: CGFloat = 62

    private var border: Color {
        if empty { return Color(hex: 0x6B727D) }
        return on ? color : Color(hex: 0x6F7682)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: tile * 0.15, style: .continuous)
                .fill(Color(hex: 0x0B0F16).opacity(0.92))
            if empty {
                Image(systemName: "plus")
                    .font(.system(size: tile * 0.32, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.38))
            } else {
                FxModuleIcon(kind: kind, size: tile * 0.56, dim: !on)
                    .offset(y: tile * 0.07)
                VStack {
                    HStack {
                        Text(module.isEmpty ? "FX" : module)
                            .font(.system(size: max(7, tile * 0.155), weight: .heavy, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(on ? 0.96 : 0.5))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Spacer(minLength: 0)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, tile * 0.10)
                .padding(.top, tile * 0.055)
                .padding(.trailing, 3)
            }
        }
        .frame(width: tile, height: tile)
        .overlay(
            RoundedRectangle(cornerRadius: tile * 0.15, style: .continuous)
                .stroke(border.opacity(empty ? 0.55 : 1), lineWidth: max(1.5, tile * 0.03))
        )
        .help(empty ? "Empty slot · tap to add an effect module" : "\(module) · \(kind.title) · \(on ? "ON" : "OFF")")
    }
}

/// Drawing helper for the white block icons, in a 0...1 square.
private struct FxGlyphPen {
    let ctx: GraphicsContext
    let side: CGFloat
    let ink: Color

    private var lw: CGFloat { max(1.1, side * 0.085) }
    private func scaled(_ path: Path) -> Path {
        path.applying(CGAffineTransform(scaleX: side, y: side))
    }
    private func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func stroke(_ path: Path, _ width: CGFloat = 1, _ alpha: CGFloat = 1) {
        ctx.stroke(scaled(path), with: .color(ink.opacity(alpha)),
                   style: StrokeStyle(lineWidth: lw * width, lineCap: .round, lineJoin: .round))
    }
    private func fill(_ path: Path, _ alpha: CGFloat = 1) {
        ctx.fill(scaled(path), with: .color(ink.opacity(alpha)))
    }
    private func line(_ points: [CGPoint], _ width: CGFloat = 1, _ alpha: CGFloat = 1) {
        guard let first = points.first else { return }
        var p = Path()
        p.move(to: first)
        for pt in points.dropFirst() { p.addLine(to: pt) }
        stroke(p, width, alpha)
    }
    private func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ alpha: CGFloat = 1) {
        fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), alpha)
    }
    private func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ width: CGFloat = 1, _ alpha: CGFloat = 1) {
        stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), width, alpha)
    }

    /// Smooth wave with any number of periods.
    private func wave(y: CGFloat, amp: CGFloat, x0: CGFloat, x1: CGFloat, periods: CGFloat, up: Bool = true) -> Path {
        var p = Path()
        let half = (x1 - x0) / (periods * 2)
        var x = x0
        p.move(to: P(x, y))
        var i = 0
        while x < x1 - half * 0.5 {
            let goUp = (i % 2 == 0) == up
            let cy = y + (goUp ? -amp : amp) * 1.33
            p.addCurve(to: P(x + half, y),
                       control1: P(x + half * 0.36, cy),
                       control2: P(x + half * 0.64, cy))
            x += half
            i += 1
        }
        return p
    }

    func draw(_ kind: PedalKind) {
        switch kind {
        case .gate, .compressor: waves()
        case .boost: ramp(arrow: true)
        case .overdrive: overdrive()
        case .distortion: distortion()
        case .fuzz: fuzz()
        case .chorus: chorus()
        case .flanger: flanger()
        case .phaser: phaser()
        case .tremolo: tremolo()
        case .vibrato: vibrato()
        case .delay: delay()
        case .reverb: reverb()
        case .wah: wah()
        case .volume: ramp(arrow: false)
        case .filter: filter()
        case .pitch: pitch()
        case .amp: amp()
        case .cab: cab()
        case .ir: ir()
        case .eq: eq()
        case .nam: nam()
        case .loop: loop()
        case .split: split()
        case .tapTempo: tap()
        case .tuner: tuner()
        case .scene: scene()
        case .patch: patch()
        case .bypass: bypass()
        case .pedal: stroke(wave(y: 0.5, amp: 0.17, x0: 0.10, x1: 0.90, periods: 1.5), 1.0)
        }
    }

    // DYN: three stacked waves, like the DYN block on the Stomp screen.
    private func waves() {
        for y in [CGFloat(0.30), 0.50, 0.70] {
            stroke(wave(y: y, amp: 0.075, x0: 0.12, x1: 0.88, periods: 1.5), 1.0)
        }
    }

    // DRV (overdrive): clipped wave with flat shoulders.
    private func overdrive() {
        var p = Path()
        p.move(to: P(0.10, 0.44))
        p.addLine(to: P(0.30, 0.44))
        p.addCurve(to: P(0.42, 0.64), control1: P(0.36, 0.44), control2: P(0.36, 0.64))
        p.addCurve(to: P(0.56, 0.36), control1: P(0.48, 0.64), control2: P(0.48, 0.36))
        p.addCurve(to: P(0.68, 0.58), control1: P(0.62, 0.36), control2: P(0.62, 0.58))
        p.addLine(to: P(0.90, 0.58))
        stroke(p, 1.0)
    }

    private func distortion() {
        line([P(0.10, 0.52), P(0.24, 0.52), P(0.24, 0.32), P(0.42, 0.32), P(0.42, 0.68),
              P(0.58, 0.68), P(0.58, 0.36), P(0.76, 0.36), P(0.76, 0.64), P(0.90, 0.64)], 1.0)
    }

    private func fuzz() {
        let ys: [CGFloat] = [0.52, 0.34, 0.66, 0.32, 0.68, 0.34, 0.66, 0.36, 0.62, 0.48]
        var pts: [CGPoint] = []
        for (i, y) in ys.enumerated() {
            pts.append(P(0.12 + CGFloat(i) * (0.76 / CGFloat(ys.count - 1)), y))
        }
        line(pts, 0.95)
    }

    private func chorus() {
        stroke(wave(y: 0.38, amp: 0.14, x0: 0.12, x1: 0.88, periods: 1.5), 0.95)
        stroke(wave(y: 0.62, amp: 0.14, x0: 0.12, x1: 0.88, periods: 1.5), 0.95, 0.6)
    }

    private func flanger() {
        stroke(wave(y: 0.62, amp: 0.14, x0: 0.12, x1: 0.82, periods: 1.5), 0.95)
        line([P(0.28, 0.66), P(0.84, 0.28)], 0.9, 0.85)
        line([P(0.68, 0.28), P(0.85, 0.27), P(0.83, 0.44)], 0.9, 0.85)
    }

    private func phaser() {
        stroke(wave(y: 0.50, amp: 0.22, x0: 0.12, x1: 0.88, periods: 1.0), 0.95)
        stroke(wave(y: 0.50, amp: 0.22, x0: 0.12, x1: 0.88, periods: 1.0, up: false), 0.95, 0.58)
    }

    private func tremolo() {
        let bars: [(CGFloat, CGFloat)] = [(0.25, 0.42), (0.42, 0.14), (0.58, 0.42), (0.75, 0.14)]
        for (x, h) in bars {
            fill(Path(roundedRect: CGRect(x: x - 0.045, y: 0.50 - h / 2, width: 0.09, height: h), cornerRadius: 0.04))
        }
    }

    private func vibrato() {
        stroke(wave(y: 0.60, amp: 0.12, x0: 0.12, x1: 0.88, periods: 2.0), 0.9)
        line([P(0.42, 0.26), P(0.32, 0.33), P(0.42, 0.40)], 0.85, 0.9)
        line([P(0.58, 0.26), P(0.68, 0.33), P(0.58, 0.40)], 0.85, 0.9)
    }

    // DLY: two overlapping circles with dots, like the DLY block on the Stomp screen.
    private func delay() {
        ring(0.40, 0.53, 0.22, 1.0)
        ring(0.60, 0.53, 0.22, 1.0)
        dot(0.40, 0.53, 0.075)
        dot(0.60, 0.53, 0.045, 0.85)
        dot(0.40, 0.53, 0.115, 0.0)
        stroke(wave(y: 0.53, amp: 0.07, x0: 0.28, x1: 0.52, periods: 1.0), 0.8, 0.9)
    }

    // RVB: a small room with sound waves, like the RVB block on the Stomp screen.
    private func reverb() {
        let room = Path(roundedRect: CGRect(x: 0.22, y: 0.30, width: 0.56, height: 0.44), cornerRadius: 0.05)
        stroke(room, 0.95)
        dot(0.40, 0.52, 0.05)
        for (r, a) in [(CGFloat(0.10), CGFloat(0.95)), (0.18, 0.65)] {
            var p = Path()
            p.addArc(center: P(0.40, 0.52), radius: r, startAngle: .degrees(-48), endAngle: .degrees(48), clockwise: false)
            stroke(p, 0.85, a)
        }
    }

    // WAH: wah pedal seen from the front, like the WAH block on the Stomp screen.
    private func wah() {
        var p = Path()
        p.move(to: P(0.30, 0.20))
        p.addLine(to: P(0.70, 0.20))
        p.addLine(to: P(0.62, 0.76))
        p.addLine(to: P(0.38, 0.76))
        p.closeSubpath()
        stroke(p, 1.0)
        for x in [CGFloat(0.40), 0.50, 0.60] {
            let topX = 0.50 + (x - 0.50) * 1.0
            let botX = 0.50 + (x - 0.50) * 0.72
            line([P(topX, 0.32), P(botX, 0.68)], 0.8, 0.85)
        }
        line([P(0.26, 0.86), P(0.74, 0.86)], 1.0)
    }

    // VOL: rising ramp with steps, like the VOL block on the Stomp screen.
    private func ramp(arrow: Bool) {
        line([P(0.12, 0.74), P(0.88, 0.74)], 1.0)
        line([P(0.16, 0.70), P(0.72, 0.34)], 1.0)
        for (i, x) in [CGFloat(0.28), 0.42, 0.56, 0.70].enumerated() {
            let topY: CGFloat = 0.70 - CGFloat(i) * 0.12 - 0.045
            line([P(x, topY), P(x, 0.72)], 0.8, 0.85)
        }
        if arrow {
            line([P(0.70, 0.24), P(0.790, 0.230), P(0.80, 0.325)], 0.95)
        }
    }

    private func filter() {
        var p = Path()
        p.move(to: P(0.10, 0.38))
        p.addLine(to: P(0.44, 0.38))
        p.addCurve(to: P(0.90, 0.68), control1: P(0.62, 0.38), control2: P(0.68, 0.68))
        stroke(p, 1.0)
        line([P(0.10, 0.70), P(0.26, 0.70)], 0.8, 0.6)
    }

    private func pitch() {
        line([P(0.36, 0.80), P(0.36, 0.20)], 0.95)
        line([P(0.22, 0.36), P(0.36, 0.20), P(0.50, 0.36)], 0.95)
        line([P(0.64, 0.20), P(0.64, 0.80)], 0.95)
        line([P(0.50, 0.64), P(0.64, 0.80), P(0.78, 0.64)], 0.95)
    }

    // AMP: amp head with a window and knobs, like the AMP block on the Stomp screen.
    private func amp() {
        let head = Path(roundedRect: CGRect(x: 0.08, y: 0.28, width: 0.84, height: 0.46), cornerRadius: 0.07)
        stroke(head, 1.0)
        stroke(Path(roundedRect: CGRect(x: 0.15, y: 0.37, width: 0.34, height: 0.16), cornerRadius: 0.03), 0.8, 0.9)
        for x in [CGFloat(0.60), 0.71, 0.82] {
            ring(x, 0.40, 0.042, 0.8)
        }
        line([P(0.16, 0.66), P(0.84, 0.66)], 0.8, 0.7)
        line([P(0.14, 0.80), P(0.14, 0.74)], 0.9, 0.8)
        line([P(0.86, 0.80), P(0.86, 0.74)], 0.9, 0.8)
    }

    // CAB: speaker cabinet, like the CAB block on the Stomp screen.
    private func cab() {
        stroke(Path(roundedRect: CGRect(x: 0.16, y: 0.18, width: 0.68, height: 0.64), cornerRadius: 0.10), 1.0)
        line([P(0.34, 0.18), P(0.66, 0.18)], 1.0, 0.8)
        ring(0.50, 0.52, 0.21, 0.95)
        ring(0.50, 0.52, 0.085, 0.85)
        dot(0.50, 0.52, 0.04)
    }

    private func ir() {
        ring(0.34, 0.52, 0.13, 0.95)
        dot(0.34, 0.52, 0.04)
        for (r, a) in [(CGFloat(0.22), CGFloat(0.9)), (0.33, 0.6)] {
            var p = Path()
            p.addArc(center: P(0.34, 0.52), radius: r, startAngle: .degrees(-46), endAngle: .degrees(46), clockwise: false)
            stroke(p, 0.85, a)
        }
    }

    private func eq() {
        let faders: [(CGFloat, CGFloat)] = [(0.28, 0.40), (0.50, 0.66), (0.72, 0.46)]
        for (x, y) in faders {
            line([P(x, 0.20), P(x, 0.80)], 0.7, 0.7)
            fill(Path(roundedRect: CGRect(x: x - 0.07, y: y - 0.05, width: 0.14, height: 0.10), cornerRadius: 0.025))
        }
    }

    private func nam() {
        stroke(Path(roundedRect: CGRect(x: 0.28, y: 0.30, width: 0.44, height: 0.40), cornerRadius: 0.05), 0.95)
        for y in [CGFloat(0.36), 0.50, 0.64] {
            line([P(0.14, y), P(0.28, y)], 0.75)
            line([P(0.72, y), P(0.86, y)], 0.75)
        }
        stroke(wave(y: 0.50, amp: 0.08, x0: 0.34, x1: 0.66, periods: 1.0), 0.8)
    }

    private func loop() {
        var top = Path()
        top.addArc(center: P(0.50, 0.50), radius: 0.26, startAngle: .degrees(200), endAngle: .degrees(335), clockwise: false)
        stroke(top, 0.95)
        line([P(0.74, 0.38), P(0.77, 0.50), P(0.64, 0.52)], 0.9)
        var bottom = Path()
        bottom.addArc(center: P(0.50, 0.50), radius: 0.26, startAngle: .degrees(20), endAngle: .degrees(155), clockwise: false)
        stroke(bottom, 0.95)
        line([P(0.26, 0.62), P(0.23, 0.50), P(0.36, 0.48)], 0.9)
    }

    private func split() {
        var p = Path()
        p.move(to: P(0.10, 0.50))
        p.addLine(to: P(0.34, 0.50))
        p.addCurve(to: P(0.58, 0.28), control1: P(0.46, 0.50), control2: P(0.46, 0.28))
        p.addLine(to: P(0.90, 0.28))
        stroke(p, 0.95)
        var q = Path()
        q.move(to: P(0.34, 0.50))
        q.addCurve(to: P(0.58, 0.72), control1: P(0.46, 0.50), control2: P(0.46, 0.72))
        q.addLine(to: P(0.90, 0.72))
        stroke(q, 0.95)
    }

    private func tap() {
        dot(0.40, 0.68, 0.11)
        for (r, a) in [(CGFloat(0.26), CGFloat(0.95)), (0.40, 0.6)] {
            var p = Path()
            p.addArc(center: P(0.40, 0.68), radius: r, startAngle: .degrees(-72), endAngle: .degrees(-8), clockwise: false)
            stroke(p, 0.9, a)
        }
        line([P(0.22, 0.86), P(0.80, 0.86)], 0.8, 0.7)
    }

    private func tuner() {
        line([P(0.34, 0.20), P(0.34, 0.46)], 1.0)
        line([P(0.66, 0.20), P(0.66, 0.46)], 1.0)
        var p = Path()
        p.move(to: P(0.34, 0.46))
        p.addCurve(to: P(0.50, 0.62), control1: P(0.34, 0.56), control2: P(0.42, 0.62))
        p.addCurve(to: P(0.66, 0.46), control1: P(0.58, 0.62), control2: P(0.66, 0.56))
        stroke(p, 1.0)
        line([P(0.50, 0.62), P(0.50, 0.82)], 1.0)
    }

    private func scene() {
        stroke(Path(roundedRect: CGRect(x: 0.36, y: 0.20, width: 0.44, height: 0.32), cornerRadius: 0.06), 0.85, 0.45)
        stroke(Path(roundedRect: CGRect(x: 0.28, y: 0.34, width: 0.44, height: 0.32), cornerRadius: 0.06), 0.85, 0.7)
        stroke(Path(roundedRect: CGRect(x: 0.20, y: 0.48, width: 0.44, height: 0.32), cornerRadius: 0.06), 0.95)
    }

    private func patch() {
        stroke(Path(roundedRect: CGRect(x: 0.18, y: 0.24, width: 0.26, height: 0.24), cornerRadius: 0.05), 0.9)
        stroke(Path(roundedRect: CGRect(x: 0.56, y: 0.24, width: 0.26, height: 0.24), cornerRadius: 0.05), 0.9)
        stroke(Path(roundedRect: CGRect(x: 0.18, y: 0.56, width: 0.26, height: 0.24), cornerRadius: 0.05), 0.9, 0.5)
        line([P(0.58, 0.62), P(0.80, 0.62)], 0.85, 0.85)
        line([P(0.58, 0.74), P(0.72, 0.74)], 0.85, 0.6)
    }

    private func bypass() {
        var arc = Path()
        arc.addArc(center: P(0.50, 0.52), radius: 0.25, startAngle: .degrees(-58), endAngle: .degrees(238), clockwise: false)
        stroke(arc, 1.0)
        line([P(0.50, 0.24), P(0.50, 0.50)], 1.0)
    }
}

/// Flat-top hexagon, used for the IN / OUT nodes of the FX chain.
struct HexagonShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let x = rect.minX, y = rect.minY
        var p = Path()
        p.move(to: CGPoint(x: x + w * 0.26, y: y))
        p.addLine(to: CGPoint(x: x + w * 0.74, y: y))
        p.addLine(to: CGPoint(x: x + w, y: y + h * 0.5))
        p.addLine(to: CGPoint(x: x + w * 0.74, y: y + h))
        p.addLine(to: CGPoint(x: x + w * 0.26, y: y + h))
        p.addLine(to: CGPoint(x: x, y: y + h * 0.5))
        p.closeSubpath()
        return p
    }
}

/// Button style for the FX chain tiles: no fill, a light press feedback.
struct ChainTileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}
