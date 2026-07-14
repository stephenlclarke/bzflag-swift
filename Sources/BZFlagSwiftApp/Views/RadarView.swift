import BZFlagCore
import SwiftUI

struct RadarView: View {
  let match: BZFlagMatch

  var body: some View {
    Canvas { context, size in
      context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
      let scale = min(size.width, size.height) / CGFloat(match.world.size)
      let origin = CGPoint(x: size.width / 2, y: size.height / 2)
      for obstacle in match.world.obstacles {
        let rect = CGRect(
          x: origin.x + CGFloat(obstacle.center.x - obstacle.halfSize.x) * scale,
          y: origin.y - CGFloat(obstacle.center.y + obstacle.halfSize.y) * scale,
          width: CGFloat(obstacle.halfSize.x * 2) * scale,
          height: CGFloat(obstacle.halfSize.y * 2) * scale
        )
        context.fill(Path(rect), with: .color(.green.opacity(0.5)))
      }
      for base in match.world.bases { drawBase(base, in: &context, origin: origin, scale: scale) }
      for flag in match.flags where !flag.isCarried {
        let point = position(flag.position, origin: origin, scale: scale)
        context.fill(Path(ellipseIn: CGRect(x: point.x - 3, y: point.y - 3, width: 6, height: 6)), with: .color(flagColor(flag.kind)))
      }
      for tank in match.orderedTanks { drawTank(tank, in: &context, origin: origin, scale: scale) }
      for projectile in match.projectiles {
        let point = position(projectile.position, origin: origin, scale: scale)
        context.fill(Path(ellipseIn: CGRect(x: point.x - 2, y: point.y - 2, width: 4, height: 4)), with: .color(.yellow))
      }
    }
    .background(.black, in: RoundedRectangle(cornerRadius: 10))
    .overlay(alignment: .topLeading) {
      Text("RADAR").font(.caption.weight(.bold)).foregroundStyle(.green).padding(8)
    }
    .accessibilityLabel("BZFlag radar")
  }

  private func drawBase(_ base: TeamBase, in context: inout GraphicsContext, origin: CGPoint, scale: CGFloat) {
    let point = position(base.center, origin: origin, scale: scale)
    let rect = CGRect(x: point.x - CGFloat(base.halfSize.x) * scale, y: point.y - CGFloat(base.halfSize.y) * scale, width: CGFloat(base.halfSize.x * 2) * scale, height: CGFloat(base.halfSize.y * 2) * scale)
    context.stroke(Path(rect), with: .color(teamColor(base.team)), lineWidth: 1)
  }

  private func drawTank(_ tank: Tank, in context: inout GraphicsContext, origin: CGPoint, scale: CGFloat) {
    let point = position(tank.position, origin: origin, scale: scale)
    let radius = max(4, CGFloat(Tank.radius) * scale * 3)
    context.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)), with: .color(teamColor(tank.team)))
    var barrel = Path()
    barrel.move(to: point)
    barrel.addLine(to: CGPoint(x: point.x + CGFloat(cos(tank.heading)) * radius, y: point.y - CGFloat(sin(tank.heading)) * radius))
    context.stroke(barrel, with: .color(.white), lineWidth: 2)
  }

  private func position(_ value: Vector2, origin: CGPoint, scale: CGFloat) -> CGPoint {
    CGPoint(x: origin.x + CGFloat(value.x) * scale, y: origin.y - CGFloat(value.y) * scale)
  }

  private func teamColor(_ team: Team) -> Color {
    switch team {
    case .red: .red
    case .green: .green
    case .blue: .blue
    case .purple: .purple
    case .rabbit: .orange
    case .rogue: .cyan
    }
  }

  private func flagColor(_ flag: FlagKind) -> Color { flag.team.map(teamColor) ?? .yellow }
}
