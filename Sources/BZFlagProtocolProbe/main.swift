import BZFlagNetwork
import Darwin
import Foundation

private final class ProbeRuntime: @unchecked Sendable {
  var client: BZFlagNetworkClient?
}

@main
struct BZFlagProtocolProbe {
  static func main() async {
    let arguments = Array(CommandLine.arguments.dropFirst())
    let host = value(after: "--host", in: arguments) ?? "127.0.0.1"
    let port = UInt16(value(after: "--port", in: arguments) ?? "5154") ?? BZProtocol.serverPort
    let callsign = value(after: "--callsign", in: arguments) ?? "SwiftProbe"
    let runtime = ProbeRuntime()
    let stream = AsyncStream<BZConnectionEvent> { continuation in
      runtime.client = BZFlagNetworkClient { event in continuation.yield(event) }
    }
    runtime.client?.connect(host: host, port: port)

    let result = await withTaskGroup(of: Int32.self, returning: Int32.self) { group in
      group.addTask {
        for await event in stream {
          switch event {
          case .connected:
            runtime.client?.send(BZEnterRequest(team: .red, callsign: callsign).packet)
          case let .packet(packet) where packet.code == BZMessageCode.accept.rawValue:
            announce("accepted by upstream BZFS")
            return 0
          case let .packet(packet) where packet.code == BZMessageCode.reject.rawValue:
            report("join rejected: \(packet.payload.count) bytes")
            return 1
          case let .failed(message):
            report("connection failed: \(message)")
            return 1
          case .disconnected:
            report("connection closed before acceptance")
            return 1
          default:
            continue
          }
        }
        return 1
      }
      group.addTask {
        do {
          try await Task.sleep(for: .seconds(10))
        } catch {
          return 1
        }
        report("timed out waiting for BZFS acceptance")
        return 1
      }
      let first = await group.next() ?? 1
      group.cancelAll()
      return first
    }
    runtime.client?.disconnect()
    exit(result)
  }

  private static func value(after option: String, in arguments: [String]) -> String? {
    guard let index = arguments.firstIndex(of: option), arguments.indices.contains(index + 1) else { return nil }
    return arguments[index + 1]
  }

  private static func report(_ message: String) {
    FileHandle.standardError.write(Data("\(message)\n".utf8))
  }

  private static func announce(_ message: String) {
    FileHandle.standardOutput.write(Data("\(message)\n".utf8))
  }
}
