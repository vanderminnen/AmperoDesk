import Foundation
import CoreBluetooth
import Combine

struct BridgeDevice: Identifiable, Equatable {
    let id: UUID
    let name: String
    let rssi: Int
    let hasMidiService: Bool
}

/// Standard Bluetooth LE MIDI central. It connects to a BLE MIDI peripheral (the
/// Ampero Control in wireless MIDI mode), decodes its packets and passes complete
/// MIDI messages to the forwarding callback.
final class BLEMidiBridge: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let midiService = CBUUID(string: "03B80E5A-EDE8-4B33-A751-6CE34EC4C700")
    static let midiCharacteristic = CBUUID(string: "7772E5DB-3868-4112-A1A9-F2669D106BF3")

    @Published private(set) var state = "Bluetooth idle"
    @Published private(set) var devices: [BridgeDevice] = []
    @Published private(set) var isScanning = false
    @Published private(set) var isConnected = false
    @Published private(set) var connectedName = ""
    @Published private(set) var forwardedCount = 0
    @Published private(set) var lastMessage = ""
    /// The short MIDI messages in the last Bluetooth packet, kept for decoding.
    @Published private(set) var lastMessages: [[UInt8]] = []
    @Published private(set) var lastMessageDate = Date.distantPast
    @Published var showAllDevices = false
    @Published var forwardingEnabled = true
    @Published var log: [LogEntry] = []

    var onMidiMessage: (([UInt8]) -> Void)?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var midiCharacteristic: CBCharacteristic?
    private var pendingConnectID: UUID?
    private var wantedCharacteristic: CBCharacteristic?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    var visibleDevices: [BridgeDevice] {
        let filtered = showAllDevices ? devices : devices.filter { device in
            let lower = device.name.lowercased()
            return device.hasMidiService || lower.contains("ampero") || lower.contains("hotone")
                || lower.contains("midi") || lower.contains("control") || lower.contains("foot")
        }
        return filtered.sorted { lhs, rhs in
            if lhs.hasMidiService != rhs.hasMidiService { return lhs.hasMidiService }
            return lhs.rssi > rhs.rssi
        }
    }

    func scan() {
        guard central.state == .poweredOn else {
            state = central.state == .unauthorized ? "Bluetooth permission is off" : "Bluetooth is not ready"
            return
        }
        devices.removeAll()
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        isScanning = true
        state = "Scanning for Bluetooth MIDI devices…"
        addLog("Scan started. Put the Ampero Control in wireless MIDI mode, then connect it here.")
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self, self.isScanning else { return }
            self.stopScan()
        }
    }

    func stopScan() {
        if central.state == .poweredOn { central.stopScan() }
        isScanning = false
        if !isConnected { state = devices.isEmpty ? "No Bluetooth devices found" : "Scan finished" }
    }

    func connect(_ device: BridgeDevice) {
        stopScan()
        if let current = peripheral {
            central.cancelPeripheralConnection(current)
        }
        state = "Connecting to \(device.name)…"
        pendingConnectID = device.id
        if let known = central.retrievePeripherals(withIdentifiers: [device.id]).first {
            connectPeripheral(known)
        } else {
            // The scan stopped, so start a short targeted scan until the device answers.
            isScanning = true
            central.scanForPeripherals(withServices: nil, options: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
                guard let self, self.pendingConnectID != nil else { return }
                self.stopScan()
                self.pendingConnectID = nil
                self.state = "Could not find \(device.name) again. Try Scan."
            }
        }
    }

    private func connectPeripheral(_ target: CBPeripheral) {
        peripheral = target
        target.delegate = self
        central.connect(target, options: nil)
    }

    func disconnect() {
        if let peripheral {
            central.cancelPeripheralConnection(peripheral)
        }
        clearConnection()
        state = "Disconnected"
    }

    private func clearConnection() {
        peripheral = nil
        midiCharacteristic = nil
        wantedCharacteristic = nil
        pendingConnectID = nil
        isConnected = false
        connectedName = ""
    }

    func addLog(_ text: String) {
        log.insert(LogEntry(direction: "BLE", text: text), at: 0)
        if log.count > 100 { log.removeLast(log.count - 100) }
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            switch central.state {
            case .poweredOn:
                self.state = "Bluetooth ready"
            case .poweredOff:
                self.clearConnection()
                self.state = "Bluetooth is off"
            case .unauthorized:
                self.clearConnection()
                self.state = "Bluetooth permission is off. Allow Bluetooth for Ampero Desk in System Settings."
            case .unsupported:
                self.state = "This Mac does not support Bluetooth LE"
            default:
                self.state = "Bluetooth is not ready"
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let hasMIDI = services.contains(Self.midiService)
        let rssiValue = RSSI.intValue
        let id = peripheral.identifier

        if pendingConnectID == id {
            stopScan()
            pendingConnectID = nil
            connectPeripheral(peripheral)
            return
        }

        guard !name.isEmpty || hasMIDI else { return }
        let displayName = name.isEmpty ? "Unnamed MIDI device" : name
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let index = self.devices.firstIndex(where: { $0.id == id }) {
                let old = self.devices[index]
                // Advertisement data can rotate. Keep the best RSSI and remember a MIDI service once seen.
                self.devices[index] = BridgeDevice(id: id, name: old.name.isEmpty ? displayName : old.name,
                                                   rssi: max(old.rssi, rssiValue), hasMidiService: old.hasMidiService || hasMIDI)
            } else {
                self.devices.append(BridgeDevice(id: id, name: displayName, rssi: rssiValue, hasMidiService: hasMIDI))
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.connectedName = peripheral.name ?? "Bluetooth device"
            self.state = "Discovering services on \(self.connectedName)…"
        }
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.clearConnection()
            self.state = "Connection failed: \(error?.localizedDescription ?? "unknown error")"
        }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.clearConnection()
            self.state = error == nil ? "Disconnected" : "Connection lost: \(error!.localizedDescription)"
        }
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            DispatchQueue.main.async { [weak self] in
                self?.state = "Service discovery failed: \(error.localizedDescription)"
                self?.addLog("Service discovery failed: \(error.localizedDescription)")
            }
            return
        }
        let services = peripheral.services ?? []
        let midiServices = services.filter { $0.uuid == Self.midiService }
        if let service = midiServices.first {
            peripheral.discoverCharacteristics(nil, for: service)
        } else {
            let names = services.map { $0.uuid.uuidString }.joined(separator: ", ")
            DispatchQueue.main.async { [weak self] in
                self?.addLog("This device has no standard BLE MIDI service. Found: \(names.isEmpty ? "no services" : names).")
                self?.addLog("For bank editing, use the Ampero Control page and put the pedal in Pair Mode (hold FS 2+3).")
                self?.state = "Not a BLE MIDI device"
                self?.central.cancelPeripheralConnection(peripheral)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let error {
            DispatchQueue.main.async { [weak self] in
                self?.state = "Characteristic discovery failed: \(error.localizedDescription)"
            }
            return
        }
        guard let characteristic = service.characteristics?.first(where: { $0.uuid == Self.midiCharacteristic }) else {
            DispatchQueue.main.async { [weak self] in
                self?.state = "BLE MIDI characteristic not found"
            }
            return
        }
        wantedCharacteristic = characteristic
        peripheral.setNotifyValue(true, for: characteristic)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let error {
                self.state = "Could not enable MIDI notifications: \(error.localizedDescription)"
                return
            }
            if characteristic.isNotifying {
                self.midiCharacteristic = characteristic
                self.isConnected = true
                self.state = "Connected to \(self.connectedName)"
                self.addLog("Connected. MIDI input is ready.")
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value, !data.isEmpty else { return }
        let messages = Self.parseBLEMidiPacket([UInt8](data))
        guard !messages.isEmpty else { return }
        let text = messages.map { $0.map { String(format: "%02X", $0) }.joined(separator: " ") }.joined(separator: " | ")
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.lastMessage = text
            self.lastMessages = messages
            self.lastMessageDate = Date()
            if self.isConnected && self.forwardingEnabled {
                for message in messages {
                    self.onMidiMessage?(message)
                    self.forwardedCount += 1
                }
            }
        }
    }

    // MARK: - BLE MIDI packet parsing

    /// Decodes one BLE MIDI notification (without a running status across packets).
    static func parseBLEMidiPacket(_ packet: [UInt8]) -> [[UInt8]] {
        guard let first = packet.first, first & 0x80 != 0 else { return [] }
        var out: [[UInt8]] = []
        var index = 1
        let count = packet.count

        func skipTimestamps() {
            while index < count && packet[index] & 0x80 != 0 { index += 1 }
        }

        while index < count {
            skipTimestamps()
            guard index < count else { break }
            let status = packet[index]
            index += 1

            if status >= 0xF8 {
                out.append([status])
                continue
            }
            if status == 0xF0 {
                var sysex: [UInt8] = [status]
                var finished = false
                while index < count {
                    let byte = packet[index]
                    index += 1
                    if byte & 0x80 != 0 {
                        if byte == 0xF7 {
                            sysex.append(byte)
                            finished = true
                            break
                        }
                        // timestamp byte inside SysEx: skip it
                        continue
                    }
                    sysex.append(byte)
                }
                if finished { out.append(sysex) }
                continue
            }
            if status >= 0xF0 {
                let dataLength: Int
                switch status {
                case 0xF1, 0xF3: dataLength = 1
                case 0xF2: dataLength = 2
                default: dataLength = 0
                }
                var message: [UInt8] = [status]
                var needed = dataLength
                while needed > 0 && index < count {
                    let byte = packet[index]
                    index += 1
                    if byte & 0x80 != 0 { continue }
                    message.append(byte)
                    needed -= 1
                }
                if needed == 0 { out.append(message) }
                continue
            }

            let dataLength = (status & 0xF0 == 0xC0 || status & 0xF0 == 0xD0) ? 1 : 2
            var message: [UInt8] = [status]
            var needed = dataLength
            while needed > 0 && index < count {
                let byte = packet[index]
                if byte & 0x80 != 0 {
                    index += 1 // timestamp between data bytes
                    continue
                }
                message.append(byte)
                index += 1
                needed -= 1
            }
            if needed == 0 { out.append(message) }
        }
        return out
    }
}
