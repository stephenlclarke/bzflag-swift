import Foundation

public enum Team: String, CaseIterable, Codable, Sendable {
  case rogue
  case red
  case green
  case blue
  case purple
  case rabbit

  public var title: String { rawValue.capitalized }
  public var isCompetitive: Bool { self != .rogue && self != .rabbit }
}

public enum MatchMode: String, CaseIterable, Codable, Sendable {
  case freeForAll
  case captureTheFlag
  case rabbitChase

  public var title: String {
    switch self {
    case .freeForAll: "Free-for-all"
    case .captureTheFlag: "Capture the Flag"
    case .rabbitChase: "Rabbit Chase"
    }
  }
}

public enum FlagKind: String, CaseIterable, Codable, Sendable {
  case redTeam
  case greenTeam
  case blueTeam
  case purpleTeam
  case agility
  case cloaking
  case guidedMissile
  case jumping
  case laser
  case oscillationOverthruster
  case rapidFire
  case ricochet
  case shockWave
  case stealth
  case superBullet
  case wings

  public var title: String {
    switch self {
    case .redTeam: "Red Team Flag"
    case .greenTeam: "Green Team Flag"
    case .blueTeam: "Blue Team Flag"
    case .purpleTeam: "Purple Team Flag"
    case .agility: "Agility"
    case .cloaking: "Cloaking"
    case .guidedMissile: "Guided Missile"
    case .jumping: "Jumping"
    case .laser: "Laser"
    case .oscillationOverthruster: "Oscillation Overthruster"
    case .rapidFire: "Rapid Fire"
    case .ricochet: "Ricochet"
    case .shockWave: "Shock Wave"
    case .stealth: "Stealth"
    case .superBullet: "Super Bullet"
    case .wings: "Wings"
    }
  }

  public var abbreviation: String {
    switch self {
    case .redTeam: "R*"
    case .greenTeam: "G*"
    case .blueTeam: "B*"
    case .purpleTeam: "P*"
    case .agility: "A"
    case .cloaking: "CL"
    case .guidedMissile: "GM"
    case .jumping: "JP"
    case .laser: "L"
    case .oscillationOverthruster: "OO"
    case .rapidFire: "RF"
    case .ricochet: "R"
    case .shockWave: "SW"
    case .stealth: "ST"
    case .superBullet: "SB"
    case .wings: "WG"
    }
  }

  public var team: Team? {
    switch self {
    case .redTeam: .red
    case .greenTeam: .green
    case .blueTeam: .blue
    case .purpleTeam: .purple
    default: nil
    }
  }
}

public enum ObstacleShape: String, Codable, CaseIterable, Sendable {
  case box
  case pyramid
  case wall
}

public struct Obstacle: Codable, Hashable, Sendable, Identifiable {
  public let id: String
  public let center: Vector2
  public let halfSize: Vector2
  public let height: Double
  public let shape: ObstacleShape
  public let rotation: Double

  public init(
    id: String,
    center: Vector2,
    halfSize: Vector2,
    height: Double,
    shape: ObstacleShape = .box,
    rotation: Double = 0
  ) {
    self.id = id
    self.center = center
    self.halfSize = halfSize
    self.height = height
    self.shape = shape
    self.rotation = rotation
  }

  public func contains(_ point: Vector2, radius: Double = 0) -> Bool {
    let local = localCoordinates(for: point)
    return abs(local.x) <= halfSize.x + radius && abs(local.y) <= halfSize.y + radius
  }

  public func reflectionNormal(at point: Vector2) -> Vector2 {
    let local = localCoordinates(for: point)
    let horizontalPenetration = halfSize.x - abs(local.x)
    let verticalPenetration = halfSize.y - abs(local.y)
    let localNormal: Vector2
    if horizontalPenetration <= verticalPenetration {
      localNormal = Vector2(x: local.x < 0 ? -1 : 1, y: 0)
    } else {
      localNormal = Vector2(x: 0, y: local.y < 0 ? -1 : 1)
    }
    let cosine = cos(rotation)
    let sine = sin(rotation)
    return Vector2(
      x: localNormal.x * cosine - localNormal.y * sine,
      y: localNormal.x * sine + localNormal.y * cosine
    )
  }

  private func localCoordinates(for point: Vector2) -> Vector2 {
    let relative = point - center
    let cosine = cos(rotation)
    let sine = sin(rotation)
    return Vector2(
      x: relative.x * cosine + relative.y * sine,
      y: -relative.x * sine + relative.y * cosine
    )
  }
}

public struct TeamBase: Codable, Hashable, Sendable, Identifiable {
  public let team: Team
  public let center: Vector2
  public let halfSize: Vector2

  public init(team: Team, center: Vector2, halfSize: Vector2) {
    self.team = team
    self.center = center
    self.halfSize = halfSize
  }

  public var id: Team { team }

  public func contains(_ point: Vector2) -> Bool {
    abs(point.x - center.x) <= halfSize.x && abs(point.y - center.y) <= halfSize.y
  }
}

public struct Teleporter: Codable, Hashable, Sendable, Identifiable {
  public let id: Int
  public let center: Vector2
  public let destinationID: Int

  public init(id: Int, center: Vector2, destinationID: Int) {
    self.id = id
    self.center = center
    self.destinationID = destinationID
  }
}

public struct BZWorld: Codable, Hashable, Sendable {
  public let size: Double
  public let obstacles: [Obstacle]
  public let bases: [TeamBase]
  public let teleporters: [Teleporter]

  public init(size: Double, obstacles: [Obstacle], bases: [TeamBase] = [], teleporters: [Teleporter] = []) {
    precondition(size > 0)
    self.size = size
    self.obstacles = obstacles
    self.bases = bases
    self.teleporters = teleporters
  }

  public func contains(_ point: Vector2, radius: Double = 0) -> Bool {
    let boundary = size / 2 - radius
    return abs(point.x) <= boundary && abs(point.y) <= boundary
  }

  public func collidingObstacle(at point: Vector2, altitude: Double, radius: Double = 0) -> Obstacle? {
    obstacles.first { obstacle in altitude <= obstacle.height && obstacle.contains(point, radius: radius) }
  }

  public func canOccupy(_ point: Vector2, altitude: Double, radius: Double = Tank.radius) -> Bool {
    contains(point, radius: radius) && collidingObstacle(at: point, altitude: altitude, radius: radius) == nil
  }

  public func rayDistance(from origin: Vector2, in direction: Vector2, limit: Double = 500) -> Double? {
    let heading = direction.normalized()
    guard heading != .zero else { return nil }
    let step = 1.0
    var distance = step
    while distance <= limit {
      let point = origin + heading * distance
      if !contains(point) || collidingObstacle(at: point, altitude: 0.75) != nil { return distance }
      distance += step
    }
    return nil
  }

  public func base(for team: Team) -> TeamBase? { bases.first { $0.team == team } }

  public static let classic = BZWorld(
    size: 800,
    obstacles: [
      Obstacle(id: "center", center: .zero, halfSize: Vector2(x: 45, y: 45), height: 40),
      Obstacle(id: "northwest", center: Vector2(x: -190, y: 175), halfSize: Vector2(x: 35, y: 25), height: 30, shape: .pyramid, rotation: .pi / 8),
      Obstacle(id: "northeast", center: Vector2(x: 190, y: 175), halfSize: Vector2(x: 35, y: 25), height: 30),
      Obstacle(id: "southwest", center: Vector2(x: -190, y: -175), halfSize: Vector2(x: 35, y: 25), height: 30, shape: .pyramid, rotation: -.pi / 8),
      Obstacle(id: "southeast", center: Vector2(x: 190, y: -175), halfSize: Vector2(x: 35, y: 25), height: 30),
      Obstacle(id: "north-lane", center: Vector2(x: 0, y: 220), halfSize: Vector2(x: 80, y: 12), height: 20, shape: .wall),
      Obstacle(id: "south-lane", center: Vector2(x: 0, y: -220), halfSize: Vector2(x: 80, y: 12), height: 20, shape: .wall),
    ],
    bases: [
      TeamBase(team: .red, center: Vector2(x: -325, y: -325), halfSize: Vector2(x: 45, y: 45)),
      TeamBase(team: .green, center: Vector2(x: 325, y: 325), halfSize: Vector2(x: 45, y: 45)),
      TeamBase(team: .blue, center: Vector2(x: -325, y: 325), halfSize: Vector2(x: 45, y: 45)),
      TeamBase(team: .purple, center: Vector2(x: 325, y: -325), halfSize: Vector2(x: 45, y: 45)),
    ],
    teleporters: [
      Teleporter(id: 0, center: Vector2(x: -120, y: 0), destinationID: 1),
      Teleporter(id: 1, center: Vector2(x: 120, y: 0), destinationID: 0),
    ]
  )
}
