import Foundation

/// Unit conversions used by combat code (UT-LINT-01 allows no number literals in Combat/ and Effects/).
public enum Units {
    /// Accuracy is stored in percentage points (BALANCING §3.3: +10 = +10 % hit chance).
    public static let percentPoints: Double = 100
}
