import Foundation

public struct Vector2: Codable, Hashable, Sendable {
  public static let zero = Vector2(x: 0, y: 0)

  public var x: Double
  public var y: Double

  public init(x: Double, y: Double) {
    self.x = x
    self.y = y
  }

  public var lengthSquared: Double { x * x + y * y }
  public var length: Double { lengthSquared.squareRoot() }

  public func distance(to other: Vector2) -> Double { (self - other).length }
  public func dot(_ other: Vector2) -> Double { x * other.x + y * other.y }

  public func normalized() -> Vector2 {
    guard length > 0 else { return .zero }
    return self / length
  }

  public static func + (lhs: Vector2, rhs: Vector2) -> Vector2 {
    Vector2(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
  }

  public static func - (lhs: Vector2, rhs: Vector2) -> Vector2 {
    Vector2(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
  }

  public static func * (lhs: Vector2, rhs: Double) -> Vector2 {
    Vector2(x: lhs.x * rhs, y: lhs.y * rhs)
  }

  public static func / (lhs: Vector2, rhs: Double) -> Vector2 {
    Vector2(x: lhs.x / rhs, y: lhs.y / rhs)
  }
}

public struct Vector3: Codable, Hashable, Sendable {
  public var x: Double
  public var y: Double
  public var z: Double

  public init(x: Double, y: Double, z: Double) {
    self.x = x
    self.y = y
    self.z = z
  }

  public var ground: Vector2 { Vector2(x: x, y: y) }
}

public func normalizedAngle(_ angle: Double) -> Double {
  let fullTurn = 2 * Double.pi
  let remainder = angle.truncatingRemainder(dividingBy: fullTurn)
  return remainder >= 0 ? remainder : remainder + fullTurn
}

public func angularDifference(from source: Double, to target: Double) -> Double {
  let difference = (target - source + Double.pi).truncatingRemainder(dividingBy: 2 * Double.pi)
  return difference >= 0 ? difference - Double.pi : difference + Double.pi
}
