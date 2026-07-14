import Foundation

public struct FlagState: Codable, Hashable, Sendable, Identifiable {
  public let id: UUID
  public let kind: FlagKind
  public let homePosition: Vector2
  public var position: Vector2
  public var carrierID: UUID?

  public init(id: UUID = UUID(), kind: FlagKind, position: Vector2) {
    self.id = id
    self.kind = kind
    homePosition = position
    self.position = position
    carrierID = nil
  }

  public var isCarried: Bool { carrierID != nil }

  public mutating func reset() {
    position = homePosition
    carrierID = nil
  }
}

public struct Tank: Codable, Hashable, Sendable, Identifiable {
  public static let radius = 2.0
  public static let baseTurnRate = 1.2
  public static let quickTurnMultiplier = 1.5
  public static let movementSpeed = 25.0
  public static let jumpVelocity = 19.0
  public static let normalReload = 3.5

  public let id: UUID
  public var callsign: String
  public var team: Team
  public var position: Vector2
  public var heading: Double
  public var altitude: Double
  public var verticalVelocity: Double
  public var heldFlagID: UUID?
  public var wins: Int
  public var losses: Int
  public var isAlive: Bool
  public var isBot: Bool
  public var reloadRemaining: Double

  public init(
    id: UUID = UUID(), callsign: String, team: Team, position: Vector2, heading: Double = 0,
    isBot: Bool = false
  ) {
    self.id = id
    self.callsign = callsign
    self.team = team
    self.position = position
    self.heading = heading
    altitude = 0
    verticalVelocity = 0
    heldFlagID = nil
    wins = 0
    losses = 0
    isAlive = true
    self.isBot = isBot
    reloadRemaining = 0
  }

  public var direction: Vector2 { Vector2(x: cos(heading), y: sin(heading)) }
}

public struct Projectile: Codable, Hashable, Sendable, Identifiable {
  public let id: UUID
  public let ownerID: UUID
  public let flag: FlagKind?
  public var position: Vector2
  public var velocity: Vector2
  public var age: Double
  public var bounceCount: Int

  public init(ownerID: UUID, flag: FlagKind?, position: Vector2, heading: Double) {
    id = UUID()
    self.ownerID = ownerID
    self.flag = flag
    self.position = position
    let speed = flag == .laser ? 180.0 : flag == .superBullet ? 120.0 : 100.0
    velocity = Vector2(x: cos(heading), y: sin(heading)) * speed
    age = 0
    bounceCount = 0
  }
}

public enum FireResult: Equatable, Sendable {
  case fired
  case reloading
  case unavailable
}

public enum GameCommand: Equatable, Sendable {
  case moveForward
  case moveBackward
  case turnLeft
  case turnRight
  case fire
  case jump
  case dropFlag
  case reset
}

public struct TankInput: Equatable, Sendable {
  public var forward: Bool
  public var backward: Bool
  public var turnLeft: Bool
  public var turnRight: Bool

  public init(forward: Bool = false, backward: Bool = false, turnLeft: Bool = false, turnRight: Bool = false) {
    self.forward = forward
    self.backward = backward
    self.turnLeft = turnLeft
    self.turnRight = turnRight
  }

  public static let idle = TankInput()
}

public struct BZFlagMatch: Sendable {
  public var world: BZWorld
  public var mode: MatchMode
  public let localPlayerID: UUID
  public private(set) var tanks: [UUID: Tank]
  public private(set) var flags: [FlagState]
  public private(set) var projectiles: [Projectile]
  public private(set) var teamScores: [Team: Int]
  public private(set) var elapsed: Double
  public private(set) var lastEvent: String
  public var jumpingEnabled: Bool

  public init(
    world: BZWorld = .classic,
    mode: MatchMode = .captureTheFlag,
    player: Tank? = nil,
    bots: Int = 3,
    flags: [FlagState]? = nil
  ) {
    self.world = world
    self.mode = mode
    let local = player ?? Tank(callsign: "Rogue", team: .red, position: Self.spawnPoint(for: .red, in: world))
    localPlayerID = local.id
    tanks = [local.id: local]
    for index in 0..<max(0, bots) {
      let teams: [Team] = [.green, .blue, .purple]
      let team = teams[index % teams.count]
      let bot = Tank(
        callsign: "Bot \(index + 1)", team: team, position: Self.spawnPoint(for: team, in: world),
        heading: Double.pi, isBot: true
      )
      tanks[bot.id] = bot
    }
    self.flags = flags ?? Self.defaultFlags(for: world, mode: mode)
    projectiles = []
    teamScores = Dictionary(uniqueKeysWithValues: Team.allCases.map { ($0, 0) })
    elapsed = 0
    lastEvent = "Arena ready. Capture an opposing team flag or dominate the field."
    jumpingEnabled = false
  }

  public var localTank: Tank {
    guard let tank = tanks[localPlayerID] else { preconditionFailure("Local tank is missing") }
    return tank
  }

  public var orderedTanks: [Tank] {
    tanks.values.sorted { $0.callsign.localizedStandardCompare($1.callsign) == .orderedAscending }
  }

  public func heldFlag(for tank: Tank) -> FlagState? {
    guard let identifier = tank.heldFlagID else { return nil }
    return flags.first { $0.id == identifier }
  }

  @discardableResult
  public mutating func apply(_ command: GameCommand) -> Bool {
    switch command {
    case .moveForward: return move(localPlayerID, distance: Tank.movementSpeed * 0.12)
    case .moveBackward: return move(localPlayerID, distance: -Tank.movementSpeed * 0.12)
    case .turnLeft: turn(localPlayerID, direction: -1, duration: 0.12); return true
    case .turnRight: turn(localPlayerID, direction: 1, duration: 0.12); return true
    case .fire: return fire(localPlayerID) == .fired
    case .jump: return jump(localPlayerID)
    case .dropFlag: return dropFlag(localPlayerID)
    case .reset: self = BZFlagMatch(world: world, mode: mode); return true
    }
  }

  @discardableResult
  public mutating func move(_ tankID: UUID, distance: Double) -> Bool {
    guard var tank = tanks[tankID], tank.isAlive else { return false }
    let destination = tank.position + tank.direction * distance
    guard world.canOccupy(destination, altitude: tank.altitude) else {
      if tankID == localPlayerID { lastEvent = "Building or arena wall blocks the tank." }
      return false
    }
    tank.position = destination
    tanks[tankID] = tank
    useTeleporterIfNeeded(for: tankID)
    collectFlagIfNeeded(for: tankID)
    captureFlagIfNeeded(for: tankID)
    if tankID == localPlayerID { lastEvent = distance > 0 ? "Driving forward." : "Reversing." }
    return true
  }

  public mutating func turn(_ tankID: UUID, direction: Double, duration: Double = 0.12) {
    guard var tank = tanks[tankID], tank.isAlive else { return }
    let multiplier = heldFlag(for: tank)?.kind == .agility ? Tank.quickTurnMultiplier : 1
    tank.heading = normalizedAngle(tank.heading + direction * Tank.baseTurnRate * multiplier * duration)
    tanks[tankID] = tank
    if tankID == localPlayerID { lastEvent = direction < 0 ? "Turning left." : "Turning right." }
  }

  @discardableResult
  public mutating func jump(_ tankID: UUID) -> Bool {
    guard var tank = tanks[tankID], tank.isAlive, tank.altitude == 0 else { return false }
    let canJump = jumpingEnabled || heldFlag(for: tank)?.kind == .jumping || heldFlag(for: tank)?.kind == .wings
    guard canJump else {
      if tankID == localPlayerID { lastEvent = "Jumping requires the Jumping or Wings flag on this server." }
      return false
    }
    tank.verticalVelocity = Tank.jumpVelocity
    tanks[tankID] = tank
    if tankID == localPlayerID { lastEvent = "Jump initiated at 19 m/s." }
    return true
  }

  public mutating func fire(_ tankID: UUID) -> FireResult {
    guard var tank = tanks[tankID], tank.isAlive else { return .unavailable }
    guard tank.reloadRemaining <= 0 else {
      if tankID == localPlayerID { lastEvent = "Reloading: \(String(format: "%.1f", tank.reloadRemaining)) seconds remaining." }
      return .reloading
    }
    let flag = heldFlag(for: tank)?.kind
    projectiles.append(Projectile(ownerID: tank.id, flag: flag, position: tank.position + tank.direction * (Tank.radius + 0.5), heading: tank.heading))
    tank.reloadRemaining = flag == .rapidFire ? 0.5 : Tank.normalReload
    tanks[tankID] = tank
    if tankID == localPlayerID { lastEvent = "\(flag?.title ?? "Normal") shot fired." }
    return .fired
  }

  @discardableResult
  public mutating func dropFlag(_ tankID: UUID) -> Bool {
    guard var tank = tanks[tankID], let flagID = tank.heldFlagID, let index = flags.firstIndex(where: { $0.id == flagID }) else {
      if tankID == localPlayerID { lastEvent = "No flag to drop." }
      return false
    }
    flags[index].carrierID = nil
    flags[index].position = tank.position
    tank.heldFlagID = nil
    tanks[tankID] = tank
    if tankID == localPlayerID { lastEvent = "Dropped \(flags[index].kind.title)." }
    return true
  }

  public mutating func step(by delta: Double, input: TankInput = .idle) {
    precondition(delta >= 0)
    elapsed += delta
    applyLocalInput(input, by: delta)
    updateTanks(by: delta)
    updateBots(by: delta)
    updateProjectiles(by: delta)
    for identifier in Array(tanks.keys) {
      collectFlagIfNeeded(for: identifier)
      captureFlagIfNeeded(for: identifier)
    }
  }

  public mutating func installRemoteTank(_ tank: Tank) {
    guard tank.id != localPlayerID else { return }
    tanks[tank.id] = tank
  }

  public mutating func removeTank(_ tankID: UUID) {
    guard tankID != localPlayerID else { return }
    tanks.removeValue(forKey: tankID)
  }

  public mutating func applyRemoteTankState(
    id: UUID,
    callsign: String,
    team: Team = .rogue,
    position: Vector2,
    altitude: Double,
    heading: Double,
    isAlive: Bool
  ) {
    guard id != localPlayerID else { return }
    var tank = tanks[id] ?? Tank(id: id, callsign: callsign, team: team, position: position)
    tank.callsign = callsign
    tank.team = team
    tank.position = position
    tank.altitude = max(0, altitude)
    tank.heading = normalizedAngle(heading)
    tank.isAlive = isAlive
    tank.isBot = false
    tanks[id] = tank
  }

  public mutating func configureLocalTank(callsign: String, team: Team, wins: Int, losses: Int) {
    guard var tank = tanks[localPlayerID] else { return }
    tank.callsign = callsign
    tank.team = team
    tank.wins = wins
    tank.losses = losses
    tanks[localPlayerID] = tank
  }

  public mutating func configureRemoteTank(id: UUID, callsign: String, team: Team, wins: Int, losses: Int) {
    guard id != localPlayerID else { return }
    var tank = tanks[id] ?? Tank(id: id, callsign: callsign, team: team, position: .zero)
    tank.callsign = callsign
    tank.team = team
    tank.wins = wins
    tank.losses = losses
    tank.isBot = false
    tanks[id] = tank
  }

  public mutating func removePracticeBots() {
    tanks = tanks.filter { !$0.value.isBot }
  }

  private mutating func applyLocalInput(_ input: TankInput, by delta: Double) {
    guard delta > 0 else { return }
    let throttle = (input.forward ? 1.0 : 0) - (input.backward ? 1.0 : 0)
    let turnDirection = (input.turnRight ? 1.0 : 0) - (input.turnLeft ? 1.0 : 0)
    if turnDirection != 0 {
      turn(localPlayerID, direction: turnDirection, duration: delta)
    }
    if throttle != 0 {
      _ = move(localPlayerID, distance: throttle * Tank.movementSpeed * delta)
    }
  }

  private mutating func updateTanks(by delta: Double) {
    for identifier in Array(tanks.keys) {
      guard var tank = tanks[identifier] else { continue }
      tank.reloadRemaining = max(0, tank.reloadRemaining - delta)
      guard tank.altitude > 0 || tank.verticalVelocity > 0 else {
        tanks[identifier] = tank
        continue
      }
      tank.verticalVelocity -= 9.8 * delta
      tank.altitude += tank.verticalVelocity * delta
      if tank.altitude <= 0 {
        tank.altitude = 0
        tank.verticalVelocity = 0
        if identifier == localPlayerID { lastEvent = "Tank landed." }
      }
      tanks[identifier] = tank
    }
  }

  private mutating func updateBots(by delta: Double) {
    guard let player = tanks[localPlayerID], player.isAlive else { return }
    for identifier in Array(tanks.keys) {
      guard var bot = tanks[identifier], bot.isBot, bot.isAlive else { continue }
      let difference = player.position - bot.position
      let targetHeading = atan2(difference.y, difference.x)
      let turn = max(-1, min(1, angularDifference(from: bot.heading, to: targetHeading) * 3))
      bot.heading = normalizedAngle(bot.heading + turn * Tank.baseTurnRate * delta)
      let destination = bot.position + bot.direction * Tank.movementSpeed * delta * 0.55
      if world.canOccupy(destination, altitude: bot.altitude) { bot.position = destination }
      tanks[identifier] = bot
      if abs(angularDifference(from: bot.heading, to: targetHeading)) < 0.12 && difference.length < 180 {
        _ = fire(identifier)
      }
    }
  }

  private mutating func updateProjectiles(by delta: Double) {
    for index in projectiles.indices.reversed() {
      var projectile = projectiles[index]
      projectile.age += delta
      guard projectile.age <= 3.5 else {
        projectiles.remove(at: index)
        continue
      }
      let segmentCount = max(1, Int(ceil(projectile.velocity.length * delta)))
      let segmentDelta = delta / Double(segmentCount)
      var removeProjectile = false
      for _ in 0..<segmentCount {
        let destination = projectile.position + projectile.velocity * segmentDelta
        guard world.contains(destination) else {
          removeProjectile = true
          break
        }
        if let obstacle = world.collidingObstacle(at: destination, altitude: 0.75) {
          guard projectile.flag == .ricochet, projectile.bounceCount < 2 else {
            removeProjectile = true
            break
          }
          let normal = obstacle.reflectionNormal(at: destination)
          projectile.velocity = projectile.velocity - normal * (2 * projectile.velocity.dot(normal))
          projectile.position = destination
          projectile.bounceCount += 1
          break
        }
        projectile.position = destination
        if let target = tanks.values.first(where: { $0.id != projectile.ownerID && $0.isAlive && $0.position.distance(to: destination) <= Tank.radius }) {
          destroy(target.id, by: projectile.ownerID)
          removeProjectile = true
          break
        }
      }
      if removeProjectile {
        projectiles.remove(at: index)
      } else {
        projectiles[index] = projectile
      }
    }
  }

  private mutating func collectFlagIfNeeded(for tankID: UUID) {
    guard var tank = tanks[tankID], tank.isAlive, tank.altitude == 0, tank.heldFlagID == nil else { return }
    guard let index = flags.firstIndex(where: {
      !$0.isCarried && $0.position.distance(to: tank.position) <= Tank.radius + 1 && $0.kind.team != tank.team
    }) else { return }
    flags[index].carrierID = tankID
    tank.heldFlagID = flags[index].id
    tanks[tankID] = tank
    if tankID == localPlayerID { lastEvent = "Picked up \(flags[index].kind.title) (\(flags[index].kind.abbreviation))." }
  }

  private mutating func captureFlagIfNeeded(for tankID: UUID) {
    guard mode == .captureTheFlag, var tank = tanks[tankID], let flagID = tank.heldFlagID,
      let flagIndex = flags.firstIndex(where: { $0.id == flagID }), let takenTeam = flags[flagIndex].kind.team,
      takenTeam != tank.team, world.base(for: tank.team)?.contains(tank.position) == true
    else { return }
    teamScores[tank.team, default: 0] += 1
    flags[flagIndex].reset()
    tank.heldFlagID = nil
    tanks[tankID] = tank
    lastEvent = "\(tank.team.title) captured the \(takenTeam.title) flag."
  }

  private mutating func useTeleporterIfNeeded(for tankID: UUID) {
    guard var tank = tanks[tankID], let entrance = world.teleporters.first(where: { $0.center.distance(to: tank.position) < 6 }),
      let exit = world.teleporters.first(where: { $0.id == entrance.destinationID })
    else { return }
    tank.position = exit.center + tank.direction * 7
    tanks[tankID] = tank
    if tankID == localPlayerID { lastEvent = "Teleported through the world link." }
  }

  private mutating func destroy(_ targetID: UUID, by ownerID: UUID) {
    guard var target = tanks[targetID], var owner = tanks[ownerID] else { return }
    if let flagID = target.heldFlagID, let flagIndex = flags.firstIndex(where: { $0.id == flagID }) {
      flags[flagIndex].carrierID = nil
      flags[flagIndex].position = target.position
    }
    target.losses += 1
    target.heldFlagID = nil
    target.position = Self.spawnPoint(for: target.team, in: world)
    target.heading = 0
    target.altitude = 0
    target.verticalVelocity = 0
    owner.wins += 1
    tanks[targetID] = target
    tanks[ownerID] = owner
    if ownerID == localPlayerID { lastEvent = "\(target.callsign) destroyed: win recorded." }
    if targetID == localPlayerID { lastEvent = "You were destroyed by \(owner.callsign)." }
  }

  private static func spawnPoint(for team: Team, in world: BZWorld) -> Vector2 {
    world.base(for: team)?.center ?? Vector2(x: -world.size * 0.35, y: 0)
  }

  private static func defaultFlags(for world: BZWorld, mode: MatchMode) -> [FlagState] {
    var flags: [FlagState] = [
      FlagState(kind: .jumping, position: Vector2(x: -120, y: 0)),
      FlagState(kind: .rapidFire, position: Vector2(x: 120, y: 0)),
      FlagState(kind: .ricochet, position: Vector2(x: 0, y: 130)),
      FlagState(kind: .laser, position: Vector2(x: 0, y: -130)),
      FlagState(kind: .agility, position: Vector2(x: 0, y: 90)),
    ]
    if mode == .captureTheFlag {
      for team in [Team.red, .green, .blue, .purple] {
        guard let base = world.base(for: team), let kind = FlagKind.allCases.first(where: { $0.team == team }) else { continue }
        flags.append(FlagState(kind: kind, position: base.center))
      }
    }
    return flags
  }
}
