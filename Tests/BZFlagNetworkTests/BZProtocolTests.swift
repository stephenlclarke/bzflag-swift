import Foundation
import Testing

import BZFlagCore

@testable import BZFlagNetwork

@Test func protocolConstantsMatchTheCurrentBZFlagHandshake() {
  #expect(BZProtocol.serverPort == 5154)
  #expect(BZProtocol.protocolVersion == "0221")
  #expect(BZProtocol.connectHeader == Data("BZFLAG\r\n\r\n".utf8))
  #expect(BZProtocol.serverVersion == Data("BZFS0221".utf8))
}

@Test func framedPacketsUseNetworkByteOrder() throws {
  let packet = try BZPacket(code: .shotBegin, payload: Data([0xab, 0xcd]))
  #expect(packet.encoded == Data([0, 2, 0x73, 0x62, 0xab, 0xcd]))
}

@Test func decoderAcceptsFragmentedAndCoalescedFrames() throws {
  let first = try BZPacket(code: .alive).encoded
  let second = try BZPacket(code: .exit, payload: Data([7])).encoded
  var decoder = BZPacketDecoder()

  #expect(try decoder.append(Data(first.prefix(3))) == [])
  var remainder = Data(first.dropFirst(3))
  remainder.append(second)
  #expect(try decoder.append(remainder) == [try BZPacket(code: .alive), try BZPacket(code: .exit, payload: Data([7]))])
  #expect(decoder.bufferedByteCount == 0)
}

@Test func decoderRejectsOversizedFrames() {
  var decoder = BZPacketDecoder()
  #expect(throws: BZProtocolError.packetTooLarge(1025)) {
    _ = try decoder.append(Data([3, 253, 0, 1]))
  }
}

@Test func enterRequestUsesTheUpstreamFixedFieldLayout() {
  let request = BZEnterRequest(team: .red, callsign: "Swift", motto: "Faithful", token: "token", clientVersion: "test")
  let packet = request.packet
  #expect(packet.code == BZMessageCode.enter.rawValue)
  #expect(packet.payload.count == BZProtocol.enterPayloadLength)
  #expect(packet.payload.prefix(4) == Data([0, 0, 0, 1]))
  #expect(String(decoding: packet.payload[4..<9], as: UTF8.self) == "Swift")
}

@Test func fullPlayerUpdatesRoundTripWithoutLoss() throws {
  let update = BZPlayerUpdate(
    timestamp: 12.5, playerID: 7, order: 42, status: [.alive], position: Vector3(x: 1.5, y: -2.5, z: 3),
    velocity: Vector3(x: 4, y: 5, z: -6), azimuth: 0.75, angularVelocity: -0.25
  )
  let decoded = try BZPlayerUpdate(packet: update.packet())
  #expect(decoded == update)
}

@Test func smallPlayerUpdatesUseTheOriginalQuantization() throws {
  let update = BZPlayerUpdate(
    timestamp: 1, playerID: 2, order: 3, status: [.alive], position: Vector3(x: 1.24, y: -2.36, z: 0),
    velocity: Vector3(x: 3.21, y: -4.56, z: 0), azimuth: 0.5, angularVelocity: 1.25
  )
  let decoded = try BZPlayerUpdate(packet: update.packet(full: false))
  #expect(abs(decoded.position.x - update.position.x) < 0.02)
  #expect(abs(decoded.position.y - update.position.y) < 0.02)
  #expect(abs(decoded.velocity.x - update.velocity.x) < 0.01)
  #expect(abs(decoded.angularVelocity - update.angularVelocity) < 0.001)
}

@Test func malformedPlayerUpdatesAreRejected() throws {
  let packet = try BZPacket(code: .playerUpdate, payload: Data([0]))
  #expect(throws: BZProtocolError.truncatedPacket) { _ = try BZPlayerUpdate(packet: packet) }
  let unrelated = try BZPacket(code: .alive)
  #expect(throws: BZProtocolError.invalidField("expected a player update packet")) { _ = try BZPlayerUpdate(packet: unrelated) }
}

@Test func addPlayerDecodesTheUpstreamRosterLayout() throws {
  var writer = BZByteWriter()
  writer.appendByte(7)
  writer.appendUInt16(BZPlayerType.tank.rawValue)
  writer.appendUInt16(UInt16(bitPattern: BZTeamColor.blue.rawValue))
  writer.appendUInt16(12)
  writer.appendUInt16(4)
  writer.appendUInt16(1)
  writer.appendFixedString("Remote", length: BZProtocol.callsignLength)
  writer.appendFixedString("Swift client", length: BZProtocol.mottoLength)
  let player = try BZPlayerAdd(packet: BZPacket(code: .addPlayer, payload: writer.data))

  #expect(player.playerID == 7)
  #expect(player.type == .tank)
  #expect(player.team == .blue)
  #expect(player.callsign == "Remote")
  #expect(player.wins == 12)
  #expect(player.losses == 4)
}
