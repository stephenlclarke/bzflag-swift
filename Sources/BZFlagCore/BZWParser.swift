import Foundation

public enum BZWParserError: Error, Equatable, Sendable {
  case malformed(line: Int, detail: String)
  case missingWorldSize
}

public enum BZWParser {
  public static func parse(_ text: String) throws -> BZWorld {
    var worldSize: Double?
    var obstacles: [Obstacle] = []
    var bases: [TeamBase] = []
    var teleporters: [Teleporter] = []
    var block: String?
    var values: [String: [Double]] = [:]
    var color: Team?
    var objectIndex = 0

    func numberList(_ line: Substring, at lineNumber: Int) throws -> [Double] {
      let values = line.split(separator: " ").dropFirst()
      let parsed = values.compactMap { Double($0) }
      guard parsed.count == values.count else {
        throw BZWParserError.malformed(line: lineNumber, detail: "expected numeric values")
      }
      return parsed
    }

    func finishBlock() throws {
      guard let block else { return }
      let position = values["position"] ?? []
      let size = values["size"] ?? []
      switch block {
      case "world":
        guard let first = size.first else { throw BZWParserError.missingWorldSize }
        worldSize = first
      case "box", "pyramid", "wall":
        guard position.count >= 2, size.count >= 2 else { return }
        let height = values["height"]?.first ?? size.dropFirst(2).first ?? 20
        let halfSize = Vector2(x: max(1, size[0] / 2), y: max(1, size[1] / 2))
        let shape = ObstacleShape(rawValue: block) ?? .box
        let rotation = (values["rotation"]?.first ?? 0) * .pi / 180
        obstacles.append(
          Obstacle(
            id: "\(block)-\(objectIndex)",
            center: Vector2(x: position[0], y: position[1]),
            halfSize: halfSize,
            height: height,
            shape: shape,
            rotation: rotation
          )
        )
        objectIndex += 1
      case "base":
        guard let color, position.count >= 2, size.count >= 2 else { return }
        bases.append(TeamBase(team: color, center: Vector2(x: position[0], y: position[1]), halfSize: Vector2(x: size[0] / 2, y: size[1] / 2)))
      case "teleporter":
        guard position.count >= 2 else { return }
        let identifier = teleporters.count
        teleporters.append(Teleporter(id: identifier, center: Vector2(x: position[0], y: position[1]), destinationID: identifier ^ 1))
      default:
        break
      }
      values.removeAll()
      color = nil
    }

    for (offset, rawLine) in text.split(whereSeparator: \.isNewline).enumerated() {
      let lineNumber = offset + 1
      let line = rawLine.split(separator: "#", maxSplits: 1).first?.trimmingCharacters(in: .whitespaces) ?? ""
      guard !line.isEmpty else { continue }
      let keyword = line.split(separator: " ", maxSplits: 1).first.map(String.init) ?? ""
      if ["world", "box", "pyramid", "wall", "base", "teleporter"].contains(keyword) {
        try finishBlock()
        block = keyword
        continue
      }
      if keyword == "end" {
        try finishBlock()
        block = nil
        continue
      }
      guard block != nil else { continue }
      switch keyword {
      case "size", "position", "height", "rotation":
        values[keyword] = try numberList(line[...], at: lineNumber)
      case "color":
        guard let name = line.split(separator: " ").dropFirst().first, let parsed = Team(rawValue: String(name).lowercased()) else {
          throw BZWParserError.malformed(line: lineNumber, detail: "expected a BZFlag team color")
        }
        color = parsed
      default:
        continue
      }
    }
    try finishBlock()
    guard let worldSize else { throw BZWParserError.missingWorldSize }
    return BZWorld(size: worldSize, obstacles: obstacles, bases: bases, teleporters: teleporters)
  }
}
