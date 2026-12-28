import Foundation

/// LZO1X-1 compressor, a straight port of miniLZO 2.10's lzo1x_1_compress
/// (D_BITS = 14) via tools/lzo1x.py from dtnprt/ampero2-com-re. The output is
/// byte-identical to what the Hotone editor sends to the Ampero II Stomp.
///
/// The Stomp needs a real LZO1X stream for longer payloads: a literal run of
/// more than 238 bytes must be followed by match codes, so the simple
/// "one literal run + end marker" trick only works for short edit commands.
enum Lzo1x {
    static func compress(_ data: [UInt8]) -> [UInt8] {
        let src = data
        let n = src.count
        var op: [UInt8] = []
        var pos = 0
        var left = n
        var t = 0
        while left > 20 {
            let ll = min(left, 49152)
            t = compressBlock(src, base: pos, inLen: ll, op: &op, ti: t)
            pos += ll
            left -= ll
        }
        t += left
        if t > 0 {
            let ii = n - t
            literalHeader(&op, t, first: op.isEmpty)
            op.append(contentsOf: src[ii..<(ii + t)])
        }
        op.append(contentsOf: [0x11, 0x00, 0x00])
        return op
    }

    private static func literalHeader(_ op: inout [UInt8], _ count: Int, first: Bool) {
        if first && count <= 238 {
            op.append(UInt8(17 + count))
        } else if count <= 3 {
            op[op.count - 2] |= UInt8(count)
        } else if count <= 18 {
            op.append(UInt8(count - 3))
        } else {
            var tt = count - 18
            op.append(0)
            while tt > 255 {
                tt -= 255
                op.append(0)
            }
            op.append(UInt8(tt))
        }
    }

    /// 8 bytes at `a` XOR 8 bytes at `b`, little-endian, bytes past the end count as 0.
    private static func xor8(_ src: [UInt8], _ a: Int, _ b: Int) -> UInt64 {
        var x: UInt64 = 0
        var y: UInt64 = 0
        for i in 0..<8 {
            let s = 8 * i
            if a + i < src.count { x |= UInt64(src[a + i]) << UInt64(s) }
            if b + i < src.count { y |= UInt64(src[b + i]) << UInt64(s) }
        }
        return x ^ y
    }

    private static func u32(_ src: [UInt8], _ at: Int) -> UInt32 {
        UInt32(src[at]) | (UInt32(src[at + 1]) << 8) | (UInt32(src[at + 2]) << 16) | (UInt32(src[at + 3]) << 24)
    }

    /// Compress src[base ..< base+inLen]. Returns the number of trailing
    /// literals that were not written yet.
    private static func compressBlock(_ src: [UInt8], base: Int, inLen: Int, op: inout [UInt8], ti: Int) -> Int {
        let dBits = 14
        let dMask = (1 << dBits) - 1
        let inEnd = base + inLen
        let ipEnd = base + inLen - 20
        var dict = [Int](repeating: 0, count: 1 << dBits)
        var ip = base
        var ii = ip
        if ti < 4 { ip += (4 - ti) }
        var tiVar = ti
        while true {
            // literal
            ip += 1 + ((ip - ii) >> 5)
            // next
            while true {
                if ip >= ipEnd { return inEnd - (ii - tiVar) }
                let dv = u32(src, ip)
                let dindex = Int(((0x1824429d &* dv) & 0xffffffff) >> UInt32(32 - dBits)) & dMask
                let mPos = base + dict[dindex]
                dict[dindex] = ip - base
                if mPos >= ip || u32(src, mPos) != dv { break } // -> literal
                ii -= tiVar
                tiVar = 0
                let t = ip - ii
                if t > 0 {
                    literalHeader(&op, t, first: false)
                    op.append(contentsOf: src[ii..<(ii + t)])
                }
                // 64-bit match extension as in the x64 build.
                var mLen = 4
                var v = xor8(src, ip + mLen, mPos + mLen)
                if v == 0 {
                    while true {
                        mLen += 8
                        v = xor8(src, ip + mLen, mPos + mLen)
                        if ip + mLen >= ipEnd { break }
                        if v != 0 {
                            mLen += v.trailingZeroBitCount >> 3
                            break
                        }
                    }
                } else {
                    mLen += v.trailingZeroBitCount >> 3
                }
                var mOff = ip - mPos
                ip += mLen
                ii = ip
                if mLen <= 8 && mOff <= 0x800 {
                    mOff -= 1
                    op.append(UInt8(((mLen - 1) << 5) | ((mOff & 7) << 2)))
                    op.append(UInt8(mOff >> 3))
                } else if mOff <= 0x4000 {
                    mOff -= 1
                    if mLen <= 33 {
                        op.append(UInt8(32 | (mLen - 2)))
                    } else {
                        mLen -= 33
                        op.append(32)
                        while mLen > 255 {
                            mLen -= 255
                            op.append(0)
                        }
                        op.append(UInt8(mLen))
                    }
                    op.append(UInt8((mOff << 2) & 0xff))
                    op.append(UInt8((mOff >> 6) & 0xff))
                } else {
                    mOff -= 0x4000
                    if mLen <= 9 {
                        op.append(UInt8(16 | ((mOff >> 11) & 8) | (mLen - 2)))
                    } else {
                        mLen -= 9
                        op.append(UInt8(16 | ((mOff >> 11) & 8)))
                        while mLen > 255 {
                            mLen -= 255
                            op.append(0)
                        }
                        op.append(UInt8(mLen))
                    }
                    op.append(UInt8((mOff << 2) & 0xff))
                    op.append(UInt8((mOff >> 6) & 0xff))
                }
            }
        }
    }
}
