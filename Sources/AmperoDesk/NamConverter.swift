import Foundation

/// Converts a Neural Amp Modeler model (.nam, JSON) to the compact binary
/// .namb format the Ampero II Stomp loads.
///
/// Port of tools/nam2namb.py from dtnprt/ampero2-com-re, which is itself a port
/// of tools/nam2namb.cpp from TONE3000's nam-binary-loader (MIT, Copyright (c)
/// 2026 TONE3000, https://github.com/tone-3000/nam-binary-loader). A
/// SlimmableContainer model (NAM A2) is reduced to its smallest submodel
/// (slim = 0), the same way the Hotone editor does it.
///
/// Layout (little-endian):
///   header   32 B: u32 'NAMB', u16 version 1, u16 flags 0, u32 file size,
///                  u32 weights offset, u32 weight count, u32 model block size,
///                  u32 CRC32 (whole file without bytes 24..27), u32 0
///   metadata 48 B: model version, flags, f64 sample rate, f64 loudness,
///                  f64 input dBu, f64 output dBu, 12 zero bytes
///   model block:   u8 architecture (0 Linear, 1 ConvNet, 2 LSTM, 3 WaveNet),
///                  u8 0, u16 config size, config
///   padding to 4, then all weights as f32
enum NamConverter {
    struct Failure: LocalizedError {
        let text: String
        var errorDescription: String? { text }
    }

    private static let activations = ["Tanh", "Hardtanh", "Fasttanh", "ReLU", "LeakyReLU", "PReLU",
                                      "Sigmoid", "SiLU", "Hardswish", "LeakyHardtanh", "Softsign"]
    private static let archTable: [String: Int] = ["Linear": 0, "ConvNet": 1, "LSTM": 2, "WaveNet": 3]
    private static let gatingTable: [String: Int] = ["none": 0, "gated": 1, "blended": 2]

    // MARK: - Byte writer

    private struct W {
        var b: [UInt8] = []
        mutating func u8(_ v: Int) { b.append(UInt8(truncatingIfNeeded: v)) }
        mutating func u16(_ v: Int) { let x = UInt16(truncatingIfNeeded: v); b.append(UInt8(x & 0xFF)); b.append(UInt8(x >> 8)) }
        mutating func u32(_ v: UInt32) { for s in stride(from: 0, through: 24, by: 8) { b.append(UInt8((v >> UInt32(s)) & 0xFF)) } }
        mutating func i32(_ v: Int) { u32(UInt32(truncatingIfNeeded: v)) }
        mutating func f32(_ v: Double) { u32(Float(v).bitPattern) }
        mutating func f64(_ v: Double) { let x = v.bitPattern; for s in stride(from: 0, through: 56, by: 8) { b.append(UInt8((x >> UInt64(s)) & 0xFF)) } }
        mutating func zeros(_ n: Int) { b.append(contentsOf: [UInt8](repeating: 0, count: n)) }
    }

    // MARK: - JSON value helpers

    private static func isBoolean(_ n: NSNumber) -> Bool {
        CFGetTypeID(n) == CFBooleanGetTypeID()
    }

    private static func int(_ any: Any?) -> Int? {
        guard let n = any as? NSNumber, !isBoolean(n) else { return nil }
        return n.intValue
    }

    private static func dbl(_ any: Any?) -> Double? {
        guard let n = any as? NSNumber, !isBoolean(n) else { return nil }
        return n.doubleValue
    }

    private static func dict(_ any: Any?) -> [String: Any]? { any as? [String: Any] }
    private static func list(_ any: Any?) -> [Any]? { any as? [Any] }

    // MARK: - Convert

    /// Read a .nam file and return the .namb bytes.
    static func convert(namFile: URL) throws -> [UInt8] {
        let data: Data
        do { data = try Data(contentsOf: namFile) } catch {
            throw Failure(text: "Cannot read \(namFile.lastPathComponent): \(error.localizedDescription)")
        }
        return try convert(namData: data)
    }

    static func convert(namData: Data) throws -> [UInt8] {
        guard let root = (try? JSONSerialization.jsonObject(with: namData)) as? [String: Any] else {
            throw Failure(text: "The .nam file is not valid JSON. Is it really a NAM model?")
        }
        var m = root
        if (m["architecture"] as? String) == "SlimmableContainer" {
            m = try resolveSlimmable(m, slim: 0)
        }
        guard let archName = m["architecture"] as? String, let arch = archTable[archName] else {
            throw Failure(text: "Unsupported NAM architecture: \(m["architecture"] as? String ?? "missing").")
        }
        var w = W()
        w.u32(0x4E414D42)
        w.u16(1)
        w.u16(0)
        w.zeros(24)
        try metadata(&w, m)
        let start = w.b.count
        try modelBlock(&w, m, arch)
        let block = w.b.count - start
        while w.b.count % 4 != 0 { w.u8(0) }
        let woff = w.b.count
        var weights: [Double] = []
        try collectWeights(m, &weights)
        for v in weights { w.f32(v) }
        writeU32(&w.b, 8, UInt32(w.b.count))
        writeU32(&w.b, 12, UInt32(woff))
        writeU32(&w.b, 16, UInt32(weights.count))
        writeU32(&w.b, 20, UInt32(block))
        var forCrc = Array(w.b[0..<24])
        forCrc.append(contentsOf: w.b[28...])
        writeU32(&w.b, 24, crc32(forCrc))
        return w.b
    }

    private static func writeU32(_ b: inout [UInt8], _ offset: Int, _ value: UInt32) {
        for i in 0..<4 { b[offset + i] = UInt8((value >> UInt32(i * 8)) & 0xFF) }
    }

    // MARK: - SlimmableContainer

    private static func resolveSlimmable(_ m: [String: Any], slim: Double) throws -> [String: Any] {
        guard let c = dict(m["config"]), let subs = list(c["submodels"]) else {
            throw Failure(text: "SlimmableContainer has no submodels.")
        }
        var chosen: [String: Any]?
        for raw in subs {
            guard let s = dict(raw), let model = dict(s["model"]) else { continue }
            let maxValue = dbl(s["max_value"]) ?? .infinity
            if slim < maxValue { chosen = model; break }
        }
        if chosen == nil, let last = subs.last as? [String: Any], let model = dict(last["model"]) {
            chosen = model
        }
        guard var sel = chosen else { throw Failure(text: "SlimmableContainer has no usable submodel.") }
        for key in ["version", "metadata", "sample_rate"] where sel[key] == nil {
            if let v = m[key] { sel[key] = v }
        }
        if sel["version"] == nil { sel["version"] = "1.0.0" }
        return sel
    }

    // MARK: - Activation, FiLM, metadata

    private static func activation(_ w: inout W, _ raw: Any?) throws {
        var a: [String: Any]
        if let s = raw as? String { a = ["type": s] }
        else if let d = dict(raw) { a = d }
        else { throw Failure(text: "Missing activation.") }
        var t = (a["type"] as? String) ?? ""
        if t == "Swish" { t = "SiLU" }
        guard let index = activations.firstIndex(of: t) else {
            throw Failure(text: "Unknown activation \(t) in the NAM model.")
        }
        var params: [Double] = []
        if t == "LeakyReLU", let slope = dbl(a["negative_slope"]) {
            params = [slope]
        } else if t == "PReLU" {
            if let slopes = list(a["negative_slopes"]) {
                params = slopes.compactMap { dbl($0) }
            } else if let slope = dbl(a["negative_slope"]) {
                params = [slope]
            }
        } else if t == "LeakyHardtanh" {
            params = [dbl(a["min_val"]) ?? -1.0, dbl(a["max_val"]) ?? 1.0,
                      dbl(a["min_slope"]) ?? 0.01, dbl(a["max_slope"]) ?? 0.01]
        }
        w.u8(index)
        w.u8(params.count)
        for p in params { w.f32(p) }
    }

    private static func film(_ w: inout W, _ layer: [String: Any], _ key: String) {
        guard let f = dict(layer[key]), !f.isEmpty else {
            w.u8(0); w.u8(0); w.u16(1)
            return
        }
        let active = (f["active"] as? Bool) ?? true
        let shift = (f["shift"] as? Bool) ?? true
        let flags = (active ? 1 : 0) | (shift ? 2 : 0)
        w.u8(flags)
        w.u8(0)
        w.u16(int(f["groups"]) ?? 1)
    }

    private static func metadata(_ w: inout W, _ m: [String: Any]) throws {
        let version = (m["version"] as? String) ?? "1.0.0"
        var parts = version.split(separator: ".").map { Int($0) ?? 0 }
        while parts.count < 3 { parts.append(0) }
        w.u8(parts[0]); w.u8(parts[1]); w.u8(parts[2])
        let meta = dict(m["metadata"]) ?? [:]
        var flags = 0
        var vals: [Double] = []
        for (bit, key) in [(1, "loudness"), (2, "input_level_dbu"), (4, "output_level_dbu")] {
            if let v = dbl(meta[key]) {
                flags |= bit
                vals.append(v)
            } else {
                vals.append(0.0)
            }
        }
        w.u8(flags)
        w.f64(dbl(m["sample_rate"]) ?? -1.0)
        for v in vals { w.f64(v) }
        w.zeros(12)
    }

    // MARK: - Weights and model block

    private static func collectWeights(_ m: [String: Any], _ out: inout [Double]) throws {
        if (m["architecture"] as? String) == "WaveNet", let c = dict(m["config"]), c["condition_dsp"] != nil {
            if let cd = dict(c["condition_dsp"]) { try collectWeights(cd, &out) }
        }
        if let weights = list(m["weights"]) {
            for v in weights {
                guard let d = dbl(v) else { throw Failure(text: "A weight in the NAM model is not a number.") }
                out.append(d)
            }
        }
        if out.isEmpty { throw Failure(text: "The NAM model has no weights.") }
    }

    private static func modelBlock(_ w: inout W, _ m: [String: Any], _ arch: Int) throws {
        guard let c = dict(m["config"]) else { throw Failure(text: "The NAM model has no config.") }
        w.u8(arch)
        w.u8(0)
        let sizePos = w.b.count
        w.u16(0)
        let start = w.b.count
        switch arch {
        case 0:
            guard let rf = int(c["receptive_field"]), let bias = c["bias"] as? Bool else {
                throw Failure(text: "Linear model config is incomplete.")
            }
            w.i32(rf)
            w.u8(bias ? 1 : 0)
            w.u8(int(c["in_channels"]) ?? 1)
            w.u8(int(c["out_channels"]) ?? 1)
            w.u8(0)
        case 1:
            guard let channels = int(c["channels"]), let dilations = list(c["dilations"]) else {
                throw Failure(text: "ConvNet model config is incomplete.")
            }
            w.u16(channels)
            w.u8((c["batchnorm"] as? Bool) == true ? 1 : 0)
            w.u8(dilations.count)
            w.u16(int(c["groups"]) ?? 1)
            w.u8(int(c["in_channels"]) ?? 1)
            w.u8(int(c["out_channels"]) ?? 1)
            try activation(&w, c["activation"])
            for d in dilations {
                guard let v = int(d) ?? dbl(d).map({ Int($0) }) else { throw Failure(text: "Bad dilation value.") }
                w.i32(v)
            }
        case 2:
            guard let layers = int(c["num_layers"]), let input = int(c["input_size"]), let hidden = int(c["hidden_size"]) else {
                throw Failure(text: "LSTM model config is incomplete.")
            }
            w.u16(layers)
            w.u16(input)
            w.u16(hidden)
            w.u8(int(c["in_channels"]) ?? 1)
            w.u8(int(c["out_channels"]) ?? 1)
            w.u16(0)
        default:
            try wavenet(&w, m, c)
        }
        let size = w.b.count - start
        if size > 65535 { throw Failure(text: "The model config is too large.") }
        w.b[sizePos] = UInt8(size & 0xFF)
        w.b[sizePos + 1] = UInt8((size >> 8) & 0xFF)
    }

    private static func wavenet(_ w: inout W, _ m: [String: Any], _ c: [String: Any]) throws {
        let head = !(c["head"] is NSNull) && c["head"] != nil
        guard let layers = list(c["layers"]) else { throw Failure(text: "WaveNet config has no layers.") }
        w.u8(int(c["in_channels"]) ?? 1)
        w.u8(head ? 1 : 0)
        w.u8(layers.count)
        let hasCondition = c["condition_dsp"] != nil && !(c["condition_dsp"] is NSNull)
        w.u8(hasCondition ? 1 : 0)
        if hasCondition, let cd = dict(c["condition_dsp"]) {
            var cw: [Double] = []
            try collectWeights(cd, &cw)
            w.u32(UInt32(cw.count))
            try metadata(&w, cd)
            guard let cdArchName = cd["architecture"] as? String, let cdArch = archTable[cdArchName] else {
                throw Failure(text: "condition_dsp has no usable architecture.")
            }
            try modelBlock(&w, cd, cdArch)
        }
        for rawLayer in layers {
            guard let L = dict(rawLayer), let ch = int(L["channels"]), let dil = list(L["dilations"]) else {
                throw Failure(text: "A WaveNet layer is incomplete.")
            }
            let n = dil.count
            var ks: [Int] = []
            if let arr = list(L["kernel_sizes"]) {
                ks = arr.compactMap { int($0) ?? dbl($0).map { Int($0) } }
            } else if let k = int(L["kernel_size"]) {
                ks = [Int](repeating: k, count: n)
            }
            guard ks.count == n else {
                throw Failure(text: "kernel_sizes length does not match dilations length.")
            }
            let hs: Int, hk: Int, hb: Bool
            if let h = dict(L["head"]) {
                guard let o = int(h["out_channels"]), let k = int(h["kernel_size"]) else {
                    throw Failure(text: "A WaveNet layer head is incomplete.")
                }
                hs = o; hk = k; hb = (h["bias"] as? Bool) == true
            } else {
                guard let o = int(L["head_size"]) else { throw Failure(text: "A WaveNet layer has no head_size.") }
                hs = o; hk = 1; hb = (L["head_bias"] as? Bool) == true
            }
            guard let inputSize = int(L["input_size"]), let conditionSize = int(L["condition_size"]) else {
                throw Failure(text: "A WaveNet layer has no sizes.")
            }
            for v in [inputSize, conditionSize, hs, ch, int(L["bottleneck"]) ?? ch, hk] { w.u16(v) }
            w.u8(hb ? 1 : 0)
            w.u8(n)
            w.u16(int(L["groups_input"]) ?? 1)
            w.u16(int(L["groups_input_mixin"]) ?? 1)
            let l1 = dict(L["layer1x1"]) ?? ["active": true, "groups": 1]
            w.u8(((l1["active"] as? Bool) ?? false) ? 1 : 0)
            w.u16(int(l1["groups"]) ?? 1)
            w.u8(0)
            let h1 = dict(L["head1x1"]) ?? ["active": false, "out_channels": ch, "groups": 1]
            w.u8(((h1["active"] as? Bool) ?? false) ? 1 : 0)
            w.u16(int(h1["out_channels"]) ?? ch)
            w.u16(int(h1["groups"]) ?? 1)
            w.u8(0)
            for key in ["conv_pre_film", "conv_post_film", "input_mixin_pre_film", "input_mixin_post_film",
                        "activation_pre_film", "activation_post_film", "layer1x1_post_film", "head1x1_post_film"] {
                film(&w, L, key)
            }
            for d in dil {
                guard let v = int(d) ?? dbl(d).map({ Int($0) }) else { throw Failure(text: "Bad dilation value.") }
                w.i32(v)
            }
            for k in ks { w.u16(k) }
            let acts: [Any]
            if let arr = list(L["activation"]) { acts = arr.count == n ? arr : [Any](repeating: arr.first ?? "Tanh", count: n) }
            else if let a = L["activation"] { acts = [Any](repeating: a, count: n) }
            else { throw Failure(text: "A WaveNet layer has no activation.") }
            for a in acts { try activation(&w, a) }
            var gm: [Int] = []
            if let modes = L["gating_mode"] {
                if let arr = list(modes) {
                    gm = arr.map { gatingValue($0) }
                } else {
                    gm = [Int](repeating: gatingValue(modes), count: n)
                }
                if gm.count != n { gm = [Int](repeating: gm.first ?? 0, count: n) }
            } else if let gated = L["gated"] as? Bool {
                gm = [Int](repeating: gated ? 1 : 0, count: n)
            } else {
                gm = [Int](repeating: 0, count: n)
            }
            for g in gm { w.u8(g) }
            let secondary = L["secondary_activation"]
            for i in 0..<n {
                if gm[i] != 0 {
                    if secondary == nil || secondary is NSNull {
                        w.u8(activations.firstIndex(of: "Sigmoid") ?? 6)
                        w.u8(0)
                    } else if let arr = list(secondary), i < arr.count {
                        try activation(&w, arr[i])
                    } else {
                        try activation(&w, secondary)
                    }
                } else {
                    w.u8(0)
                    w.u8(0)
                }
            }
        }
    }

    private static func gatingValue(_ raw: Any) -> Int {
        if let s = raw as? String { return gatingTable[s] ?? 0 }
        if let i = int(raw) { return i }
        return 0
    }

    // MARK: - CRC32 (zlib)

    private static let crcTable: [UInt32] = {
        var table = [UInt32](repeating: 0, count: 256)
        for i in 0..<256 {
            var c = UInt32(i)
            for _ in 0..<8 { c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1) }
            table[i] = c
        }
        return table
    }()

    static func crc32(_ bytes: [UInt8]) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        for b in bytes { c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFFFFFF
    }
}
