import Foundation

/// Both axes use the same four intervals in token coordinates.
package struct UsageChartScale {
    package let tokenUpper: Double
    package let costUpper: Double

    package init(tokens: Int, cost: Double, average: Double? = nil) {
        tokenUpper = Self.upper(Double(tokens), minimumStep: 1)
        costUpper = Self.upper(max(cost, average ?? 0), minimumStep: 0.01)
    }

    private static func upper(_ peak: Double, minimumStep: Double) -> Double {
        let step = max(minimumStep, peak / 4)
        let magnitude = pow(10, floor(log10(step)))
        // Use half steps near a power of ten so a $401 peak doesn't jump to an $800 axis.
        let increment = max(minimumStep, step < 3 * magnitude ? magnitude / 2 : magnitude)
        return ceil(step / increment) * increment * 4
    }

    package func scaledCost(_ cost: Double) -> Double { cost / costUpper * tokenUpper }
    package func cost(at value: Double) -> Double { value / tokenUpper * costUpper }
}
