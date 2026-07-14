import AppKit
import BZFlagCore
import SceneKit
import SwiftUI

/// A native 3D playfield bridge. SwiftUI owns the match value; SceneKit only renders it.
struct BZSceneView: NSViewRepresentable {
  let match: BZFlagMatch

  func makeCoordinator() -> Coordinator { Coordinator() }

  func makeNSView(context: Context) -> SCNView {
    let view = SCNView()
    view.backgroundColor = NSColor(calibratedRed: 0.025, green: 0.045, blue: 0.09, alpha: 1)
    view.preferredFramesPerSecond = 60
    view.rendersContinuously = true
    view.antialiasingMode = .multisampling4X
    view.allowsCameraControl = false
    context.coordinator.install(in: view, match: match)
    return view
  }

  func updateNSView(_ view: SCNView, context: Context) {
    context.coordinator.synchronize(match: match)
  }

  @MainActor
  final class Coordinator {
    private let scene = SCNScene()
    private let worldRoot = SCNNode()
    private let entityRoot = SCNNode()
    private let cameraNode = SCNNode()
    private var renderedWorld: BZWorld?
    private var tankNodes: [UUID: SCNNode] = [:]
    private var projectileNodes: [UUID: SCNNode] = [:]
    private var flagNodes: [UUID: SCNNode] = [:]

    func install(in view: SCNView, match: BZFlagMatch) {
      scene.rootNode.addChildNode(worldRoot)
      scene.rootNode.addChildNode(entityRoot)
      installLighting()
      installCamera()
      view.scene = scene
      view.pointOfView = cameraNode
      synchronize(match: match)
    }

    func synchronize(match: BZFlagMatch) {
      if renderedWorld != match.world {
        rebuildWorld(match.world)
        renderedWorld = match.world
      }
      synchronizeTanks(match)
      synchronizeProjectiles(match)
      synchronizeFlags(match)
      positionCamera(for: match.localTank)
    }

    private func installLighting() {
      let ambient = SCNNode()
      ambient.light = SCNLight()
      ambient.light?.type = .ambient
      ambient.light?.color = NSColor(calibratedWhite: 0.33, alpha: 1)
      scene.rootNode.addChildNode(ambient)

      let sun = SCNNode()
      sun.light = SCNLight()
      sun.light?.type = .directional
      sun.light?.color = NSColor(calibratedRed: 0.86, green: 0.91, blue: 1, alpha: 1)
      sun.light?.castsShadow = true
      sun.light?.shadowRadius = 4
      sun.eulerAngles = SCNVector3(-0.8, -0.5, 0)
      scene.rootNode.addChildNode(sun)
    }

    private func installCamera() {
      cameraNode.camera = SCNCamera()
      cameraNode.camera?.fieldOfView = 78
      cameraNode.camera?.zNear = 0.1
      cameraNode.camera?.zFar = 1_500
      scene.rootNode.addChildNode(cameraNode)
    }

    private func rebuildWorld(_ world: BZWorld) {
      worldRoot.childNodes.forEach { $0.removeFromParentNode() }
      let ground = SCNBox(
        width: CGFloat(world.size), height: 0.3, length: CGFloat(world.size), chamferRadius: 0
      )
      ground.firstMaterial = material(NSColor(calibratedRed: 0.12, green: 0.17, blue: 0.11, alpha: 1))
      let groundNode = SCNNode(geometry: ground)
      groundNode.position = SCNVector3(0, -0.2, 0)
      groundNode.castsShadow = false
      worldRoot.addChildNode(groundNode)

      for obstacle in world.obstacles {
        worldRoot.addChildNode(makeObstacleNode(obstacle))
      }
      for base in world.bases {
        worldRoot.addChildNode(makeBaseNode(base))
      }
      for teleporter in world.teleporters {
        worldRoot.addChildNode(makeTeleporterNode(teleporter))
      }
    }

    private func makeObstacleNode(_ obstacle: Obstacle) -> SCNNode {
      let width = CGFloat(obstacle.halfSize.x * 2)
      let length = CGFloat(obstacle.halfSize.y * 2)
      let height = CGFloat(obstacle.height)
      let geometry: SCNGeometry
      switch obstacle.shape {
      case .box:
        geometry = SCNBox(width: width, height: height, length: length, chamferRadius: 0.5)
      case .pyramid:
        geometry = SCNPyramid(width: width, height: height, length: length)
      case .wall:
        geometry = SCNBox(width: width, height: height, length: length, chamferRadius: 0)
      }
      geometry.firstMaterial = material(NSColor(calibratedRed: 0.34, green: 0.39, blue: 0.31, alpha: 1))
      let node = SCNNode(geometry: geometry)
      node.name = obstacle.id
      node.position = SCNVector3(Float(obstacle.center.x), Float(obstacle.height / 2), Float(obstacle.center.y))
      node.eulerAngles.y = CGFloat(-obstacle.rotation)
      node.castsShadow = true
      return node
    }

    private func makeBaseNode(_ base: TeamBase) -> SCNNode {
      let root = SCNNode()
      root.position = SCNVector3(Float(base.center.x), 0, Float(base.center.y))
      let color = teamColor(base.team)
      let width = CGFloat(base.halfSize.x * 2)
      let length = CGFloat(base.halfSize.y * 2)
      let railThickness: CGFloat = 1
      let rails = [
        (width, railThickness, SCNVector3(0, 0.18, Float(-base.halfSize.y))),
        (width, railThickness, SCNVector3(0, 0.18, Float(base.halfSize.y))),
        (railThickness, length, SCNVector3(Float(-base.halfSize.x), 0.18, 0)),
        (railThickness, length, SCNVector3(Float(base.halfSize.x), 0.18, 0)),
      ]
      for rail in rails {
        let geometry = SCNBox(width: rail.0, height: 0.35, length: rail.1, chamferRadius: 0)
        geometry.firstMaterial = material(color, emission: color.withAlphaComponent(0.4))
        let node = SCNNode(geometry: geometry)
        node.position = rail.2
        root.addChildNode(node)
      }
      return root
    }

    private func makeTeleporterNode(_ teleporter: Teleporter) -> SCNNode {
      let root = SCNNode()
      root.name = "teleporter-\(teleporter.id)"
      root.position = SCNVector3(Float(teleporter.center.x), 0, Float(teleporter.center.y))
      let ring = SCNTorus(ringRadius: 7, pipeRadius: 0.45)
      ring.firstMaterial = material(NSColor.systemCyan, emission: NSColor.systemCyan.withAlphaComponent(0.8))
      let ringNode = SCNNode(geometry: ring)
      ringNode.eulerAngles.x = .pi / 2
      ringNode.position.y = 7
      root.addChildNode(ringNode)
      for x in [-7.0, 7.0] {
        let support = SCNCylinder(radius: 0.5, height: 14)
        support.firstMaterial = material(NSColor(calibratedWhite: 0.65, alpha: 1))
        let supportNode = SCNNode(geometry: support)
        supportNode.position = SCNVector3(Float(x), 7, 0)
        root.addChildNode(supportNode)
      }
      return root
    }

    private func synchronizeTanks(_ match: BZFlagMatch) {
      let currentIDs = Set(match.tanks.keys)
      for (identifier, node) in tankNodes where !currentIDs.contains(identifier) {
        node.removeFromParentNode()
        tankNodes.removeValue(forKey: identifier)
      }
      for tank in match.orderedTanks {
        let node = tankNodes[tank.id] ?? makeTankNode(for: tank)
        if tankNodes[tank.id] == nil {
          tankNodes[tank.id] = node
          entityRoot.addChildNode(node)
        }
        node.isHidden = tank.id == match.localPlayerID || !tank.isAlive
        node.position = SCNVector3(Float(tank.position.x), Float(tank.altitude + 1), Float(tank.position.y))
        node.eulerAngles.y = CGFloat(-Double.pi / 2 - tank.heading)
      }
    }

    private func makeTankNode(for tank: Tank) -> SCNNode {
      let root = SCNNode()
      root.name = tank.callsign
      let tint = teamColor(tank.team)
      let chassis = SCNBox(width: 4.6, height: 1.2, length: 6.2, chamferRadius: 0.35)
      chassis.firstMaterial = material(tint)
      root.addChildNode(SCNNode(geometry: chassis))

      let turret = SCNCylinder(radius: 1.35, height: 0.75)
      turret.firstMaterial = material(tint.blended(withFraction: 0.2, of: .white) ?? tint)
      let turretNode = SCNNode(geometry: turret)
      turretNode.position.y = 0.9
      root.addChildNode(turretNode)

      let barrel = SCNBox(width: 0.34, height: 0.34, length: 3.6, chamferRadius: 0.08)
      barrel.firstMaterial = material(NSColor(calibratedWhite: 0.75, alpha: 1))
      let barrelNode = SCNNode(geometry: barrel)
      barrelNode.position = SCNVector3(0, 1, -2.6)
      root.addChildNode(barrelNode)

      for x in [-2.0, 2.0] {
        let track = SCNBox(width: 0.65, height: 0.8, length: 5.7, chamferRadius: 0.15)
        track.firstMaterial = material(NSColor(calibratedWhite: 0.13, alpha: 1))
        let trackNode = SCNNode(geometry: track)
        trackNode.position = SCNVector3(Float(x), -0.2, 0)
        root.addChildNode(trackNode)
      }
      return root
    }

    private func synchronizeProjectiles(_ match: BZFlagMatch) {
      let currentIDs = Set(match.projectiles.map(\.id))
      for (identifier, node) in projectileNodes where !currentIDs.contains(identifier) {
        node.removeFromParentNode()
        projectileNodes.removeValue(forKey: identifier)
      }
      for projectile in match.projectiles {
        let node = projectileNodes[projectile.id] ?? makeProjectileNode()
        if projectileNodes[projectile.id] == nil {
          projectileNodes[projectile.id] = node
          entityRoot.addChildNode(node)
        }
        node.position = SCNVector3(Float(projectile.position.x), 1, Float(projectile.position.y))
      }
    }

    private func makeProjectileNode() -> SCNNode {
      let geometry = SCNSphere(radius: 0.65)
      geometry.firstMaterial = material(.systemYellow, emission: NSColor.systemYellow)
      return SCNNode(geometry: geometry)
    }

    private func synchronizeFlags(_ match: BZFlagMatch) {
      let currentIDs = Set(match.flags.map(\.id))
      for (identifier, node) in flagNodes where !currentIDs.contains(identifier) {
        node.removeFromParentNode()
        flagNodes.removeValue(forKey: identifier)
      }
      for flag in match.flags {
        let node = flagNodes[flag.id] ?? makeFlagNode(flag)
        if flagNodes[flag.id] == nil {
          flagNodes[flag.id] = node
          entityRoot.addChildNode(node)
        }
        let carrier = flag.carrierID.flatMap { match.tanks[$0] }
        let position = carrier?.position ?? flag.position
        let altitude = carrier?.altitude ?? 0
        node.isHidden = carrier?.id == match.localPlayerID || (!flag.isCarried && flag.kind.team == match.localTank.team)
        node.position = SCNVector3(Float(position.x), Float(altitude), Float(position.y))
      }
    }

    private func makeFlagNode(_ flag: FlagState) -> SCNNode {
      let root = SCNNode()
      let color = flagColor(flag.kind)
      let pole = SCNCylinder(radius: 0.14, height: 5)
      pole.firstMaterial = material(NSColor(calibratedWhite: 0.72, alpha: 1))
      let poleNode = SCNNode(geometry: pole)
      poleNode.position.y = 2.5
      root.addChildNode(poleNode)
      let cloth = SCNBox(width: 3.1, height: 1.6, length: 0.1, chamferRadius: 0)
      cloth.firstMaterial = material(color, emission: color.withAlphaComponent(0.3))
      let clothNode = SCNNode(geometry: cloth)
      clothNode.position = SCNVector3(1.45, 4.1, 0)
      root.addChildNode(clothNode)
      return root
    }

    private func positionCamera(for tank: Tank) {
      cameraNode.position = SCNVector3(Float(tank.position.x), Float(tank.altitude + 2.4), Float(tank.position.y))
      cameraNode.eulerAngles = SCNVector3(0, CGFloat(-Double.pi / 2 - tank.heading), 0)
    }

    private func material(_ color: NSColor, emission: NSColor? = nil) -> SCNMaterial {
      let material = SCNMaterial()
      material.diffuse.contents = color
      material.specular.contents = NSColor(calibratedWhite: 0.45, alpha: 1)
      material.shininess = 0.18
      material.emission.contents = emission
      return material
    }

    private func teamColor(_ team: Team) -> NSColor {
      switch team {
      case .red: .systemRed
      case .green: .systemGreen
      case .blue: .systemBlue
      case .purple: .systemPurple
      case .rabbit: .systemOrange
      case .rogue: .systemTeal
      }
    }

    private func flagColor(_ flag: FlagKind) -> NSColor {
      flag.team.map(teamColor) ?? .systemYellow
    }
  }
}
