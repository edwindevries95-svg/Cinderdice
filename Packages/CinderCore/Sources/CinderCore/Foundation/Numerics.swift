import Foundation

/// Arithmetic without libm (R-3): only +, −, ×, ÷ and comparisons on Double, which IEEE 754 rounds the same on every
/// platform. Used for the fractional exponents of the scaling tables (UT-CFG-04).
public enum Numerics {
    // MARK: Rational powers without libm

    /// `x^e` for x > 0 with `e` taken as the fraction p/q of its thousandths (0,8 = 4/5): x^p by repeated
    /// multiplication, then the q-th root by bisection until the interval stops shrinking.
    public static func rationalPower(_ x: Double, _ exponent: Double) -> Double {
        guard x > 0 else { return 0 }
        var p = Milli.from(exponent), q = Milli.scale
        let g = gcd(abs(p), q)
        p /= g; q /= g
        if p < 0 { return 1 / rationalPower(x, -exponent) }
        let y = power(x, p)
        if q == 1 { return y }
        var lo = min(1.0, y), hi = max(1.0, y)
        while true {
            let mid = (lo + hi) / 2
            if mid <= lo || mid >= hi { break }
            if power(mid, q) < y { lo = mid } else { hi = mid }
        }
        // The closer bound of the last interval.
        return y - power(lo, q) <= power(hi, q) - y ? lo : hi
    }

    static func power(_ x: Double, _ n: Int) -> Double {
        var r = 1.0
        for _ in 0..<n { r *= x }
        return r
    }

    static func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
}
