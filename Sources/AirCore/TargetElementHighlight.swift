import CoreGraphics
import Foundation

public struct TargetElementHighlight: Sendable, Equatable {
    public let frame: CGRect
    public let role: String
    public let label: String

    public init(frame: CGRect, role: String, label: String) {
        self.frame = frame
        self.role = role
        self.label = label
    }

    public var center: CGPoint {
        CGPoint(x: frame.midX, y: frame.midY)
    }
}
