import BZFlagCore
import SwiftUI

struct FirstPersonView: View {
  let match: BZFlagMatch

  var body: some View {
    Canvas { context, size in
      let horizon = size.height * 0.46 + CGFloat(match.localTank.altitude * 2)
      context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
      context.fill(Path(CGRect(x: 0, y: horizon, width: size.width, height: size.height - horizon)), with: .color(.green.opacity(0.16)))
      drawHorizon(in: &context, size: size, horizon: horizon)
      drawBuildings(in: &context, size: size, horizon: horizon)
      drawTanks(in: &context, size: size, horizon: horizon)
      drawProjectiles(in: &context, size: size, horizon: horizon)
    }
    .background(.black, in: RoundedRectangle(cornerRadius: 10))
    .overlay(alignment: .topLeading) {
      Text("FORWARD VIEW").font(.caption.weight(.bold)).foregroundStyle(.green).padding(8)
    }
    .overlay(alignment: .bottomTrailing) {
      Text("ALT \(match.localTank.altitude, format: .number.precision(.fractionLength(1))) m")
        .font(.caption.monospacedDigit()).foregroundStyle(.green).padding(8)
    }
    .accessibilityLabel("BZFlag first-person view")
  }

  private func drawHorizon(in context: inout GraphicsContext, size: CGSize, horizon: CGFloat) {
    var line = Path(); line.move(to: CGPoint(x: 0, y: horizon)); line.addLine(to: CGPoint(x: size.width, y: horizon))
    context.stroke(line, with: .color(.green), lineWidth: 1)
  }

  private func drawBuildings(in context: inout GraphicsContext, size: CGSize, horizon: CGFloat) {
    for obstacle in match.world.obstacles {
      guard let projection = project(obstacle.center, in: size) else { continue }
      let width = min(size.width * 0.9, CGFloat(obstacle.halfSize.x * 260 / projection.distance))
      let height = min(size.height * 0.9, CGFloat(obstacle.height * 160 / projection.distance))
      let bottom = horizon + CGFloat(48 / projection.distance)
      let rectangle = CGRect(x: projection.x - width / 2, y: bottom - height, width: width, height: height)
      context.fill(Path(rectangle), with: .color(.green.opacity(0.45)))
      context.stroke(Path(rectangle), with: .color(.green), lineWidth: 1.5)
    }
  }

  private func drawTanks(in context: inout GraphicsContext, size: CGSize, horizon: CGFloat) {
    for tank in match.orderedTanks where tank.id != match.localPlayerID && tank.isAlive {
      guard let projection = project(tank.position, in: size) else { continue }
      let radius = min(26, max(5, CGFloat(220 / projection.distance)))
      let center = CGPoint(x: projection.x, y: horizon + CGFloat(34 / projection.distance))
      var shape = Path(); shape.move(to: CGPoint(x: center.x, y: center.y - radius)); shape.addLine(to: CGPoint(x: center.x - radius, y: center.y + radius)); shape.addLine(to: CGPoint(x: center.x + radius, y: center.y + radius)); shape.closeSubpath()
      context.fill(shape, with: .color(.red))
    }
  }

  private func drawProjectiles(in context: inout GraphicsContext, size: CGSize, horizon: CGFloat) {
    for projectile in match.projectiles {
      guard let projection = project(projectile.position, in: size) else { continue }
      let point = CGPoint(x: projection.x, y: horizon + CGFloat(20 / projection.distance))
      context.fill(Path(ellipseIn: CGRect(x: point.x - 3, y: point.y - 3, width: 6, height: 6)), with: .color(.yellow))
    }
  }

  private func project(_ point: Vector2, in size: CGSize) -> (x: CGFloat, distance: Double)? {
    let relative = point - match.localTank.position
    let forward = match.localTank.direction
    let side = Vector2(x: -forward.y, y: forward.x)
    let distance = relative.dot(forward)
    guard distance > 1 else { return nil }
    let angle = atan2(relative.dot(side), distance)
    let fieldOfView = Double.pi * 0.8
    guard abs(angle) < fieldOfView / 2 else { return nil }
    return (size.width * (0.5 + CGFloat(angle / fieldOfView)), distance)
  }
}
