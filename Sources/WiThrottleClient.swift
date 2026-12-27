import Foundation
import Network

@MainActor
class WiThrottleClient: ObservableObject {
    @Published var isConnected = false
    @Published var statusMessage = "Disconnected"
    @Published var activeLoco: String? = nil
    @Published var speed: Double = 0
    @Published var isForward: Bool = true
    @Published var functionStates: [Int: Bool] = [:]

    private var connection: NWConnection?
    private var heartbeatTimer: Timer?
    private var receiveBuffer = ""

    func connect(host: String, port: UInt16 = 12090) {
        disconnect()
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            statusMessage = "Invalid port"
            return
        }

        statusMessage = "Connecting to \(host):\(port)..."
        let params = NWParameters.tcp
        connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: params)

        connection?.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                guard let self = self else { return }
                switch state {
                case .ready:
                    self.isConnected = true
                    self.statusMessage = "Connected"
                    self.send("NMyCustomThrottle")
                    self.send("HU\(UUID().uuidString.prefix(8))")
                    self.startHeartbeat()
                    self.receiveLoop()
                case .failed(let error):
                    self.statusMessage = "Failed: \(error.localizedDescription)"
                    self.isConnected = false
                    self.stopHeartbeat()
                case .cancelled:
                    self.isConnected = false
                    self.statusMessage = "Disconnected"
                    self.stopHeartbeat()
                default:
                    break
                }
            }
        }

        connection?.start(queue: .global(qos: .userInitiated))
    }

    func disconnect() {
        stopHeartbeat()
        if isConnected {
            if let loco = activeLoco {
                send("MT-\(loco)<;>r")
            }
            send("Q")
        }
        connection?.cancel()
        connection = nil
        isConnected = false
        activeLoco = nil
        speed = 0
        functionStates = [:]
        statusMessage = "Disconnected"
    }

    func acquireLoco(address: Int) {
        guard isConnected else { return }
        if let current = activeLoco {
            send("MT-\(current)<;>r")
        }
        // Addresses <= 127 are Short (S), > 127 are Long (L)
        let prefix = address <= 127 ? "S" : "L"
        let locoID = "\(prefix)\(address)"
        send("MT+\(locoID)<;>\(locoID)")
        activeLoco = locoID
        speed = 0
        isForward = true
        functionStates = [:]
        statusMessage = "Acquired \(locoID)"
    }

    func releaseLoco() {
        guard let loco = activeLoco else { return }
        send("MT-\(loco)<;>r")
        activeLoco = nil
        speed = 0
        functionStates = [:]
        statusMessage = "Loco released"
    }

    func setSpeed(_ value: Double) {
        let clamped = max(0, min(126, Int(value.rounded())))
        speed = Double(clamped)
        send("MTA*<;>V\(clamped)")
    }

    func setDirection(forward: Bool) {
        isForward = forward
        send("MTA*<;>R\(forward ? 1 : 0)")
    }

    func emergencyStop() {
        speed = 0
        send("MTA*<;>X")
    }

    func setFunction(_ fn: Int, active: Bool) {
        functionStates[fn] = active
        // WiThrottle sends F1<fn> for ON, F0<fn> for OFF
        send("MTA*<;>F\(active ? 1 : 0)\(fn)")
    }

    func toggleFunction(_ fn: Int) {
        let next = !(functionStates[fn] ?? false)
        setFunction(fn, active: next)
    }

    // MARK: - Networking Internals

    private func send(_ command: String) {
        guard let connection = connection, let data = (command + "\n").data(using: .utf8) else { return }
        connection.send(content: data, completion: .contentProcessed { _ in })
    }

    private func receiveLoop() {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
            Task { @MainActor in
                guard let self = self else { return }
                if let data = data, !data.isEmpty, let chunk = String(data: data, encoding: .utf8) {
                    self.receiveBuffer.append(chunk)
                    self.processBuffer()
                }
                if isComplete || error != nil {
                    self.disconnect()
                } else {
                    self.receiveLoop()
                }
            }
        }
    }

    private func processBuffer() {
        let lines = receiveBuffer.components(separatedBy: "\n")
        receiveBuffer = lines.last ?? ""
        for line in lines.dropLast() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("VN") {
                statusMessage = "Connected (WiThrottle v\(trimmed.dropFirst(2)))"
            }
        }
    }

    private func startHeartbeat() {
        stopHeartbeat()
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.send("*")
            }
        }
    }

    private func stopHeartbeat() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
    }
}
