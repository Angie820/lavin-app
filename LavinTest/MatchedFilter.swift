import Accelerate

/// Matched filter: korrelerar inkommande ljud mot det kända svepet via FFT.
/// Varje anrop till `process` utvärderar `hop` nya tidsförskjutningar.
/// Resultatet är förhållandet mellan korrelationstoppen och brusnivån (robust skattad
/// med medianen), i dB. Rent brus ger ca 11–14 dB, en tydlig signal betydligt mer.
final class MatchedFilter {
    let templateLength: Int
    let hop: Int
    let windowLength: Int
    private let n: Int
    private let forward: vDSP_DFT_Setup
    private let inverse: vDSP_DFT_Setup

    private let tRe: UnsafeMutablePointer<Float>
    private let tIm: UnsafeMutablePointer<Float>
    private let xRe: UnsafeMutablePointer<Float>
    private let xIm: UnsafeMutablePointer<Float>
    private let zeros: UnsafeMutablePointer<Float>
    private let oRe: UnsafeMutablePointer<Float>
    private let oIm: UnsafeMutablePointer<Float>
    private let scratch: UnsafeMutablePointer<Float>

    struct Result {
        let snrDB: Float
        let peakLag: Int
        let levelDB: Float
    }

    init?(template: [Float], hop: Int) {
        guard !template.isEmpty, hop > 0 else { return nil }
        templateLength = template.count
        self.hop = hop
        windowLength = templateLength + hop
        var size = 8
        while size < windowLength { size <<= 1 }
        n = size

        guard let f = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(n), .FORWARD),
              let i = vDSP_DFT_zop_CreateSetup(f, vDSP_Length(n), .INVERSE) else { return nil }
        forward = f
        inverse = i

        func alloc() -> UnsafeMutablePointer<Float> {
            let p = UnsafeMutablePointer<Float>.allocate(capacity: size)
            p.initialize(repeating: 0, count: size)
            return p
        }
        tRe = alloc(); tIm = alloc(); xRe = alloc(); xIm = alloc()
        zeros = alloc(); oRe = alloc(); oIm = alloc(); scratch = alloc()

        // Förberäkna svepets spektrum.
        template.withUnsafeBufferPointer { buf in
            xRe.update(from: buf.baseAddress!, count: templateLength)
        }
        vDSP_DFT_Execute(forward, xRe, zeros, tRe, tIm)
    }

    deinit {
        vDSP_DFT_DestroySetup(forward)
        vDSP_DFT_DestroySetup(inverse)
        for p in [tRe, tIm, xRe, xIm, zeros, oRe, oIm, scratch] { p.deallocate() }
    }

    /// `x` måste peka på minst `windowLength` sampel.
    func process(_ x: UnsafePointer<Float>) -> Result {
        xRe.update(from: x, count: windowLength)
        vDSP_vclr(xRe + windowLength, 1, vDSP_Length(n - windowLength))
        vDSP_DFT_Execute(forward, xRe, zeros, oRe, oIm)

        // X * konj(T)
        var a = DSPSplitComplex(realp: tRe, imagp: tIm)
        var b = DSPSplitComplex(realp: oRe, imagp: oIm)
        var c = DSPSplitComplex(realp: xRe, imagp: xIm)
        vDSP_zvmul(&a, 1, &b, 1, &c, 1, vDSP_Length(n), -1)
        vDSP_DFT_Execute(inverse, xRe, xIm, oRe, oIm)

        // Korrelationen för förskjutningarna 0..<hop ligger i oRe.
        vDSP_vabs(oRe, 1, scratch, 1, vDSP_Length(hop))
        var peak: Float = 0
        var peakIndex: vDSP_Length = 0
        vDSP_maxvi(scratch, 1, &peak, &peakIndex, vDSP_Length(hop))
        vDSP_vsort(scratch, vDSP_Length(hop), 1)
        let median = scratch[hop / 2]
        let sigma = max(median * 1.4826, 1e-20)
        let snr = 20 * log10(max(peak, 1e-20) / sigma)

        var rms: Float = 0
        vDSP_rmsqv(x + templateLength, 1, &rms, vDSP_Length(hop))
        let level = 20 * log10(max(rms, 1e-9))

        return Result(snrDB: snr, peakLag: Int(peakIndex), levelDB: level)
    }
}
