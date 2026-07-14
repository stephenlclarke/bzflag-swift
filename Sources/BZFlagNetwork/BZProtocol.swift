import Foundation
import BZFlagCore

public enum BZMessageCode: UInt16, CaseIterable, Sendable {
  case accept = 0x6163
  case adminInfo = 0x6169
  case alive = 0x616c
  case addPlayer = 0x6170
  case autoPilot = 0x6175
  case captureFlag = 0x6366
  case customSound = 0x6373
  case cacheURL = 0x6375
  case dropFlag = 0x6466
  case enter = 0x656e
  case exit = 0x6578
  case flagType = 0x6674
  case flagUpdate = 0x6675
  case fetchResources = 0x6672
  case grabFlag = 0x6766
  case gmUpdate = 0x676d
  case getWorld = 0x6777
  case gameSettings = 0x6773
  case gameTime = 0x6774
  case handicap = 0x6863
  case killed = 0x6b6c
  case lagState = 0x6c73
  case message = 0x6d67
  case nearFlag = 0x4e66
  case newRabbit = 0x6e52
  case negotiateFlags = 0x6e66
  case pause = 0x7061
  case playerInfo = 0x7062
  case playerUpdateSmall = 0x7073
  case playerUpdate = 0x7075
  case queryGame = 0x7167
  case queryPlayers = 0x7170
  case reject = 0x726a
  case removePlayer = 0x7270
  case replayReset = 0x7272
  case shotBegin = 0x7362
  case score = 0x7363
  case scoreOver = 0x736f
  case shotEnd = 0x7365
  case superKill = 0x736b
  case setVar = 0x7376
  case timeUpdate = 0x746f
  case teleport = 0x7470
  case transferFlag = 0x7466
  case teamUpdate = 0x7475
  case wantWorldHash = 0x7768
  case wantSettings = 0x7773
  case portalAdd = 0x5061
  case portalRemove = 0x5072
  case portalUpdate = 0x5075
}

public enum BZProtocol {
  public static let serverPort: UInt16 = 5154
  public static let maximumPacketLength = 1024
  public static let protocolVersion = "0221"
  public static let connectHeader = Data("BZFLAG\r\n\r\n".utf8)
  public static let serverVersion = Data("BZFS\(protocolVersion)".utf8)
  public static let callsignLength = 32
  public static let mottoLength = 128
  public static let tokenLength = 22
  public static let versionLength = 60
  public static let enterPayloadLength = 247
}

public enum BZProtocolError: Error, Equatable, Sendable {
  case packetTooLarge(Int)
  case truncatedPacket
  case invalidServerVersion
  case invalidField(String)
}

public struct BZPacket: Equatable, Sendable {
  public let code: UInt16
  public let payload: Data

  public init(code: UInt16, payload: Data = Data()) throws {
    guard payload.count + 4 <= BZProtocol.maximumPacketLength else { throw BZProtocolError.packetTooLarge(payload.count + 4) }
    self.code = code
    self.payload = payload
  }

  public init(code: BZMessageCode, payload: Data = Data()) throws {
    try self.init(code: code.rawValue, payload: payload)
  }

  public var encoded: Data {
    var writer = BZByteWriter()
    writer.appendUInt16(UInt16(payload.count))
    writer.appendUInt16(code)
    writer.appendData(payload)
    return writer.data
  }
}

public struct BZPacketDecoder: Sendable {
  private var buffer = Data()

  public init() {}

  public var bufferedByteCount: Int { buffer.count }

  public mutating func append(_ bytes: Data) throws -> [BZPacket] {
    buffer.append(bytes)
    var packets: [BZPacket] = []
    while buffer.count >= 4 {
      let length = Int(UInt16(buffer[0]) << 8 | UInt16(buffer[1]))
      let code = UInt16(buffer[2]) << 8 | UInt16(buffer[3])
      guard length + 4 <= BZProtocol.maximumPacketLength else { throw BZProtocolError.packetTooLarge(length + 4) }
      guard buffer.count >= length + 4 else { break }
      let payload = buffer.subdata(in: 4..<(4 + length))
      packets.append(try BZPacket(code: code, payload: payload))
      buffer.removeSubrange(0..<(4 + length))
    }
    return packets
  }
}

public enum BZPlayerType: UInt16, Sendable {
  case tank = 0
  case computer = 1
}

public enum BZTeamColor: Int16, Sendable {
  case automatic = -2
  case none = -1
  case rogue = 0
  case red = 1
  case green = 2
  case blue = 3
  case purple = 4
  case observer = 5
  case rabbit = 6
  case hunter = 7
}

public struct BZEnterRequest: Equatable, Sendable {
  public let type: BZPlayerType
  public let team: BZTeamColor
  public let callsign: String
  public let motto: String
  public let token: String
  public let clientVersion: String

  public init(
    type: BZPlayerType = .tank, team: BZTeamColor, callsign: String, motto: String = "",
    token: String = "", clientVersion: String = "2.4.31-Swift"
  ) {
    self.type = type
    self.team = team
    self.callsign = callsign
    self.motto = motto
    self.token = token
    self.clientVersion = clientVersion
  }

  public var packet: BZPacket {
    var writer = BZByteWriter()
    writer.appendUInt16(type.rawValue)
    writer.appendUInt16(UInt16(bitPattern: team.rawValue))
    writer.appendFixedString(callsign, length: BZProtocol.callsignLength)
    writer.appendFixedString(motto, length: BZProtocol.mottoLength)
    writer.appendFixedString(token, length: BZProtocol.tokenLength)
    writer.appendFixedString(clientVersion, length: BZProtocol.versionLength)
    writer.appendByte(0)
    return try! BZPacket(code: .enter, payload: writer.data)
  }
}

public struct BZPlayerUpdate: Equatable, Sendable {
  public struct Status: OptionSet, Equatable, Sendable {
    public let rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }
    public static let alive = Status(rawValue: 1 << 0)
    public static let jumpJets = Status(rawValue: 1 << 9)
    public static let userInputs = Status(rawValue: 1 << 8)
    public static let playSound = Status(rawValue: 1 << 10)
  }

  public let timestamp: Float
  public let playerID: UInt8
  public let order: Int32
  public let status: Status
  public let position: Vector3
  public let velocity: Vector3
  public let azimuth: Float
  public let angularVelocity: Float

  public init(
    timestamp: Float, playerID: UInt8, order: Int32, status: Status, position: Vector3, velocity: Vector3,
    azimuth: Float, angularVelocity: Float
  ) {
    self.timestamp = timestamp
    self.playerID = playerID
    self.order = order
    self.status = status
    self.position = position
    self.velocity = velocity
    self.azimuth = azimuth
    self.angularVelocity = angularVelocity
  }

  public init(packet: BZPacket) throws {
    guard packet.code == BZMessageCode.playerUpdate.rawValue || packet.code == BZMessageCode.playerUpdateSmall.rawValue else {
      throw BZProtocolError.invalidField("expected a player update packet")
    }
    var reader = BZByteReader(data: packet.payload)
    timestamp = try reader.readFloat()
    playerID = try reader.readByte()
    order = try reader.readInt32()
    status = Status(rawValue: try reader.readUInt16())
    if packet.code == BZMessageCode.playerUpdate.rawValue {
      position = Vector3(x: Double(try reader.readFloat()), y: Double(try reader.readFloat()), z: Double(try reader.readFloat()))
      velocity = Vector3(x: Double(try reader.readFloat()), y: Double(try reader.readFloat()), z: Double(try reader.readFloat()))
      azimuth = try reader.readFloat()
      angularVelocity = try reader.readFloat()
    } else {
      position = Vector3(x: Double(try reader.readInt16()) / 50, y: Double(try reader.readInt16()) / 50, z: Double(try reader.readInt16()) / 50)
      velocity = Vector3(x: Double(try reader.readInt16()) / 100, y: Double(try reader.readInt16()) / 100, z: Double(try reader.readInt16()) / 100)
      azimuth = Float(Double(try reader.readInt16()) * Double.pi / 32766)
      angularVelocity = Float(Double(try reader.readInt16()) / 1000)
    }
  }

  public func packet(full: Bool = true) -> BZPacket {
    var writer = BZByteWriter()
    writer.appendFloat(timestamp)
    writer.appendByte(playerID)
    writer.appendInt32(order)
    writer.appendUInt16(status.rawValue)
    if full {
      writer.appendVector(position)
      writer.appendVector(velocity)
      writer.appendFloat(azimuth)
      writer.appendFloat(angularVelocity)
    } else {
      writer.appendInt16(Int16(max(-32766, min(32766, (position.x * 50).rounded()))))
      writer.appendInt16(Int16(max(-32766, min(32766, (position.y * 50).rounded()))))
      writer.appendInt16(Int16(max(-32766, min(32766, (position.z * 50).rounded()))))
      writer.appendInt16(Int16(max(-32766, min(32766, (velocity.x * 100).rounded()))))
      writer.appendInt16(Int16(max(-32766, min(32766, (velocity.y * 100).rounded()))))
      writer.appendInt16(Int16(max(-32766, min(32766, (velocity.z * 100).rounded()))))
      writer.appendInt16(Int16(max(-32766, min(32766, (Double(azimuth) * 32766 / Double.pi).rounded()))))
      writer.appendInt16(Int16(max(-32766, min(32766, (Double(angularVelocity) * 1000).rounded()))))
    }
    return try! BZPacket(code: full ? .playerUpdate : .playerUpdateSmall, payload: writer.data)
  }
}

public struct BZPlayerAdd: Equatable, Sendable {
  public let playerID: UInt8
  public let type: BZPlayerType
  public let team: BZTeamColor
  public let wins: UInt16
  public let losses: UInt16
  public let teamKills: UInt16
  public let callsign: String
  public let motto: String

  public init(packet: BZPacket) throws {
    guard packet.code == BZMessageCode.addPlayer.rawValue else {
      throw BZProtocolError.invalidField("expected an add-player packet")
    }
    var reader = BZByteReader(data: packet.payload)
    playerID = try reader.readByte()
    guard let parsedType = BZPlayerType(rawValue: try reader.readUInt16()) else {
      throw BZProtocolError.invalidField("unknown player type")
    }
    type = parsedType
    guard let parsedTeam = BZTeamColor(rawValue: Int16(bitPattern: try reader.readUInt16())) else {
      throw BZProtocolError.invalidField("unknown player team")
    }
    team = parsedTeam
    wins = try reader.readUInt16()
    losses = try reader.readUInt16()
    teamKills = try reader.readUInt16()
    callsign = try reader.readFixedString(length: BZProtocol.callsignLength)
    motto = try reader.readFixedString(length: BZProtocol.mottoLength)
  }
}

struct BZByteWriter {
  var data = Data()

  mutating func appendByte(_ value: UInt8) { data.append(value) }
  mutating func appendData(_ value: Data) { data.append(value) }
  mutating func appendUInt16(_ value: UInt16) { data.append(contentsOf: [UInt8(value >> 8), UInt8(value & 0xff)]) }
  mutating func appendInt16(_ value: Int16) { appendUInt16(UInt16(bitPattern: value)) }
  mutating func appendInt32(_ value: Int32) { appendUInt32(UInt32(bitPattern: value)) }
  mutating func appendUInt32(_ value: UInt32) {
    data.append(contentsOf: [UInt8(value >> 24), UInt8((value >> 16) & 0xff), UInt8((value >> 8) & 0xff), UInt8(value & 0xff)])
  }
  mutating func appendFloat(_ value: Float) { appendUInt32(value.bitPattern) }
  mutating func appendVector(_ value: Vector3) {
    appendFloat(Float(value.x)); appendFloat(Float(value.y)); appendFloat(Float(value.z))
  }
  mutating func appendFixedString(_ value: String, length: Int) {
    let characters = Array(value.utf8.prefix(length - 1))
    data.append(contentsOf: characters)
    data.append(contentsOf: repeatElement(0, count: length - characters.count))
  }
}

struct BZByteReader {
  let data: Data
  private(set) var offset = 0

  mutating func readByte() throws -> UInt8 { try require(1); defer { offset += 1 }; return data[offset] }
  mutating func readUInt16() throws -> UInt16 { try require(2); defer { offset += 2 }; return UInt16(data[offset]) << 8 | UInt16(data[offset + 1]) }
  mutating func readInt16() throws -> Int16 { Int16(bitPattern: try readUInt16()) }
  mutating func readUInt32() throws -> UInt32 {
    try require(4); defer { offset += 4 }
    return UInt32(data[offset]) << 24 | UInt32(data[offset + 1]) << 16 | UInt32(data[offset + 2]) << 8 | UInt32(data[offset + 3])
  }
  mutating func readInt32() throws -> Int32 { Int32(bitPattern: try readUInt32()) }
  mutating func readFloat() throws -> Float { Float(bitPattern: try readUInt32()) }
  mutating func readFixedString(length: Int) throws -> String {
    try require(length)
    let value = data.subdata(in: offset..<(offset + length))
    offset += length
    return String(decoding: value.prefix { $0 != 0 }, as: UTF8.self)
  }

  private func require(_ count: Int) throws {
    guard offset + count <= data.count else { throw BZProtocolError.truncatedPacket }
  }
}
