import SwiftUI

struct ContentView: View {
    @StateObject private var client = WiThrottleClient()

    @State private var hostIP = "192.168.1.100"
    @State private var portText = "12090"
    @State private var locoAddressText = "3"

    let functionLabels: [(Int, String)] = [
        (0, "Headlight"),
        (1, "Bell"),
        (2, "Horn"),
        (3, "Coupler"),
        (4, "Dynamic"),
        (5, "F5"),
        (6, "F6"),
        (7, "F7"),
        (8, "Mute / F8")
    ]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    GroupBox("Server Connection") {
                        VStack(spacing: 10) {
                            HStack {
                                TextField("Server IP (e.g. 192.168.1.100)", text: $hostIP)
                                    .textFieldStyle(.roundedBorder)
                                    .keyboardType(.decimalPad)
                                TextField("Port", text: $portText)
                                    .textFieldStyle(.roundedBorder)
                                    .keyboardType(.numberPad)
                                    .frame(width: 80)
                            }
                            HStack {
                                Text(client.statusMessage)
                                    .font(.caption)
                                    .foregroundColor(client.isConnected ? .green : .secondary)
                                Spacer()
                                Button(client.isConnected ? "Disconnect" : "Connect") {
                                    if client.isConnected {
                                        client.disconnect()
                                    } else {
                                        let port = UInt16(portText) ?? 12090
                                        client.connect(host: hostIP, port: port)
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(client.isConnected ? .red : .blue)
                            }
                        }
                    }

                    GroupBox("Locomotive") {
                        HStack {
                            TextField("Address", text: $locoAddressText)
                                .textFieldStyle(.roundedBorder)
                                .keyboardType(.numberPad)
                                .frame(width: 100)
                            Button("Acquire") {
                                if let addr = Int(locoAddressText) {
                                    client.acquireLoco(address: addr)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!client.isConnected)

                            if client.activeLoco != nil {
                                Button("Release") {
                                    client.releaseLoco()
                                }
                                .buttonStyle(.bordered)
                            }
                            Spacer()
                            if let loco = client.activeLoco {
                                Text(loco)
                                    .font(.headline)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.blue.opacity(0.15))
                                    .cornerRadius(6)
                            }
                        }
                    }

                    GroupBox("Throttle Control") {
                        VStack(spacing: 16) {
                            Text("\(Int(client.speed))")
                                .font(.system(size: 56, weight: .bold, design: .rounded))
                                .monospacedDigit()

                            Slider(
                                value: Binding(
                                    get: { client.speed },
                                    set: { client.setSpeed($0) }
                                ),
                                in: 0...126,
                                step: 1
                            )
                            .disabled(client.activeLoco == nil)

                            HStack(spacing: 12) {
                                Button {
                                    client.setDirection(forward: false)
                                } label: {
                                    Label("REV", systemImage: "arrow.left")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(!client.isForward ? .orange : .gray)
                                .disabled(client.activeLoco == nil)

                                Button {
                                    client.emergencyStop()
                                } label: {
                                    Text("E-STOP")
                                        .fontWeight(.bold)
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.red)
                                .disabled(client.activeLoco == nil)

                                Button {
                                    client.setDirection(forward: true)
                                } label: {
                                    Label("FWD", systemImage: "arrow.right")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(client.isForward ? .green : .gray)
                                .disabled(client.activeLoco == nil)
                            }
                        }
                    }

                    GroupBox("Functions") {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(functionLabels, id: \.0) { fn, label in
                                let isOn = client.functionStates[fn] ?? false
                                Button {
                                    client.toggleFunction(fn)
                                } label: {
                                    Text("F\(fn)\n\(label)")
                                        .font(.caption)
                                        .multilineTextAlignment(.center)
                                        .frame(maxWidth: .infinity, minHeight: 48)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(isOn ? .blue : .gray.opacity(0.4))
                                .foregroundColor(isOn ? .white : .primary)
                                .disabled(client.activeLoco == nil)
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Custom WiThrottle")
        }
    }
}
