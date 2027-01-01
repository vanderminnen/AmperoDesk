import Foundation
import CoreBluetooth
import Combine

struct ControlDevice: Identifiable, Equatable {
    let id: UUID
    let name: String
    let rssi: Int
    let advertisesConfigService: Bool
}

/// Bluetooth LE link to the Hotone Ampero Control configuration service.
///
/// The Control exposes a private GATT protocol (not MIDI) on service
/// 4FC669C6-16CC-4BEF-9629-0146097FC45C. Commands are written to
/// 36D70001-A25B-40FE-99A0-36453A1D8704. Bank names and configuration
/// data arrive as notifications on 36D70002 / 36D70003.
final class AmperoControlBLE: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let service1 = CBUUID(string: "4FC669C6-16CC-4BEF-9629-0146097FC45C")
    static let service2 = CBUUID(string: "4FC61110-16CC-4BEF-9629-0146097FC45C")
    static let cmdUUID = CBUUID(string: "36D70001-A25B-40FE-99A0-36453A1D8704")
    static let namesUUID = CBUUID(string: "36D70002-A25B-40FE-99A0-36453A1D8704")
    static let statusUUID = CBUUID(string: "36D70003-A25B-40FE-99A0-36453A1D8704")
    static let switchUUID = CBUUID(string: "36D70006-A25B-40FE-99A0-36453A1D8704")

    @Published var state = "Bluetooth idle"
    @Published var devices: [ControlDevice] = []
    @Published var isScanning = false
    @Published var isConnected = false
    @Published var isBusy = false
    @Published var connectedName = ""
    @Published var selectedBankIndex = 0
    @Published var bank: ControlBank = ControlBank.empty(index: 0)
    @Published var notice: String? = nil
    @Published var noticeIsError = false
    @Published var log: [LogEntry] = []
    @Published var isDirty = false

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var cmdCharacteristic: CBCharacteristic?
    private var notifyCount = 0
    private var pendingConnectID: UUID?

    private var bankNames: [Int: String] = [:]
    /// Every bank the app holds, by index (0...99). Published so the Link
    /// Pedals map can list the saved banks and redraw when one changes.
    @Published private var cache: [Int: ControlBank] = [:]
    private var originalBank: ControlBank?

    /// The saved bank with this index (0...99), if the app holds it.
    func savedBank(_ index: Int) -> ControlBank? { cache[index] }

    /// The numbers (0...99) of all banks the app holds, lowest first.
    var savedBankIndices: [Int] { cache.keys.sorted() }

    private var collectingConfig = false
    private var configBank = 0
    private var configBuffer: [UInt8] = []
    private var configTimer: Timer?
    private var namesRequested = false

    private var uploadQueue: [UInt8] = []
    private var uploadBlockIndex = 0
    private var uploadBlockSize = 200
    private var uploadPending = false

    // MARK: - Restore banks from a backup

    /// True while the app writes banks from a backup folder to the Ampero Control.
    @Published private(set) var isRestoringBanks = false
    @Published private(set) var bankRestoreDone = 0
    @Published private(set) var bankRestoreTotal = 0
    @Published private(set) var bankRestoreMessage = ""
    private var bankRestoreQueue: [ControlBank] = []
    /// True while the upload that runs now belongs to a bank restore.
    private var uploadRestore = false
    private var uploadRestoreIndex = 0

    override init() {
        super.init()
        loadStore()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Saved banks

    /// Banks the app holds (the ones the wizard writes) go in the app's
    /// Application Support folder, so they are still there after a bank switch
    /// or an app restart.
    private struct StoredBanks: Codable {
        var banks: [ControlBank]
        var selected: Int
    }

    private static var storeURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("AmperoDesk", isDirectory: true)
            .appendingPathComponent("control-banks.json")
    }

    /// Put the open bank into the cache and write all banks to disk.
    private func keepOpenBank() {
        cache[bank.index] = bank
        saveStore()
    }

    private func saveStore() {
        let payload = StoredBanks(banks: Array(cache.values).sorted { $0.index < $1.index }, selected: selectedBankIndex)
        do {
            let url = Self.storeURL
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(payload).write(to: url, options: .atomic)
        } catch {
            addLog("INFO", "Banks were not saved to disk: \(error.localizedDescription)")
        }
    }

    private func loadStore() {
        guard let data = try? Data(contentsOf: Self.storeURL),
              let payload = try? JSONDecoder().decode(StoredBanks.self, from: data) else { return }
        for saved in payload.banks where (0..<100).contains(saved.index) {
            cache[saved.index] = saved
        }
        selectedBankIndex = min(max(payload.selected, 0), 99)
        if let cached = cache[selectedBankIndex] {
            bank = cached
            originalBank = cached
        }
    }

    // MARK: - Public actions

    func scan() {
        guard central.state == .poweredOn else {
            state = central.state == .unauthorized ? "Bluetooth permission is off" : "Bluetooth is not ready"
            notice = state
            noticeIsError = true
            return
        }
        devices.removeAll()
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        isScanning = true
        state = "Scanning for Ampero Control…"
        addLog("INFO", "Scan started. Hold FS 2 + 3 on the pedal until the Bluetooth dot flashes.")
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self, self.isScanning else { return }
            self.stopScan()
        }
    }

    func stopScan() {
        if central.state == .poweredOn { central.stopScan() }
        isScanning = false
        if !isConnected { state = devices.isEmpty ? "No devices found" : "Scan finished" }
    }

    func connect(_ device: ControlDevice) {
        stopScan()
        if let current = peripheral { central.cancelPeripheralConnection(current) }
        state = "Connecting to \(device.name)…"
        pendingConnectID = device.id
        if let known = central.retrievePeripherals(withIdentifiers: [device.id]).first {
            connectPeripheral(known)
        } else {
            isScanning = true
            central.scanForPeripherals(withServices: nil, options: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
                guard let self, self.pendingConnectID != nil else { return }
                self.stopScan()
                self.pendingConnectID = nil
                self.state = "Could not find \(device.name) again"
            }
        }
    }

    func disconnect() {
        if let peripheral { central.cancelPeripheralConnection(peripheral) }
        clearConnection()
        state = "Disconnected"
    }

    func selectBank(_ index: Int) {
        let clamped = min(max(index, 0), 99)
        if isDirty {
            // Keep the edits: the next bank switch or app start must find them again.
            cache[bank.index] = bank
        }
        isDirty = false
        selectedBankIndex = clamped
        if let cached = cache[clamped] {
            bank = cached
            originalBank = cached
        } else {
            var empty = ControlBank.empty(index: clamped)
            if let name = bankNames[clamped], !name.isEmpty { empty.name = name }
            bank = empty
            originalBank = nil
        }
        notice = nil
        saveStore()
    }

    func markDirty() {
        if !isDirty { isDirty = true }
    }

    /// Rename the bank that is open (the bank on the Ampero Control page).
    func setBankName(_ name: String) {
        let trimmed = String(name.prefix(16))
        guard bank.name != trimmed else { return }
        var updated = bank
        updated.name = trimmed
        bank = updated
        isDirty = true
        keepOpenBank()
    }

    func revertSelectedBank() {
        if let original = originalBank {
            bank = original
        } else {
            var empty = ControlBank.empty(index: selectedBankIndex)
            if let name = bankNames[selectedBankIndex] { empty.name = name }
            bank = empty
        }
        isDirty = false
        keepOpenBank()
        notice = "Changes reverted"
        noticeIsError = false
    }

    func applyTemplate(_ template: ControlTemplate, route: OutputRoute) {
        var updated = bank
        updated.name = String(template.bankName.prefix(16))
        updated.footswitches = template.build(route).map { config in
            var copy = config
            copy.groupA = copy.groupA.map { $0.clamped() }
            copy.groupB = copy.groupB.map { $0.clamped() }
            return copy
        }
        bank = updated
        isDirty = true
        keepOpenBank()
        notice = "Template applied: \(template.title). Write the bank to save it on the pedal."
        noticeIsError = false
    }

    /// Fill the current bank from the open Ampero II Stomp patch: each of the
    /// four footswitches toggles one effect slot of that patch, and the free
    /// switches (if the patch has fewer than four effects) get Tap tempo and the Tuner.
    func applyPatchMatch(_ match: StompPatchMatch, route: OutputRoute) {
        var updated = bank
        updated.name = match.bankName
        updated.note = match.note
        let configs = match.footswitches(route: route).map { config -> FootswitchConfig in
            var copy = config
            copy.groupA = copy.groupA.map { $0.clamped() }
            copy.groupB = copy.groupB.map { $0.clamped() }
            return copy
        }
        // Only the chosen switches change; a switch left out keeps what the bank had.
        for (index, config) in configs.enumerated() where index < updated.footswitches.count {
            updated.footswitches[index] = config
        }
        bank = updated
        isDirty = true
        keepOpenBank()
        notice = "\(configs.count) switch\(configs.count == 1 ? "" : "es") now match \(match.patchTitle). Write the bank to save it on the Control."
        noticeIsError = false
    }

    // MARK: - Edit a saved bank without opening it

    /// Change saved bank `index` (0...99) in the app without opening it on the
    /// Control page. When it is the open bank, the change shows there too.
    /// The bank is written to disk. Returns false when nothing changed.
    @discardableResult
    func updateBank(_ index: Int, _ change: (inout ControlBank) -> Void) -> Bool {
        let clamped = min(max(index, 0), 99)
        var target: ControlBank
        if clamped == selectedBankIndex {
            target = bank
        } else if let saved = cache[clamped] {
            target = saved
        } else {
            target = ControlBank.empty(index: clamped)
        }
        let before = target
        change(&target)
        target.index = clamped
        guard target != before else { return false }
        cache[clamped] = target
        if clamped == selectedBankIndex {
            bank = target
            isDirty = true
        }
        saveStore()
        return true
    }

    // MARK: - Step on a footswitch from the app

    /// Toggle switches that sent group A and send group B on the next click.
    private var toggleSecond: [Int: Bool] = [:]

    /// The MIDI messages a tap on footswitch `fs` of `bank` sends, as on the
    /// Control: group A; a Toggle switch sends group B on its next tap, a Hold
    /// switch sends group A once (its group B repeats while the switch is held).
    func tapMessages(_ fs: Int, in bank: ControlBank? = nil) -> [[UInt8]] {
        let b = bank ?? self.bank
        guard b.footswitches.indices.contains(fs) else { return [] }
        let config = b.footswitches[fs]
        var group = config.groupA
        if config.mode == .toggle {
            let second = toggleSecond[fs] ?? false
            if second { group = config.groupB }
            toggleSecond[fs] = !second
        }
        return group.map(Self.bytes(for:))
    }

    /// The bytes of one footswitch message (two for a Program Change).
    static func bytes(for action: MidiAction) -> [UInt8] {
        let ch = UInt8(min(max(action.channel, 0), 15))   // Omni (16) goes out on channel 1
        let d1 = UInt8(min(max(action.data1, 0), 127))
        let d2 = UInt8(min(max(action.data2, 0), 127))
        switch action.type {
        case .controlChange: return [0xB0 | ch, d1, d2]
        case .programChange: return [0xC0 | ch, d1]
        case .noteOn: return [0x90 | ch, d1, d2]
        case .noteOff: return [0x80 | ch, d1, d2]
        }
    }

    // MARK: - Footswitch ↔ Stomp effect slot

    /// The Stomp effect slot (0...11, shown as A1...B6) that footswitch `fs`
    /// turns on and off, or nil when the switch sends something else.
    func slot(ofFootswitch fs: Int) -> Int? { slot(ofFootswitch: fs, in: bank) }

    func slot(ofFootswitch fs: Int, in bank: ControlBank) -> Int? {
        guard bank.footswitches.indices.contains(fs) else { return nil }
        for action in bank.footswitches[fs].groupA + bank.footswitches[fs].groupB
            where action.type == .controlChange {
            let index = action.data1 - StompCC.slotBase
            if (0..<12).contains(index) { return index }
        }
        return nil
    }

    /// The output route that footswitch `fs` uses now. nil = the switch is empty.
    private func route(ofFootswitch fs: Int) -> OutputRoute? {
        guard bank.footswitches.indices.contains(fs) else { return nil }
        guard let action = (bank.footswitches[fs].groupA + bank.footswitches[fs].groupB).first else { return nil }
        if action.toMIDI { return .midi }
        if action.toBluetooth { return .bluetooth }
        if action.toUSB { return .usb }
        return nil
    }

    /// Make footswitch `fs` (0...3) of the current bank turn one Stomp effect
    /// slot on and off. The switch toggles: group A sends CC = 127, group B
    /// sends CC = 0. A switch that already toggles this slot is freed first.
    /// The change goes to the bank on the Ampero Control page. Write the bank
    /// there to save it on the pedal.
    func assignFootswitch(_ fs: Int, toSlot slotIndex: Int) {
        guard bank.footswitches.indices.contains(fs), (0..<12).contains(slotIndex) else { return }
        let route = route(ofFootswitch: fs) ?? .midi
        let cc = StompCC.slotBase + slotIndex
        var updated = bank
        for other in updated.footswitches.indices where other != fs {
            if slot(ofFootswitch: other) == slotIndex {
                updated.footswitches[other] = FootswitchConfig()
            }
        }
        updated.footswitches[fs] = FootswitchConfig(mode: .toggle,
                                                    groupA: [ControlTemplate.action(cc, 127, route: route)],
                                                    groupB: [ControlTemplate.action(cc, 0, route: route)])
        bank = updated
        isDirty = true
        keepOpenBank()
        notice = "Footswitch \(fs + 1) now turns \(Self.slotLabel(slotIndex)) on and off. Push the bank to the Ampero Control to save it on the pedal."
        noticeIsError = false
    }

    /// Take the effect slot off footswitch `fs` and leave the switch empty.
    func clearFootswitch(_ fs: Int) {
        guard bank.footswitches.indices.contains(fs) else { return }
        var updated = bank
        updated.footswitches[fs] = FootswitchConfig()
        bank = updated
        isDirty = true
        keepOpenBank()
        notice = "Footswitch \(fs + 1) is empty now. Push the bank to the Ampero Control to save it on the pedal."
        noticeIsError = false
    }

    /// The first Control Change that footswitch `fs` sends, if any. Effect slots
    /// are CC 48–59, looper keys are CC 63 (REC/DUB) and CC 64 (PLAY/STOP).
    func stompCC(ofFootswitch fs: Int) -> (cc: Int, value: Int)? { stompCC(ofFootswitch: fs, in: bank) }

    func stompCC(ofFootswitch fs: Int, in bank: ControlBank) -> (cc: Int, value: Int)? {
        guard bank.footswitches.indices.contains(fs) else { return nil }
        let actions = bank.footswitches[fs].groupA + bank.footswitches[fs].groupB
        guard let action = actions.first(where: { $0.type == .controlChange }) else { return nil }
        return (action.data1, action.data2)
    }

    /// The looper key footswitch `fs` sends, if it sends one of the Stomp looper
    /// messages. REC and DUB share CC 63 = 127, so a switch that records also
    /// overdubs.
    func looperKey(ofFootswitch fs: Int) -> StompLooperKey? { looperKey(ofFootswitch: fs, in: bank) }

    func looperKey(ofFootswitch fs: Int, in bank: ControlBank) -> StompLooperKey? {
        guard let sent = stompCC(ofFootswitch: fs, in: bank) else { return nil }
        if sent.cc == StompCC.looperRec, sent.value == 127 { return .rec }
        if sent.cc == StompCC.looperPlay, sent.value == 127 { return .play }
        if sent.cc == StompCC.looperPlay, sent.value == 0 { return .stop }
        return nil
    }

    /// Make footswitch `fs` send one Stomp CC message (a looper key, for
    /// example). The switch sends it once per press (mode Single). A switch that
    /// already sends the same CC and value is freed first.
    func assignFootswitch(_ fs: Int, cc: Int, value: Int, name: String) {
        guard bank.footswitches.indices.contains(fs) else { return }
        let route = route(ofFootswitch: fs) ?? .midi
        var updated = bank
        for other in updated.footswitches.indices where other != fs {
            if let sent = stompCC(ofFootswitch: other), sent.cc == cc, sent.value == value {
                updated.footswitches[other] = FootswitchConfig()
            }
        }
        updated.footswitches[fs] = ControlTemplate.single(cc, value, route: route)
        bank = updated
        isDirty = true
        keepOpenBank()
        notice = "Footswitch \(fs + 1) now sends \(name) to the Stomp. Push the bank to the Ampero Control to save it on the pedal."
        noticeIsError = false
    }

    /// Make footswitch `fs` load a Stomp patch (0...299): Bank MSB (CC 0) and
    /// then a Program Change, the same pair the app sends for a patch.
    func assignFootswitchPatch(_ fs: Int, patch: Int, name: String) {
        guard bank.footswitches.indices.contains(fs), (0..<300).contains(patch) else { return }
        let route = route(ofFootswitch: fs) ?? .midi
        let msb = patch / 128
        let program = patch % 128
        var updated = bank
        for other in updated.footswitches.indices where other != fs {
            if self.patch(ofFootswitch: other) == patch {
                updated.footswitches[other] = FootswitchConfig()
            }
        }
        updated.footswitches[fs] = FootswitchConfig(mode: .single,
                                                    groupA: [ControlTemplate.action(0, msb, route: route),
                                                             ControlTemplate.program(program, route: route)],
                                                    groupB: [])
        bank = updated
        isDirty = true
        keepOpenBank()
        notice = "Footswitch \(fs + 1) now loads \(name). Push the bank to the Ampero Control to save it on the pedal."
        noticeIsError = false
    }

    /// The Stomp patch (0...299) that footswitch `fs` loads with CC 0 and a
    /// Program Change, or nil when the switch loads no patch.
    func patch(ofFootswitch fs: Int) -> Int? { patch(ofFootswitch: fs, in: bank) }

    func patch(ofFootswitch fs: Int, in bank: ControlBank) -> Int? {
        guard bank.footswitches.indices.contains(fs) else { return nil }
        let actions = bank.footswitches[fs].groupA
        guard let pc = actions.first(where: { $0.type == .programChange }) else { return nil }
        let msb = actions.first(where: { $0.type == .controlChange && $0.data1 == 0 })?.data2 ?? 0
        let value = msb * 128 + pc.data1
        return (0..<300).contains(value) ? value : nil
    }

    /// Make footswitch `fs` toggle one Stomp on/off function (tuner, drum
    /// machine, looper page): group A sends CC = 127, group B sends CC = 0.
    func assignFootswitchToggle(_ fs: Int, cc: Int, name: String) {
        guard bank.footswitches.indices.contains(fs) else { return }
        let route = route(ofFootswitch: fs) ?? .midi
        var updated = bank
        for other in updated.footswitches.indices where other != fs {
            if let sent = stompCC(ofFootswitch: other), sent.cc == cc {
                updated.footswitches[other] = FootswitchConfig()
            }
        }
        updated.footswitches[fs] = ControlTemplate.toggle(cc, route: route)
        bank = updated
        isDirty = true
        keepOpenBank()
        notice = "Footswitch \(fs + 1) now turns \(name) on and off. Push the bank to the Ampero Control to save it on the pedal."
        noticeIsError = false
    }

    /// A switch that sends only one free MIDI message (Single mode), for
    /// another device on the Control's output. It holds no Stomp command.
    /// `channel` is 0...15 (shown as 1...16).
    static func freeConfig(type: MidiActionType = .programChange, channel: Int = 0, data1: Int = 0,
                           data2: Int = 0, route: OutputRoute = .midi) -> FootswitchConfig {
        let action = MidiAction(channel: channel, type: type, data1: data1, data2: data2,
                                toBluetooth: route == .bluetooth, toUSB: route == .usb, toMIDI: route == .midi).clamped()
        return FootswitchConfig(mode: .single, groupA: [action], groupB: [])
    }

    /// Make footswitch `fs` on the open bank send only one free MIDI message
    /// (MIDI only). The message can be changed afterwards in the footswitch editor.
    func assignFootswitchFree(_ fs: Int, type: MidiActionType = .programChange, channel: Int = 0,
                              data1: Int = 0, data2: Int = 0, route: OutputRoute = .midi) {
        guard bank.footswitches.indices.contains(fs) else { return }
        let config = Self.freeConfig(type: type, channel: channel, data1: data1, data2: data2, route: route)
        bank.footswitches[fs] = config
        isDirty = true
        keepOpenBank()
        let sent = config.groupA.first?.summary ?? ""
        notice = "Footswitch \(fs + 1) now sends only \(sent) on the \(route.rawValue). Edit it in the footswitch editor. The Stomp ignores it only when its MIDI input channel or input source is different."
        noticeIsError = false
    }

    /// The footswitch setup for a switch type: switch mode plus its messages.
    /// Used when a message is changed from the map in Link Pedals.
    static func config(cc: Int, on: Int, off: Int, mode: FootswitchMode, route: OutputRoute = .midi, interval: Int = 100) -> FootswitchConfig {
        switch mode {
        case .single:
            return ControlTemplate.single(cc, on, route: route)
        case .toggle:
            return FootswitchConfig(mode: .toggle,
                                    groupA: [ControlTemplate.action(cc, on, route: route)],
                                    groupB: [ControlTemplate.action(cc, off, route: route)])
        case .momentary:
            return FootswitchConfig(mode: .momentary,
                                    groupA: [ControlTemplate.action(cc, on, route: route)],
                                    groupB: [ControlTemplate.action(cc, off, route: route)])
        case .hold:
            var repeatAction = ControlTemplate.action(cc, on, route: route)
            repeatAction.interval = min(max(interval, 1), 5000)
            return FootswitchConfig(mode: .hold,
                                    groupA: [ControlTemplate.action(cc, on, route: route)],
                                    groupB: [repeatAction])
        }
    }

    /// Make footswitch `fs` work as Momentary: group A goes out while the
    /// switch is down, group B when it is let go (for example 127 then 0).
    func assignFootswitchMomentary(_ fs: Int, cc: Int, on: Int, off: Int, name: String) {
        guard bank.footswitches.indices.contains(fs) else { return }
        let route = route(ofFootswitch: fs) ?? .midi
        var updated = bank
        for other in updated.footswitches.indices where other != fs {
            if let sent = stompCC(ofFootswitch: other), sent.cc == cc {
                updated.footswitches[other] = FootswitchConfig()
            }
        }
        updated.footswitches[fs] = FootswitchConfig(mode: .momentary,
                                                    groupA: [ControlTemplate.action(cc, on, route: route)],
                                                    groupB: [ControlTemplate.action(cc, off, route: route)])
        bank = updated
        isDirty = true
        keepOpenBank()
        notice = "Footswitch \(fs + 1) now does \(name) as Momentary (press = \(on), release = \(off) on CC \(cc)). Push the bank to the Ampero Control to save it on the pedal."
        noticeIsError = false
    }

    /// Make footswitch `fs` work as Hold: a quick press sends the message
    /// once, and holding the switch repeats it every `interval` milliseconds.
    func assignFootswitchHold(_ fs: Int, cc: Int, value: Int, name: String, interval: Int = 100) {
        guard bank.footswitches.indices.contains(fs) else { return }
        let route = route(ofFootswitch: fs) ?? .midi
        var updated = bank
        for other in updated.footswitches.indices where other != fs {
            if let sent = stompCC(ofFootswitch: other), sent.cc == cc {
                updated.footswitches[other] = FootswitchConfig()
            }
        }
        var repeatAction = ControlTemplate.action(cc, value, route: route)
        repeatAction.interval = min(max(interval, 1), 5000)
        updated.footswitches[fs] = FootswitchConfig(mode: .hold,
                                                    groupA: [ControlTemplate.action(cc, value, route: route)],
                                                    groupB: [repeatAction])
        bank = updated
        isDirty = true
        keepOpenBank()
        notice = "Footswitch \(fs + 1) now sends \(name) as Hold (press once, hold to repeat). Push the bank to the Ampero Control to save it on the pedal."
        noticeIsError = false
    }

    /// Slot name as it shows on the Stomp: 0...5 = A1...A6, 6...11 = B1...B6.
    static func slotLabel(_ slot: Int) -> String {
        (slot < 6 ? "A" : "B") + "\(slot % 6 + 1)"
    }

    func readSelectedBank() {
        guard isConnected, let cmd = cmdCharacteristic else {
            fail("Connect to the pedal first.")
            return
        }
        guard !isBusy else { return }
        let index = selectedBankIndex
        isBusy = true
        notice = "Reading bank \(index + 1)…"
        noticeIsError = false

        collectingConfig = true
        configBank = index
        configBuffer.removeAll()
        configTimer?.invalidate()
        configTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            guard let self, self.collectingConfig else { return }
            self.collectingConfig = false
            self.isBusy = false
            self.fail("No config data came back for bank \(index + 1). Make sure the pedal is in Pair Mode and no other app is using it.")
        }

        // Read handshake proven on the Ampero Control: bank summary, block descriptor, then dump.
        let bankByte = UInt8(index & 0x7F)
        write([bankByte, 0x06], to: cmd)
        addLog("TX", "Read bank \(index + 1): summary [\(String(format: "%02X %02X", bankByte, 0x06))]")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, self.collectingConfig else { return }
            self.write([bankByte, 0x01, 0x00, 0xD5, 0x01], to: cmd)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { [weak self] in
            guard let self, self.collectingConfig else { return }
            self.write([bankByte, 0x08, 0x01], to: cmd)
            self.addLog("TX", "Read bank \(index + 1): dump [\(String(format: "%02X %02X 01", bankByte, 0x08))]")
        }
    }

    // MARK: - Ask before a bank is written to the Control

    /// A bank write that waits for the user's answer before it goes to the pedal.
    struct PendingWrite: Identifiable {
        let id = UUID()
        let summary: String
        let run: () -> Void
    }

    /// The write that waits now for "fuck, yeah" or "fuck, no".
    @Published var pendingWrite: PendingWrite?
    /// True while a confirmed write goes to the pedal (no second prompt then).
    private var writeConfirmed = false

    /// Ask the user first, then write the open bank to the Ampero Control.
    /// The write replaces that bank on the pedal.
    func confirmWriteSelectedBank() {
        guard isConnected, cmdCharacteristic != nil else {
            fail("Connect to the pedal first.")
            return
        }
        guard !isBusy else { return }
        let name = bank.name.isEmpty ? "No name" : bank.name
        pendingWrite = PendingWrite(summary: "Write bank \(selectedBankIndex + 1) · \(name) to the Ampero Control. This replaces that bank on the pedal.") { [weak self] in
            guard let self else { return }
            self.writeConfirmed = true
            self.writeSelectedBank()
            self.writeConfirmed = false
        }
    }

    /// "fuck, yeah": write the bank that waits now.
    func approvePendingWrite() {
        guard let pending = pendingWrite else { return }
        pendingWrite = nil
        pending.run()
    }

    /// "fuck, no": drop the write that waits now.
    func cancelPendingWrite() {
        pendingWrite = nil
    }

    func writeSelectedBank() {
        guard isConnected, cmdCharacteristic != nil else {
            fail("Connect to the pedal first.")
            return
        }
        guard !isBusy else { return }
        if !writeConfirmed {
            // Nothing is written to the pedal until the user says "fuck, yeah".
            confirmWriteSelectedBank()
            return
        }
        uploadRestore = false
        beginUpload(bank, index: selectedBankIndex)
    }

    /// Write banks from a backup folder back to the same bank numbers on the
    /// Ampero Control, one bank after the other. The caller must ask
    /// "fuck, yeah" / "fuck, no" first.
    @discardableResult
    func startBankRestore(_ banks: [ControlBank]) -> Bool {
        guard isConnected, cmdCharacteristic != nil else {
            bankRestoreMessage = "Connect the Ampero Control first. No bank was written."
            return false
        }
        guard !isBusy, !isRestoringBanks else { return false }
        guard pendingWrite == nil else {
            bankRestoreMessage = "Answer the open question about writing first, then start the restore."
            return false
        }
        let queue = banks.filter { (0..<100).contains($0.index) }.sorted { $0.index < $1.index }
        guard !queue.isEmpty else {
            bankRestoreMessage = "The backup holds no Ampero Control banks."
            return false
        }
        bankRestoreQueue = queue
        bankRestoreDone = 0
        bankRestoreTotal = queue.count
        isRestoringBanks = true
        uploadRestore = true
        uploadRestoreIndex = 0
        bankRestoreMessage = "Writing bank 1 of \(queue.count): bank \(queue[0].index + 1)…"
        addLog("INFO", "Restore Ampero Control banks: \(queue.count) bank\(queue.count == 1 ? "" : "s") from the backup")
        beginUpload(queue[0], index: queue[0].index)
        return true
    }

    /// Stop a running bank restore. Banks written before stay on the pedal.
    func stopBankRestore() {
        guard isRestoringBanks else { return }
        stopBankRestore(message: "Restore stopped. \(bankRestoreDone) of \(bankRestoreTotal) banks were written before you stopped it.")
    }

    private func stopBankRestore(message: String) {
        uploadPending = false
        isBusy = false
        isRestoringBanks = false
        uploadRestore = false
        bankRestoreQueue = []
        bankRestoreMessage = message
        notice = message
        noticeIsError = true
        addLog("INFO", message)
    }

    /// Send `bank` to slot `index` on the Ampero Control. The user has said
    /// "fuck, yeah" already.
    private func beginUpload(_ bank: ControlBank, index: Int) {
        guard isConnected, let cmd = cmdCharacteristic else {
            fail("Connect to the pedal first.")
            return
        }
        guard !isBusy else { return }
        isBusy = true
        notice = "Sending bank \(index + 1)…"
        noticeIsError = false

        let blob = Self.serializeBank(bank)
        uploadQueue = blob
        uploadBlockSize = 200
        uploadBlockIndex = 0
        uploadPending = true

        let total = blob.count
        let head: [UInt8] = [
            UInt8(total & 0xFF), 0,
            UInt8((total >> 8) & 0xFF), UInt8(total & 0xFF),
            UInt8((uploadBlockSize >> 8) & 0xFF), UInt8(uploadBlockSize & 0xFF),
            0, 0
        ]
        // The first byte of the real upload head is the preset number byte. Put the
        // bank index in the trailing slot and keep the size fields intact.
        var headPacket = head
        headPacket[7] = UInt8(index & 0x7F)
        write(headPacket, to: cmd)
        addLog("TX", "Upload head · \(total) bytes · bank \(index + 1) · experimental")
        notice = "Upload started. Write support is experimental; check the pedal after it finishes."

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self, self.uploadPending else { return }
            self.uploadPending = false
            self.isBusy = false
            if self.uploadRestore {
                let number = self.uploadRestoreIndex < self.bankRestoreQueue.count ? self.bankRestoreQueue[self.uploadRestoreIndex].index + 1 : 0
                self.stopBankRestore(message: "The Ampero Control did not answer while writing bank \(number). The restore stopped; the banks written before stay on the pedal.")
            } else {
                self.fail("The pedal did not finish the upload handshake. Write is experimental and may need a firmware capture from your unit.")
            }
        }
    }

    // MARK: - Connection internals

    private func connectPeripheral(_ target: CBPeripheral) {
        peripheral = target
        target.delegate = self
        central.connect(target, options: nil)
    }

    private func clearConnection() {
        peripheral = nil
        cmdCharacteristic = nil
        pendingConnectID = nil
        isConnected = false
        connectedName = ""
        isBusy = false
        collectingConfig = false
        uploadPending = false
        notifyCount = 0
        configTimer?.invalidate()
        configTimer = nil
        if isRestoringBanks {
            stopBankRestore(message: "The restore stopped: the connection to the Ampero Control was lost. \(bankRestoreDone) of \(bankRestoreTotal) banks were written before it stopped.")
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if !isConnected { state = "Bluetooth ready" }
        case .poweredOff:
            clearConnection()
            state = "Bluetooth is off"
        case .unauthorized:
            clearConnection()
            state = "Bluetooth permission is off. Allow Bluetooth for Ampero Desk in System Settings."
        case .unsupported:
            clearConnection()
            state = "This Mac does not support Bluetooth LE"
        default:
            state = "Bluetooth is not ready"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let rawName = peripheral.name ?? advName ?? ""
        let name = rawName.replacingOccurrences(of: "\0", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let hasConfig = services.contains(Self.service1) || services.contains(Self.service2)
        let id = peripheral.identifier

        if pendingConnectID == id {
            stopScan()
            pendingConnectID = nil
            connectPeripheral(peripheral)
            return
        }

        guard !name.isEmpty || hasConfig else { return }
        let lower = name.lowercased()
        let looksAmpero = lower.contains("ampero") || lower.contains("hotone") || lower.contains("control") || lower.contains("foot") || lower.contains("ctrl")
        guard hasConfig || looksAmpero else { return }

        let displayName = name.isEmpty ? "Ampero Control" : name
        let rssiValue = RSSI.intValue
        if let existing = devices.firstIndex(where: { $0.id == id }) {
            let old = devices[existing]
            devices[existing] = ControlDevice(id: id, name: old.name.isEmpty ? displayName : old.name,
                                              rssi: max(old.rssi, rssiValue),
                                              advertisesConfigService: old.advertisesConfigService || hasConfig)
        } else {
            devices.append(ControlDevice(id: id, name: displayName, rssi: rssiValue, advertisesConfigService: hasConfig))
        }
        devices.sort { lhs, rhs in
            if lhs.advertisesConfigService != rhs.advertisesConfigService { return lhs.advertisesConfigService }
            return lhs.rssi > rhs.rssi
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectedName = peripheral.name?.replacingOccurrences(of: "\0", with: "").trimmingCharacters(in: .whitespacesAndNewlines) ?? "Ampero Control"
        if connectedName.isEmpty { connectedName = "Ampero Control" }
        state = "Discovering services on \(connectedName)…"
        addLog("BLE", "Connected. Looking for the configuration service.")
        peripheral.discoverServices([Self.service1, Self.service2])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        clearConnection()
        fail("Connection failed: \(error?.localizedDescription ?? "unknown error")")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        clearConnection()
        state = error == nil ? "Disconnected" : "Connection lost"
        if let error { addLog("BLE", "Disconnected: \(error.localizedDescription)") }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            fail("Service discovery failed: \(error.localizedDescription)")
            return
        }
        let services = peripheral.services ?? []
        let configServices = services.filter { $0.uuid == Self.service1 || $0.uuid == Self.service2 }
        guard !configServices.isEmpty else {
            fail("This device has no Ampero Control configuration service. Put the pedal in Pair Mode (hold FS 2 + 3).")
            central.cancelPeripheralConnection(peripheral)
            return
        }
        for service in configServices {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let error {
            addLog("BLE", "Characteristic discovery failed: \(error.localizedDescription)")
            return
        }
        for characteristic in service.characteristics ?? [] {
            if characteristic.uuid == Self.cmdUUID || (cmdCharacteristic == nil && characteristic.properties.contains(.write)) {
                if service.uuid == Self.service1 || cmdCharacteristic == nil {
                    cmdCharacteristic = characteristic
                }
            }
            if characteristic.properties.contains(.notify) || characteristic.properties.contains(.indicate) {
                peripheral.setNotifyValue(true, for: characteristic)
                notifyCount += 1
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            addLog("BLE", "Could not enable notifications on \(characteristic.uuid.uuidString.prefix(8)): \(error.localizedDescription)")
            return
        }
        guard cmdCharacteristic != nil, !isConnected else { return }
        isConnected = true
        state = "Connected to \(connectedName)"
        notice = nil
        addLog("BLE", "Configuration channel ready. Notifications enabled: \(notifyCount).")
        requestBankNames()
    }

    private func requestBankNames() {
        guard let cmd = cmdCharacteristic, !namesRequested else { return }
        namesRequested = true
        write([0x00, 0x0A], to: cmd)
        addLog("TX", "Request bank names [00 0A]")
        // Newer firmware also accepts the four byte name request.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, let cmd = self.cmdCharacteristic, self.bankNames.isEmpty else { return }
            self.write([0x00, 0x14, 0x00, 0x00], to: cmd)
            self.addLog("TX", "Request bank names [00 14 00 00]")
        }
    }

    // MARK: - Notifications

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value, !data.isEmpty else { return }
        let bytes = [UInt8](data)
        let uuid = characteristic.uuid
        let hex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
        if bytes.count <= 24 { addLog("RX", "\(uuid.uuidString.prefix(8)) · \(hex)") }

        if uuid == Self.statusUUID || uuid == Self.cmdUUID { handleStatus(bytes) }
        if uuid == Self.namesUUID {
            if collectingConfig { handleConfigChunk(bytes) } else { handleNames(bytes) }
        }
    }

    private func handleNames(_ bytes: [UInt8]) {
        // Names packet: [bank, flag, name 16, pad 2]. Flags seen on hardware: 0x00 and 0x03.
        guard bytes.count == 20 else { return }
        let index = Int(bytes[0])
        guard index < 100 else { return }
        let name = Self.decodeString(Array(bytes[2..<18]))
        bankNames[index] = name
        if index == selectedBankIndex, !isDirty {
            bank.name = name
            if originalBank != nil { originalBank?.name = name }
        }
        if let cached = cache[index] {
            var updated = cached
            updated.name = name
            cache[index] = updated
            saveStore()
        }
    }

    private func handleStatus(_ bytes: [UInt8]) {
        // Empty bank: two bytes [bank, 0x09].
        if collectingConfig, bytes.count == 2, bytes[1] == 0x09, Int(bytes[0]) == configBank {
            configBuffer.removeAll()
            finishRead()
            return
        }
        // Current bank name: [0, 0x0B, name 16].
        if bytes.count >= 18, bytes[0] == 0, bytes[1] == 0x0B {
            let name = Self.decodeString(Array(bytes[2..<18]))
            if !name.isEmpty { addLog("BLE", "Active bank on pedal: \(name)") }
        }
        guard uploadPending, bytes.count >= 3 else { return }
        let cmd = bytes[2]
        if cmd == 1 || cmd == 8 { sendNextUploadBlock() }
    }

    private func handleConfigChunk(_ bytes: [UInt8]) {
        configBuffer.append(contentsOf: bytes)
        // The dump can stop after a 200 byte block with no short final packet.
        // Finish when the stream is quiet for 0.5 s.
        configTimer?.invalidate()
        if bytes.count < 20 {
            finishRead()
            return
        }
        configTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            guard let self, self.collectingConfig else { return }
            self.finishRead()
        }
    }

    private func finishRead() {
        configTimer?.invalidate()
        configTimer = nil
        collectingConfig = false
        let index = configBank
        let data = configBuffer
        configBuffer.removeAll()
        var result = Self.parseBankConfig(data, index: index)
        if result.name.isEmpty, let name = bankNames[index], !name.isEmpty { result.name = name }
        result.index = index
        cache[index] = result
        if index == selectedBankIndex {
            bank = result
            originalBank = result
            isDirty = false
        }
        saveStore()
        isBusy = false
        notice = "Bank \(index + 1) read from the pedal (\(data.count) bytes)"
        noticeIsError = false
        addLog("BLE", "Bank \(index + 1) loaded from \(data.count) bytes of config.")
    }

    // MARK: - Upload (experimental)

    /// Bank `position` of the restore is on the pedal now. Keep the app's copy
    /// in step and go on with the next bank.
    private func finishRestoreBank(_ position: Int) {
        guard position < bankRestoreQueue.count else {
            stopBankRestore(message: "Restore stopped.")
            return
        }
        let written = bankRestoreQueue[position]
        cache[written.index] = written
        if written.index == selectedBankIndex {
            bank = written
            originalBank = written
            isDirty = false
        }
        saveStore()
        bankRestoreDone = position + 1
        addLog("BLE", "Restore: bank \(written.index + 1) · \(written.name) sent to the Ampero Control (experimental write).")
        let next = position + 1
        guard next < bankRestoreQueue.count, isRestoringBanks else {
            isRestoringBanks = false
            uploadRestore = false
            bankRestoreQueue = []
            let text = "All \(bankRestoreTotal) bank\(bankRestoreTotal == 1 ? "" : "s") written to the Ampero Control."
            bankRestoreMessage = text
            notice = text + " Write is experimental; press Read from pedal to check."
            noticeIsError = false
            addLog("BLE", text)
            return
        }
        uploadRestoreIndex = next
        bankRestoreMessage = "Writing bank \(next + 1) of \(bankRestoreTotal): bank \(bankRestoreQueue[next].index + 1)…"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.isRestoringBanks, next < self.bankRestoreQueue.count else { return }
            self.beginUpload(self.bankRestoreQueue[next], index: self.bankRestoreQueue[next].index)
        }
    }

    private func sendNextUploadBlock() {
        guard uploadPending, let cmd = cmdCharacteristic else { return }
        let total = uploadQueue.count
        let start = uploadBlockIndex * uploadBlockSize
        guard start < total else {
            uploadPending = false
            isBusy = false
            if uploadRestore {
                finishRestoreBank(uploadRestoreIndex)
            } else {
                isDirty = false
                originalBank = bank
                cache[bank.index] = bank
                saveStore()
                notice = "Upload sequence finished. Write is experimental; press Read from pedal to verify."
                noticeIsError = false
                addLog("BLE", "Upload sequence finished.")
            }
            return
        }
        let end = min(start + uploadBlockSize, total)
        let block = Array(uploadQueue[start..<end])
        let checksum = UInt16(block.reduce(0) { ($0 + Int($1)) & 0xFFFF })
        var packet: [UInt8] = [
            UInt8(uploadBlockIndex & 0xFF),
            4,
            UInt8(((start + 1) >> 8) & 0xFF), UInt8((start + 1) & 0xFF),
            UInt8((uploadBlockSize >> 8) & 0xFF), UInt8(uploadBlockSize & 0xFF),
            UInt8((checksum >> 8) & 0xFF), UInt8(checksum & 0xFF)
        ]
        packet.append(contentsOf: block)
        write(packet, to: cmd)
        uploadBlockIndex += 1
        addLog("TX", "Upload data block \(uploadBlockIndex) · \(block.count) bytes")
    }

    // MARK: - Low level BLE write

    private func write(_ bytes: [UInt8], to characteristic: CBCharacteristic) {
        guard let peripheral else { return }
        // Hardware finding: 36D70001 advertises writeWithoutResponse, but the pedal
        // drops such writes. Always use a write with response.
        let type: CBCharacteristicWriteType = characteristic.properties.contains(.write) ? .withResponse : .withoutResponse
        peripheral.writeValue(Data(bytes), for: characteristic, type: type)
    }

    // MARK: - Bank format helpers

    static func decodeString(_ bytes: [UInt8]) -> String {
        let scalars = bytes.prefix(while: { $0 != 0 }).map { Character(UnicodeScalar($0)) }
        return String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func padded(_ string: String, _ length: Int) -> [UInt8] {
        var out = Array(string.utf8.prefix(length))
        if out.count < length { out.append(contentsOf: Array(repeating: 0, count: length - out.count)) }
        return out
    }

    /// Parses the config blob taken from the Ampero Control.
    /// Layout proven on hardware (bank 0 and bank 1):
    ///   [0]      bank number
    ///   [1..8]   bank name (8 bytes, null padded)
    ///   [9..24]  bank description (16 bytes, null padded)
    ///   [25..29] header: flag, slot count (6), footswitch count (4), CTRL/EXP count (2), pad
    ///   [30...]  slot blocks: 0x10 + 16 byte label + config
    /// MIDI slot config: message(s), where a message is [status, data...] (2 bytes for
    /// PC, 3 for CC/note). Extra messages are separated by 0x01. Then a 10 byte tail:
    /// [01, mode, 01, 0, 0, 0, output mask, 0, 0, 0].
    /// No-MIDI slot config is 9 bytes: [mode, 1, action, 0, 0, target, 0, 0, 0].
    static func parseBankConfig(_ blob: [UInt8], index: Int) -> ControlBank {
        var bank = ControlBank.empty(index: index)
        guard blob.count >= 30 else { return bank }

        bank.name = String(decodeString(Array(blob[1..<9])).prefix(8))
        bank.note = String(decodeString(Array(blob[9..<25])).prefix(16))
        var footswitches: [FootswitchConfig] = []
        var i = 30
        while i < blob.count && footswitches.count < 4 {
            guard blob[i] == 0x10, i + 17 <= blob.count else { i += 1; continue }
            let start = i + 17
            var config = FootswitchConfig()
            var end = start

            if start < blob.count, blob[start] & 0x80 != 0 {
                var messages: [MidiAction] = []
                var j = start
                while j < blob.count, blob[j] & 0x80 != 0 {
                    let status = blob[j]
                    let type: MidiActionType
                    switch status & 0xF0 {
                    case 0x90: type = .noteOn
                    case 0x80: type = .noteOff
                    case 0xC0, 0xD0: type = .programChange
                    default: type = .controlChange
                    }
                    let size = (status & 0xF0) == 0xC0 || (status & 0xF0) == 0xD0 ? 2 : 3
                    guard j + size <= blob.count else { break }
                    messages.append(MidiAction(channel: Int(status & 0x0F), type: type,
                                               data1: Int(blob[j + 1] & 0x7F),
                                               data2: size == 3 ? Int(blob[j + 2] & 0x7F) : 0,
                                               toBluetooth: false, toUSB: false, toMIDI: false))
                    j += size
                    // Extra message: 0x01 separator, then another status byte.
                    if j + 1 < blob.count, blob[j] == 0x01, blob[j + 1] & 0x80 != 0 {
                        j += 1
                    } else {
                        break
                    }
                }
                // Tail: [01, mode, 01, 0, 0, 0, output mask, 0, 0, 0].
                if j + 10 <= blob.count {
                    let route = blob[j + 6]
                    config.mode = blob[j + 1] == 0x05 ? .toggle : .single
                    config.groupA = messages.map { message in
                        var copy = message
                        copy.toBluetooth = route & 0x01 != 0
                        copy.toUSB = route & 0x02 != 0
                        copy.toMIDI = route & 0x04 != 0
                        return copy
                    }
                    end = j + 10
                } else {
                    // Cut off by the 200 byte transfer limit. Keep what we have.
                    config.groupA = messages
                    end = blob.count
                }
            } else if start + 9 <= blob.count {
                end = start + 9
            } else {
                end = blob.count
            }
            footswitches.append(config)
            i = end
        }
        while footswitches.count < 4 { footswitches.append(FootswitchConfig()) }
        bank.footswitches = footswitches
        return bank
    }

    /// Builds a config blob for upload using the same record layout the reader
    /// understands. This is an approximation of the firmware's stored preset.
    static func serializeBank(_ bank: ControlBank) -> [UInt8] {
        var out: [UInt8] = []
        out.append(UInt8(bank.index & 0x7F))
        out.append(contentsOf: padded(bank.name, 24))
        out.append(0x01)
        out.append(6) // total button slots
        out.append(4) // physical buttons
        out.append(2) // expression inputs
        out.append(0)
        for (slot, fs) in bank.footswitches.enumerated() {
            let label = padded("FS\(slot + 1)", 16)
            out.append(0x10)
            out.append(contentsOf: label)
            guard let first = fs.groupA.first else {
                out.append(0x00)
                out.append(0x01)
                out.append(0x00)
                out.append(contentsOf: [UInt8](repeating: 0, count: 6))
                continue
            }
            let status: UInt8
            switch first.type {
            case .controlChange: status = 0xB0
            case .programChange: status = 0xC0
            case .noteOn: status = 0x90
            case .noteOff: status = 0x80
            }
            let channel = UInt8(min(max(first.channel, 0), 15))
            let modes: [FootswitchMode] = [.single, .toggle, .momentary, .hold]
            let modeIndex = UInt8(modes.firstIndex(of: fs.mode) ?? 0)
            let routes = (first.toBluetooth ? 0x01 : 0) | (first.toUSB ? 0x02 : 0) | (first.toMIDI ? 0x04 : 0)
            out.append(contentsOf: [
                status | channel,
                UInt8(first.data1 & 0x7F),
                UInt8(first.data2 & 0x7F),
                modeIndex,
                UInt8(routes),
                0x01,
                0, 0, 0, 0, 0, 0, 0
            ])
        }
        return out
    }

    // MARK: - Utility

    private func fail(_ message: String) {
        notice = message
        noticeIsError = true
        isBusy = false
        addLog("ERR", message)
        if isRestoringBanks {
            stopBankRestore(message: "The restore stopped: \(message) Banks written before stay on the pedal.")
        }
    }

    func addLog(_ direction: String, _ text: String) {
        log.insert(LogEntry(direction: direction, text: text), at: 0)
        if log.count > 200 { log.removeLast(log.count - 200) }
    }
}
