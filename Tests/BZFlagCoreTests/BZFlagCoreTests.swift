import Foundation
import Testing

@testable import BZFlagCore

@Test func vectorsAndAnglesUseTheExpectedTankGeometry() {
  let vector = Vector2(x: 3, y: 4)
  #expect(vector.length == 5)
  #expect(vector.normalized() == Vector2(x: 0.6, y: 0.8))
  #expect(normalizedAngle(-Double.pi / 2) == Double.pi * 1.5)
  #expect(abs(angularDifference(from: 0, to: Double.pi / 2) - Double.pi / 2) < 0.001)
}

@Test func worldBlocksBuildingsAndReportsRayHits() {
  let world = BZWorld(size: 100, obstacles: [Obstacle(id: "box", center: .zero, halfSize: Vector2(x: 5, y: 5), height: 10)])
  #expect(!world.canOccupy(.zero, altitude: 0))
  #expect(world.canOccupy(.zero, altitude: 11))
  #expect(world.canOccupy(Vector2(x: 40, y: 40), altitude: 0))
  #expect(world.rayDistance(from: Vector2(x: -30, y: 0), in: Vector2(x: 1, y: 0)) == 25)
}

@Test func rotatedObstaclesPreserveTheirCollisionFootprint() {
  let obstacle = Obstacle(
    id: "rotated-wall",
    center: .zero,
    halfSize: Vector2(x: 4, y: 1),
    height: 10,
    shape: .wall,
    rotation: .pi / 2
  )

  #expect(obstacle.contains(Vector2(x: 0, y: 3)))
  #expect(!obstacle.contains(Vector2(x: 3, y: 0)))
  #expect(obstacle.reflectionNormal(at: Vector2(x: 0, y: 4.2)).y > 0.9)
}

@Test func bzwParserImportsWorldBoxesBasesAndTeleporters() throws {
  let world = try BZWParser.parse("""
  world
    size 200
  end
  box
    position 20 -10 0
    size 10 20 8
  end
  base
    color red
    position -70 -70 0
    size 20 20 0
  end
  teleporter
    position 0 30 0
  end
  """)

  #expect(world.size == 200)
  #expect(world.obstacles == [Obstacle(id: "box-0", center: Vector2(x: 20, y: -10), halfSize: Vector2(x: 5, y: 10), height: 8)])
  #expect(world.base(for: .red)?.center == Vector2(x: -70, y: -70))
  #expect(world.teleporters.first?.destinationID == 1)
}

@Test func bzwParserPreservesObstacleShapeAndRotation() throws {
  let world = try BZWParser.parse("""
  world
    size 200
  end
  pyramid
    position 30 20 0
    size 20 10 12
    rotation 45
  end
  wall
    position -10 25 0
    size 40 2 8
  end
  """)

  #expect(world.obstacles.map(\.shape) == [.pyramid, .wall])
  #expect(abs(world.obstacles[0].rotation - .pi / 4) < 0.001)
  #expect(world.obstacles[1].height == 8)
}

@Test func parserRejectsInvalidWorldDefinitions() {
  #expect(throws: BZWParserError.missingWorldSize) { try BZWParser.parse("world\nend") }
  #expect(throws: BZWParserError.malformed(line: 2, detail: "expected numeric values")) {
    try BZWParser.parse("world\nsize nope\nend")
  }
}

@Test func localTankCannotDriveThroughABuilding() {
  let world = BZWorld(size: 100, obstacles: [Obstacle(id: "box", center: Vector2(x: 10, y: 0), halfSize: Vector2(x: 3, y: 5), height: 4)])
  let player = Tank(callsign: "Player", team: .red, position: .zero)
  var match = BZFlagMatch(world: world, player: player, bots: 0, flags: [])

  let moved = match.move(match.localPlayerID, distance: 10)
  #expect(!moved)
  #expect(match.localTank.position == .zero)
}

@Test func jumpingRequiresPermissionThenClearsLowBuildings() {
  let world = BZWorld(size: 100, obstacles: [Obstacle(id: "box", center: Vector2(x: 10, y: 0), halfSize: Vector2(x: 2, y: 4), height: 4)])
  let player = Tank(callsign: "Player", team: .red, position: .zero)
  var match = BZFlagMatch(world: world, player: player, bots: 0, flags: [])

  let jumpedWithoutPermission = match.jump(match.localPlayerID)
  #expect(!jumpedWithoutPermission)
  match.jumpingEnabled = true
  let jumped = match.jump(match.localPlayerID)
  #expect(jumped)
  match.step(by: 0.5)
  #expect(match.localTank.altitude > 4)
  let movedOverBuilding = match.move(match.localPlayerID, distance: 10)
  #expect(movedOverBuilding)
  match.step(by: 3)
  #expect(match.localTank.altitude == 0)
}

@Test func continuousInputAdvancesAtSimulationRate() {
  let player = Tank(callsign: "Player", team: .red, position: .zero)
  var match = BZFlagMatch(world: BZWorld(size: 200, obstacles: []), player: player, bots: 0, flags: [])

  match.step(by: 1, input: TankInput(forward: true, turnRight: true))

  #expect(abs(match.localTank.position.length - Tank.movementSpeed) < 0.001)
  #expect(abs(match.localTank.heading - Tank.baseTurnRate) < 0.001)
}

@Test func flagsAreCollectedAndDropped() {
  let player = Tank(callsign: "Player", team: .red, position: .zero)
  let flag = FlagState(kind: .ricochet, position: .zero)
  var match = BZFlagMatch(world: BZWorld(size: 100, obstacles: []), player: player, bots: 0, flags: [flag])

  match.step(by: 0)
  #expect(match.heldFlag(for: match.localTank)?.kind == .ricochet)
  let dropped = match.dropFlag(match.localPlayerID)
  #expect(dropped)
  #expect(match.heldFlag(for: match.localTank) == nil)
  #expect(match.flags[0].position == .zero)
}

@Test func rapidFireChangesTheReloadInterval() {
  let player = Tank(callsign: "Player", team: .red, position: .zero)
  let flag = FlagState(kind: .rapidFire, position: .zero)
  var match = BZFlagMatch(world: BZWorld(size: 100, obstacles: []), player: player, bots: 0, flags: [flag])

  match.step(by: 0)
  let firstShot = match.fire(match.localPlayerID)
  let blockedShot = match.fire(match.localPlayerID)
  #expect(firstShot == .fired)
  #expect(blockedShot == .reloading)
  match.step(by: 0.5)
  let secondShot = match.fire(match.localPlayerID)
  #expect(secondShot == .fired)
}

@Test func ricochetShotsBounceAndNormalShotsStop() {
  let world = BZWorld(size: 100, obstacles: [Obstacle(id: "box", center: Vector2(x: 10, y: 0), halfSize: Vector2(x: 1, y: 3), height: 5)])
  let normalPlayer = Tank(callsign: "Normal", team: .red, position: .zero)
  var normal = BZFlagMatch(world: world, player: normalPlayer, bots: 0, flags: [])
  _ = normal.fire(normal.localPlayerID)
  normal.step(by: 0.1)
  #expect(normal.projectiles.isEmpty)

  let ricochetPlayer = Tank(callsign: "Ricochet", team: .red, position: .zero)
  var ricochet = BZFlagMatch(world: world, player: ricochetPlayer, bots: 0, flags: [FlagState(kind: .ricochet, position: .zero)])
  ricochet.step(by: 0)
  _ = ricochet.fire(ricochet.localPlayerID)
  ricochet.step(by: 0.1)
  #expect(ricochet.projectiles.count == 1)
  #expect(ricochet.projectiles[0].velocity.x < 0)
}

@Test func shotsDestroyOpponentsAndRespawnThem() {
  let world = BZWorld(size: 200, obstacles: [])
  let player = Tank(callsign: "Player", team: .red, position: .zero)
  let target = Tank(callsign: "Target", team: .green, position: Vector2(x: 20, y: 0), heading: .pi)
  var match = BZFlagMatch(world: world, player: player, bots: 0, flags: [])
  match.installRemoteTank(target)

  _ = match.fire(match.localPlayerID)
  match.step(by: 0.2)
  #expect(match.localTank.wins == 1)
  #expect(match.tanks[target.id]?.losses == 1)
  #expect(match.tanks[target.id]?.position != Vector2(x: 20, y: 0))
}

@Test func remoteTankStateCreatesAndUpdatesNetworkTank() {
  let player = Tank(callsign: "Local", team: .red, position: .zero)
  let remoteID = UUID()
  var match = BZFlagMatch(world: BZWorld(size: 200, obstacles: []), player: player, bots: 0, flags: [])

  match.applyRemoteTankState(
    id: remoteID,
    callsign: "Remote",
    team: .blue,
    position: Vector2(x: 12, y: -8),
    altitude: 3,
    heading: .pi / 2,
    isAlive: true
  )

  #expect(match.tanks[remoteID]?.callsign == "Remote")
  #expect(match.tanks[remoteID]?.team == .blue)
  #expect(match.tanks[remoteID]?.position == Vector2(x: 12, y: -8))
  #expect(match.tanks[remoteID]?.altitude == 3)
}

@Test func capturedTeamFlagsScoreAtTheHomeBase() {
  let redBase = TeamBase(team: .red, center: .zero, halfSize: Vector2(x: 10, y: 10))
  let greenBase = TeamBase(team: .green, center: Vector2(x: 80, y: 0), halfSize: Vector2(x: 10, y: 10))
  let world = BZWorld(size: 200, obstacles: [], bases: [redBase, greenBase])
  let player = Tank(callsign: "Player", team: .red, position: greenBase.center, heading: .pi)
  var match = BZFlagMatch(world: world, player: player, bots: 0, flags: [FlagState(kind: .greenTeam, position: greenBase.center)])

  match.step(by: 0)
  #expect(match.heldFlag(for: match.localTank)?.kind == .greenTeam)
  let returnedHome = match.move(match.localPlayerID, distance: 80)
  #expect(returnedHome)
  match.step(by: 0)
  #expect(match.teamScores[.red] == 1)
  #expect(match.heldFlag(for: match.localTank) == nil)
}

@Test func teleportersMoveTanksToTheirLinkedExit() {
  let world = BZWorld(
    size: 100, obstacles: [], teleporters: [
      Teleporter(id: 0, center: Vector2(x: 5, y: 0), destinationID: 1),
      Teleporter(id: 1, center: Vector2(x: -30, y: 0), destinationID: 0),
    ])
  let player = Tank(callsign: "Player", team: .red, position: .zero)
  var match = BZFlagMatch(world: world, player: player, bots: 0, flags: [])

  let enteredTeleporter = match.move(match.localPlayerID, distance: 5)
  #expect(enteredTeleporter)
  #expect(match.localTank.position.x < -20)
}
