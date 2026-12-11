import Foundation

public enum CostMode: String, Codable, CaseIterable, Sendable { case auto, calculate, display, hide }
public enum BlockTokenLimit: Hashable, Codable, Sendable { case max, fixed(Int) }
