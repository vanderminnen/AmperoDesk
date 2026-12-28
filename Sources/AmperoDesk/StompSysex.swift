import Foundation

struct StompPresetInfo: Equatable {
    let name: String
    /// Effect name per chain position: A1...A6, then B1...B6. nil for an empty slot.
    let slotNames: [String?]
    /// Effect code per chain position (0xFFFFFFFF is stored as nil).
    let slotCodes: [UInt32?]
    /// Module (category) byte per chain position from tag 4 (the Catalog index).
    let slotCategories: [UInt8?]
    /// Parameter display values: scene * 300 + slot * 25 + param.
    let sceneValues: [Double]
    /// Slot on/off per scene: scene * 12 + slot.
    let sceneOn: [Bool]
    /// Stomp-mode footswitch function codes for FS 1...3 (0xFF = off).
    let footswitchClick: [UInt8]
    /// Which chain positions FS 1...3 switch when set to "Ctrl 1" (tag 8).
    let ctrlTargets: [[Bool]]
}

/// Decodes the vendor SysEx that the Ampero II Stomp sends after a patch change.
/// Old protocol: F0 21 25 4D 50 00 00 | xx | 12 <cmd> <sub> <offLo> <offHi> | nibbles | F7
/// The patch stream is nibble encoded (high nibble first), starts with 4 unknown bytes
/// and a little-endian length, then an LZO1X stream. The unpacked preset has the
/// patch name (ASCII, 32 bytes, zero padded) at offset 0x1E.
final class StompPresetReader {
    private var chunk: [UInt8] = []
    private var totalLength = 0
    private var command: UInt8?
    /// The TLV preset bytes of the last patch data that arrived (for backups).
    private(set) var lastRaw: [UInt8] = []

    func reset() {
        chunk = []
        totalLength = 0
        command = nil
    }

    /// Take one complete SysEx frame (with or without F0/F7). Returns the patch info
    /// when the full preset stream has arrived.
    func handle(frame: [UInt8]) -> StompPresetInfo? {
        var bytes = frame
        if bytes.first == 0xF0 { bytes.removeFirst() }
        if bytes.last == 0xF7 { bytes.removeLast() }
        let magic: [UInt8] = [0x21, 0x25, 0x4D, 0x50, 0x00, 0x00]
        guard bytes.count > 12, Array(bytes.prefix(6)) == magic else { return nil }
        guard bytes[7] == 0x12 else { return nil }
        // The full preset record has a non-zero sub byte. The smaller info blocks
        // (settings, drum) use sub 0 and the same frame layout.
        let cmd = bytes[8]
        guard bytes[9] == 0x04 || bytes[9] == 0x03 else { return nil }

        let offset = Int(bytes[10]) | (Int(bytes[11]) << 7)
        let payload = bytes[12...]

        if offset == 0 {
            chunk = []
            totalLength = 0
            command = cmd
        }
        guard command == cmd, offset == chunk.count else {
            return nil
        }

        var index = payload.startIndex
        while index + 1 < payload.endIndex {
            let hi = payload[index]
            let lo = payload[index + 1]
            guard hi <= 0x0F, lo <= 0x0F else { return nil }
            chunk.append((hi << 4) | lo)
            index += 2
        }

        if totalLength == 0, chunk.count >= 8 {
            let length = UInt32(chunk[4]) | (UInt32(chunk[5]) << 8) | (UInt32(chunk[6]) << 16) | (UInt32(chunk[7]) << 24)
            guard length > 0, length < 1_000_000 else {
                chunk = []
                command = nil
                return nil
            }
            totalLength = 8 + Int(length)
        }
        guard totalLength > 0, chunk.count >= totalLength else { return nil }

        let lzo = Array(chunk[8..<totalLength])
        chunk = []
        totalLength = 0
        command = nil

        guard let raw = StompPresetReader.decompressLZO(lzo) else { return nil }
        let preset = raw.count == 5072 ? Array(raw.dropFirst(4)) : raw
        lastRaw = preset
        guard preset.count > 0x1E else { return nil }
        let nameBytes = preset[0x1E..<min(0x1E + 32, preset.count)]
        let text = String(bytes: nameBytes.prefix { $0 != 0 }, encoding: .ascii) ?? ""
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let slots = StompPresetReader.slots(in: preset)
        let scenes = StompPresetReader.scenes(in: preset)
        let switches = StompPresetReader.footswitches(in: preset)
        return StompPresetInfo(name: name, slotNames: slots.names, slotCodes: slots.codes,
                               slotCategories: slots.categories,
                               sceneValues: scenes.values, sceneOn: scenes.on,
                               footswitchClick: switches.click, ctrlTargets: switches.ctrl)
    }

    /// The short 16-byte info frame that the Stomp sends as the answer to
    /// "get current patch and scene information" and after a change on the
    /// pedal. The current patch index (0-based) is a u32 at byte 9.
    /// Decoded: [flag, 00, 00, mode, 08, 00, 00, 00, 0x15, patch u32, 0x11, 00, 00].
    ///
    /// The Stomp sends frames with the same shape and other meanings too. Their
    /// u32 at byte 9 is NOT a patch number:
    /// - [03, 00, 08, 00, 08, ...] (unit mode / display mode change): the value is the mode.
    /// - [05, 00, 0A, 00, 08, ...] (drum machine / looper screen): the value is the screen state.
    /// Only the patch page forms carry the patch: the reply to the info query
    /// [00, 00, 09, 00, 08, ...] and the change notice [01/03, 00, 00, 03, 08, ...].
    static func patchNumber(frame: [UInt8]) -> Int? {
        var bytes = frame
        if bytes.first == 0xF0 { bytes.removeFirst() }
        if bytes.last == 0xF7 { bytes.removeLast() }
        let magic: [UInt8] = [0x21, 0x25, 0x4D, 0x50, 0x00, 0x00]
        guard bytes.count == 44, Array(bytes.prefix(6)) == magic, bytes[7] == 0x12 else { return nil }
        let total = Int(bytes[8]) | (Int(bytes[9]) << 7)
        let offset = Int(bytes[10]) | (Int(bytes[11]) << 7)
        guard total == 16, offset == 0 else { return nil }
        let payload = Array(bytes[12...])
        guard payload.count == 32 else { return nil }
        var decoded: [UInt8] = []
        var index = 0
        while index + 1 < payload.count {
            let hi = payload[index], lo = payload[index + 1]
            guard hi <= 0x0F, lo <= 0x0F else { return nil }
            decoded.append((hi << 4) | lo)
            index += 2
        }
        guard decoded.count == 16, decoded[8] == 0x15, decoded[13] == 0x11 else { return nil }
        let queryReply = decoded[0] == 0x00 && decoded[1] == 0x00 && decoded[2] == 0x09 && decoded[3] == 0x00
        let changeNotice = (decoded[0] == 0x01 || decoded[0] == 0x03) && decoded[1] == 0x00
            && decoded[2] == 0x00 && decoded[3] == 0x03
        guard decoded[4] == 0x08, queryReply || changeNotice else { return nil }
        let number = Int(decoded[9]) | (Int(decoded[10]) << 8) | (Int(decoded[11]) << 16) | (Int(decoded[12]) << 24)
        // The Stomp has 300 patches. Anything else is not a patch number.
        guard (0..<300).contains(number) else { return nil }
        return number
    }

    /// Tag 3 holds the footswitch functions: click[3], hold[3], comb[2].
    /// Tag 8 holds the Ctrl 1 targets: ctrlLED[3], ctrlTargetSlot[3][12].
    private static func footswitches(in preset: [UInt8]) -> (click: [UInt8], ctrl: [[Bool]]) {
        var click: [UInt8] = [0xFF, 0xFF, 0xFF]
        var ctrl: [[Bool]] = Array(repeating: Array(repeating: false, count: 12), count: 3)
        var offset = 0
        while offset + 8 <= preset.count {
            let tag = readU32(preset, offset)
            let length = Int(readU32(preset, offset + 4))
            let start = offset + 8
            guard length >= 0, start + length <= preset.count else { break }
            if tag == 3, length >= 6 {
                for index in 0..<3 { click[index] = preset[start + index] }
            }
            if tag == 8, length >= 39 {
                for fs in 0..<3 {
                    for slot in 0..<12 {
                        ctrl[fs][slot] = preset[start + 3 + fs * 12 + slot] != 0
                    }
                }
            }
            offset = start + length
        }
        return (click, ctrl)
    }

    /// The preset is a TLV chain: u32 tag, u32 length, data. Tag 4 holds the slots:
    /// seq[12], module[12], then twelve u32 effect codes (0xFFFFFFFF = empty).
    private static func slots(in preset: [UInt8]) -> (names: [String?], codes: [UInt32?], categories: [UInt8?]) {
        var names: [String?] = Array(repeating: nil, count: 12)
        var codes: [UInt32?] = Array(repeating: nil, count: 12)
        var categories: [UInt8?] = Array(repeating: nil, count: 12)
        var offset = 0
        while offset + 8 <= preset.count {
            let tag = readU32(preset, offset)
            let length = Int(readU32(preset, offset + 4))
            let start = offset + 8
            guard length >= 0, start + length <= preset.count else { break }
            if tag == 4, length >= 72 {
                for slot in 0..<12 {
                    let module = preset[start + 12 + slot]
                    let code = readU32(preset, start + 24 + slot * 4)
                    if module == 0xFF || code == 0xFFFFFFFF { continue }
                    names[slot] = StompAlgorithms.name(for: code) ?? String(format: "FX %07X", code)
                    codes[slot] = code
                    categories[slot] = module
                }
            }
            offset = start + length
        }
        return (names, codes, categories)
    }

    /// Tag 5 holds three scenes: f32 [3][12][25] display values, then u8 [3][12] slot on/off.
    private static func scenes(in preset: [UInt8]) -> (values: [Double], on: [Bool]) {
        var values = Array(repeating: 0.0, count: 3 * 12 * 25)
        var on = Array(repeating: false, count: 3 * 12)
        var offset = 0
        while offset + 8 <= preset.count {
            let tag = readU32(preset, offset)
            let length = Int(readU32(preset, offset + 4))
            let start = offset + 8
            guard length >= 0, start + length <= preset.count else { break }
            if tag == 5, length >= 3612 {
                for index in 0..<values.count {
                    let bits = readU32(preset, start + index * 4)
                    values[index] = Double(Float(bitPattern: bits))
                }
                for index in 0..<on.count {
                    on[index] = preset[start + 3600 + index] != 0
                }
            }
            offset = start + length
        }
        return (values, on)
    }

    private static func readU32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
        UInt32(bytes[offset]) | (UInt32(bytes[offset + 1]) << 8) | (UInt32(bytes[offset + 2]) << 16) | (UInt32(bytes[offset + 3]) << 24)
    }

    /// LZO1X decompressor (same output as lzo1x_decompress_safe).
    static func decompressLZO(_ src: [UInt8]) -> [UInt8]? {
        guard src.count >= 3 else { return nil }
        var ip = 0
        var dst: [UInt8] = []
        dst.reserveCapacity(max(1024, src.count * 12))

        func next() -> Int? {
            guard ip < src.count else { return nil }
            defer { ip += 1 }
            return Int(src[ip])
        }
        func runLength(_ t: Int, _ base: Int) -> Int? {
            var value = t
            if value == 0 {
                while let b = next() {
                    if b != 0 { return value + base + b }
                    value += 255
                }
                return nil
            }
            return value
        }
        func copyLiterals(_ count: Int) -> Bool {
            guard ip + count <= src.count else { return false }
            dst.append(contentsOf: src[ip..<(ip + count)])
            ip += count
            return true
        }
        func copyMatch(distance: Int, length: Int) -> Bool {
            guard distance > 0, distance <= dst.count else { return false }
            var from = dst.count - distance
            for _ in 0..<length {
                dst.append(dst[from])
                from += 1
            }
            return true
        }

        let top = 0, first = 1, matchMode = 2
        var mode: Int
        var t: Int

        if src[0] > 17 {
            ip = 1
            t = Int(src[0]) - 17
            if !copyLiterals(t) { return nil }
            if t < 4 {
                guard let b = next() else { return nil }
                t = b
                mode = matchMode
            } else {
                mode = first
            }
        } else {
            t = 0
            mode = top
        }

        while true {
            var trail: Int
            if mode == top {
                guard let b = next() else { return nil }
                t = b
                if t >= 16 { mode = matchMode; continue }
                guard let len = runLength(t, 15) else { return nil }
                if !copyLiterals(len + 3) { return nil }
                mode = first
                continue
            }
            if mode == first {
                guard let b = next() else { return nil }
                t = b
                if t >= 16 { mode = matchMode; continue }
                guard let nxt = next() else { return nil }
                if !copyMatch(distance: 0x801 + (t >> 2) + (nxt << 2), length: 3) { return nil }
                trail = t & 3
            } else {
                let distance: Int
                let length: Int
                if t >= 64 {
                    guard let nxt = next() else { return nil }
                    distance = ((t >> 2) & 7) + (nxt << 3) + 1
                    length = (t >> 5) + 1
                    trail = t & 3
                } else if t >= 32 {
                    guard let len = runLength(t & 31, 31) else { return nil }
                    length = len + 2
                    guard let d1 = next(), let d2 = next() else { return nil }
                    let d = d1 | (d2 << 8)
                    distance = (d >> 2) + 1
                    trail = d & 3
                } else if t >= 16 {
                    guard let len = runLength(t & 7, 7) else { return nil }
                    length = len + 2
                    guard let d1 = next(), let d2 = next() else { return nil }
                    let d = d1 | (d2 << 8)
                    let dist = ((t & 8) << 11) + (d >> 2)
                    if dist == 0 { return dst } // end marker 11 00 00
                    distance = dist + 0x4000
                    trail = d & 3
                } else {
                    guard let nxt = next() else { return nil }
                    distance = (t >> 2) + (nxt << 2) + 1
                    length = 2
                    trail = t & 3
                }
                if !copyMatch(distance: distance, length: length) { return nil }
            }
            if trail == 0 {
                mode = top
            } else {
                if !copyLiterals(trail) { return nil }
                guard let b = next() else { return nil }
                t = b
                mode = matchMode
            }
        }
    }
}
