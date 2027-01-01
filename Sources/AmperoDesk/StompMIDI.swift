import Foundation
import CoreMIDI
import Combine

struct MidiEndpoint: Identifiable, Hashable {
    let id: MIDIUniqueID
    let name: String
    let displayName: String
    let isOffline: Bool
}

/// A slot's pedal and its values in the current scene, to put back with Undo.
struct StompSlotSnapshot: Codable, Equatable {
    let code: UInt32?       // nil = the slot is empty
    let category: UInt8?
    let on: Bool
    let values: [Double]    // the 25 values of the current scene
}

/// One undo or redo step in a form that can be written to disk and used again
/// after the app starts.
enum StompEditKind: Codable, Equatable {
    case slotState(index: Int, old: Bool, new: Bool)
    case parameter(index: Int, old: Double, new: Double)
    case slot(slot: Int, old: StompSlotSnapshot, new: StompSlotSnapshot)
    case footswitch(fs: Int, old: UInt8, new: UInt8)

    /// The same step with the "new" side of `other` (a newer edit with the same
    /// key, for example a slider that is still moving). nil when the kinds differ.
    func merged(newFrom other: StompEditKind) -> StompEditKind? {
        switch (self, other) {
        case let (.slotState(i, o, _), .slotState(i2, _, n)) where i == i2: return .slotState(index: i, old: o, new: n)
        case let (.parameter(i, o, _), .parameter(i2, _, n)) where i == i2: return .parameter(index: i, old: o, new: n)
        case let (.slot(s, o, _), .slot(s2, _, n)) where s == s2: return .slot(slot: s, old: o, new: n)
        case let (.footswitch(f, o, _), .footswitch(f2, _, n)) where f == f2: return .footswitch(fs: f, old: o, new: n)
        default: return nil
        }
    }
}

/// One saved undo/redo step. The patch it belongs to is kept in SavedStompHistory.
struct SavedStompStep: Codable, Equatable {
    let key: String
    let title: String
    let edit: StompEditKind
    let time: Date
}

/// The undo and redo list of the Stomp preview edits, as saved on disk
/// (stomp-undo.json). It is put back when the same patch is read again.
struct SavedStompHistory: Codable {
    let patchNumber: Int
    let patchName: String
    let scene: Int
    let undo: [SavedStompStep]
    let redo: [SavedStompStep]
}

/// Sends and receives MIDI on macOS through CoreMIDI (USB MIDI, DIN interfaces and
/// any other MIDI endpoint that macOS knows about).
final class StompMIDI: ObservableObject {
    @Published private(set) var destinations: [MidiEndpoint] = []
    @Published private(set) var sources: [MidiEndpoint] = []
    @Published var selectedDestinationID: MIDIUniqueID? {
        didSet { connectOutput() }
    }
    @Published private(set) var selectedDestinationName = "No device selected"
    @Published private(set) var isOutputConnected = false
    @Published private(set) var incomingCount = 0
    @Published private(set) var lastIncoming = ""
    /// Last short MIDI message that came into the Stomp from another device, for
    /// example the Ampero Control. Echoes of the app's own sends are not kept.
    @Published private(set) var lastInputMessage: [UInt8] = []
    @Published private(set) var lastInputDate = Date.distantPast
    @Published private(set) var currentPresetName = ""
    @Published private(set) var currentPresetNumber: Int?   // 0-based preset index
    @Published private(set) var slotNames: [String?] = Array(repeating: nil, count: 12)
    @Published private(set) var slotCodes: [UInt32?] = Array(repeating: nil, count: 12)
    /// Module (category) byte per chain position from the preset (Catalog index).
    @Published private(set) var slotCategories: [UInt8?] = Array(repeating: nil, count: 12)
    @Published private(set) var slotStates: [Bool] = Array(repeating: false, count: 12)
    @Published private(set) var effectValues: [Double] = Array(repeating: 0, count: 3 * 12 * 25)
    @Published private(set) var currentScene = 0
    @Published private(set) var isTunerOn = false
    /// What the Stomp looper does now. The Stomp does not report this; the app
    /// follows the looper CC messages that it sends and that come in.
    @Published private(set) var looperPhase: LooperPhase = .stopped
    /// Stomp-mode footswitch function codes for FS 1...3 (0xFF = off).
    @Published private(set) var footswitchClick: [UInt8] = [0xFF, 0xFF, 0xFF]
    /// Which chain positions FS 1...3 switch when set to "Ctrl 1".
    @Published private(set) var ctrlTargets: [[Bool]] = Array(repeating: Array(repeating: false, count: 12), count: 3)
    /// One edit in the Stomp edit buffer that can be undone and redone.
    struct EditStep {
        let key: String         // fast changes with the same key count as one step (a slider drag)
        let title: String
        let undo: () -> Void
        var redo: () -> Void
        var time = Date()
        /// The same step as plain data, so it can be saved and used after a restart.
        var saved: StompEditKind
    }
    /// Edits since the patch was loaded or saved, oldest first. They undo one at a time.
    @Published private(set) var undoSteps: [EditStep] = []
    /// Edits that were undone and can be redone, oldest first.
    @Published private(set) var redoSteps: [EditStep] = []
    /// Number of edits made in the app since the patch was loaded or saved.
    var pendingEditCount: Int { undoSteps.count }
    /// Name of the edit that Undo and Redo would revert now.
    var undoTarget: String? { undoSteps.last?.title }
    var redoTarget: String? { redoSteps.last?.title }
    private var sceneOn: [Bool] = Array(repeating: false, count: 3 * 12)
    @Published var log: [LogEntry] = []
    @Published var autoLog = true

    private let presetReader = StompPresetReader()

    // MARK: - Save all patches (backup)

    /// True while the app asks the Stomp for each of its 300 patches in turn.
    @Published private(set) var isBackingUp = false
    /// Patches copied so far, and the total count (300).
    @Published private(set) var backupDone = 0
    @Published private(set) var backupTotal = 300
    @Published private(set) var backupMessage = ""
    /// Patch number the Stomp had before the backup started (0-based).
    private var backupOriginal: Int?
    /// Patch index the backup waits for now.
    private var backupIndex = 0
    private var backupAttempts = 0
    private var backupTimer: DispatchWorkItem?
    private var backupFolder: URL?
    /// Patches with no answer from the Stomp (0-based numbers).
    private var backupMissing: [Int] = []
    /// Called on the main thread when a backup ends (also when it is stopped).
    var onBackupFinished: ((URL, Int, [Int], Bool) -> Void)?

    // MARK: - Restore patches from a backup

    /// True while the app writes patches from a backup folder to the Stomp.
    @Published private(set) var isRestoring = false
    /// Patches written so far, the total count, and what is happening now.
    @Published private(set) var restoreDone = 0
    @Published private(set) var restoreTotal = 0
    @Published private(set) var restoreMessage = ""
    /// Patches the Stomp did not take (0-based numbers).
    @Published private(set) var restoreFailed: [Int] = []
    private var restoreQueue: [(index: Int, raw: [UInt8])] = []
    private var restorePosition = 0
    private var restoreAttempts = 0
    private var restoreFrames: [[UInt8]] = []
    private var restoreFrameIndex = 0
    private var restoreTimer: DispatchWorkItem?
    private var restoreOriginal: Int?
    private var sysexBuffer: [UInt8] = []
    private var receivingSysex = false
    private var rxMessage: [UInt8] = []
    private var receivedBankMSB = 0
    /// Patch number of the patch dump the app waits for (the last patch change it sent).
    private var requestedPatch: Int?
    /// Undo list from the last session, waiting for its patch to be read again.
    private var pendingHistory: SavedStompHistory?
    private var wantsPresetAfterInfo = false
    private var loadAttempts = 0
    private var loadRetry: DispatchWorkItem?
    private var isReloading = false
    private var reloadGeneration = 0
    /// Short messages the app sent in the last second. The Stomp sends them back
    /// on its MIDI output, so the app must not count them as input.
    private var recentSends: [String: Date] = [:]

    private var client = MIDIClientRef()
    private var outputPort = MIDIPortRef()
    private var inputPort = MIDIPortRef()
    private var destinationRefs: [MIDIUniqueID: MIDIEndpointRef] = [:]
    private var sourceRefs: [MIDIUniqueID: MIDIEndpointRef] = [:]
    private var connectedSourceRefs: [MIDIUniqueID: MIDIEndpointRef] = [:]
    private var askedForDestination: MIDIUniqueID?
    private var isStarted = false

    init() {
        loadSavedHistory()
        start()
        refresh()
    }

    deinit {
        if outputPort != 0 { MIDIPortDispose(outputPort) }
        if inputPort != 0 { MIDIPortDispose(inputPort) }
        if client != 0 { MIDIClientDispose(client) }
    }

    func start() {
        guard !isStarted else { return }
        var status = MIDIClientCreateWithBlock("AmperoDesk" as CFString, &client) { [weak self] notification in
            let messageID = notification.pointee.messageID
            if messageID == .msgSetupChanged {
                DispatchQueue.main.async { self?.refresh() }
            }
        }
        guard status == noErr else { addLog("CoreMIDI client error \(status)"); return }

        status = MIDIOutputPortCreate(client, "AmperoDesk Out" as CFString, &outputPort)
        guard status == noErr else { addLog("CoreMIDI output port error \(status)"); return }

        status = MIDIInputPortCreateWithBlock(client, "AmperoDesk In" as CFString, &inputPort) { [weak self] packetList, _ in
            self?.handleIncoming(packetList)
        }
        guard status == noErr else { addLog("CoreMIDI input port error \(status)"); return }
        isStarted = true
    }

    func refresh() {
        guard isStarted else { return }
        var newDestinations: [MidiEndpoint] = []
        var newSources: [MidiEndpoint] = []
        var newDestRefs: [MIDIUniqueID: MIDIEndpointRef] = [:]
        var newSourceRefs: [MIDIUniqueID: MIDIEndpointRef] = [:]

        let destinationCount = MIDIGetNumberOfDestinations()
        for index in 0..<destinationCount {
            let endpoint = MIDIGetDestination(index)
            guard endpoint != 0 else { continue }
            let uniqueID = uniqueID(of: endpoint)
            newDestinations.append(MidiEndpoint(id: uniqueID, name: name(of: endpoint),
                                                displayName: displayName(of: endpoint), isOffline: isOffline(endpoint)))
            newDestRefs[uniqueID] = endpoint
        }

        let sourceCount = MIDIGetNumberOfSources()
        for index in 0..<sourceCount {
            let endpoint = MIDIGetSource(index)
            guard endpoint != 0 else { continue }
            let uniqueID = uniqueID(of: endpoint)
            newSources.append(MidiEndpoint(id: uniqueID, name: name(of: endpoint),
                                           displayName: displayName(of: endpoint), isOffline: isOffline(endpoint)))
            newSourceRefs[uniqueID] = endpoint
        }

        destinationRefs = newDestRefs
        sourceRefs = newSourceRefs
        destinations = newDestinations.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        sources = newSources.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }

        // Keep the selected device if it is still there. Otherwise prefer a Hotone/Ampero port.
        if let selected = selectedDestinationID, let endpoint = destinationRefs[selected] {
            selectedDestinationName = displayName(of: endpoint)
            isOutputConnected = !isOffline(endpoint)
        } else if let preferred = destinations.first(where: { $0.displayName.lowercased().contains("stomp") })
                    ?? destinations.first(where: { endpoint in
            let lower = endpoint.displayName.lowercased()
            // Never pick the Ampero Control (a controller, not the Stomp) for the Stomp page.
            return (lower.contains("ampero") || lower.contains("hotone")) && !lower.contains("control")
        }) {
            selectedDestinationID = preferred.id
            if let endpoint = destinationRefs[preferred.id] {
                selectedDestinationName = displayName(of: endpoint)
                isOutputConnected = !isOffline(endpoint)
            }
        } else if selectedDestinationID != nil {
            selectedDestinationID = nil
            isOutputConnected = false
            selectedDestinationName = "No device selected"
        } else {
            isOutputConnected = false
            selectedDestinationName = destinations.isEmpty ? "No MIDI output found" : "No device selected"
        }
        updateInputConnection()
        if isOutputConnected { askForCurrentPresetIfNeeded() }
    }

    private func connectOutput() {
        guard let id = selectedDestinationID, let endpoint = destinationRefs[id] else {
            isOutputConnected = false
            selectedDestinationName = destinations.isEmpty ? "No MIDI output found" : "No device selected"
            updateInputConnection()
            return
        }
        selectedDestinationName = displayName(of: endpoint)
        // MIDI destinations do not need a port connection. MIDISend writes to them directly.
        isOutputConnected = !isOffline(endpoint)
        updateInputConnection()
        askForCurrentPresetIfNeeded()
    }

    /// Listen to the input that belongs to the selected output device, so replies
    /// from the Stomp (patch name, echoed messages) reach the app.
    private func updateInputConnection() {
        var wanted: MIDIUniqueID?
        if let id = selectedDestinationID, sourceRefs[id] != nil {
            wanted = id
        } else {
            // Destination IDs and source IDs differ. Find the input that belongs
            // to the selected output: same name first (the Stomp has both
            // "Ampero II Stomp Audio"), then a port with "stomp" in the name.
            // Never pick the Ampero Control when the Stomp is selected.
            let destinationName = selectedDestinationID
                .flatMap { id in destinations.first { $0.id == id }?.displayName.lowercased() } ?? ""
            if !destinationName.isEmpty, let same = sources.first(where: { $0.displayName.lowercased() == destinationName }) {
                wanted = same.id
            } else if let stomp = sources.first(where: { $0.displayName.lowercased().contains("stomp") }) {
                wanted = stomp.id
            } else if let preferred = sources.first(where: { endpoint in
                let lower = endpoint.displayName.lowercased()
                return (lower.contains("ampero") || lower.contains("hotone")) && !lower.contains("control")
            }) {
                wanted = preferred.id
            }
        }
        for (id, endpoint) in connectedSourceRefs where id != wanted {
            MIDIPortDisconnectSource(inputPort, endpoint)
            connectedSourceRefs[id] = nil
        }
        if let wanted, connectedSourceRefs[wanted] == nil, let endpoint = sourceRefs[wanted] {
            if MIDIPortConnectSource(inputPort, endpoint, nil) == noErr {
                connectedSourceRefs[wanted] = endpoint
            }
        }
    }

    private func clearPresetDetails() {
        slotNames = Array(repeating: nil, count: 12)
        slotCodes = Array(repeating: nil, count: 12)
        slotCategories = Array(repeating: nil, count: 12)
        slotStates = Array(repeating: false, count: 12)
        effectValues = Array(repeating: 0, count: 3 * 12 * 25)
        sceneOn = Array(repeating: false, count: 3 * 12)
        footswitchClick = [0xFF, 0xFF, 0xFF]
        ctrlTargets = Array(repeating: Array(repeating: false, count: 12), count: 3)
    }

    /// Switch the scene the app shows values for. Scenes are 0-based here.
    func selectScene(_ scene: Int) {
        currentScene = min(max(scene, 0), 2)
        slotStates = (0..<12).map { sceneOn[currentScene * 12 + $0] }
    }

    /// Turn a chain slot on or off (CC 48...59).
    func toggleSlot(_ index: Int) {
        guard (0..<12).contains(index), slotStates.indices.contains(index) else { return }
        let old = slotStates[index]
        let new = !old
        let title = "Slot \(slotLabel(index)) \(new ? "on" : "off")"
        applySlotState(index, new, label: title)
        record("state\(index)", title, .slotState(index: index, old: old, new: new))
    }

    private func applySlotState(_ index: Int, _ on: Bool, label: String) {
        guard slotStates.indices.contains(index) else { return }
        slotStates[index] = on
        sendCC(StompCC.slotBase + index, on ? 127 : 0, label: label)
    }

    func parameterValue(slot: Int, param: Int) -> Double {
        let index = valueIndex(slot: slot, param: param)
        return effectValues.indices.contains(index) ? effectValues[index] : 0
    }

    /// Change one effect parameter on the Stomp (current scene). The sound changes at once (preview).
    func setEffectParameter(slot: Int, param: Int, value: Double, label: String) {
        let index = valueIndex(slot: slot, param: param)
        guard effectValues.indices.contains(index), effectValues[index] != value else { return }
        let old = effectValues[index]
        applyParameter(index, value: value, label: label)
        record("param\(index)", label, .parameter(index: index, old: old, new: value))
    }

    /// Put one value into the app's copy of the patch and send it to the Stomp.
    private func applyParameter(_ index: Int, value: Double, label: String) {
        guard effectValues.indices.contains(index) else { return }
        effectValues[index] = value
        let inScene = index % 300
        sendParameterValue(slot: inScene / 25, param: inScene % 25, value: value, label: label)
    }

    private func sendParameterValue(slot: Int, param: Int, value: Double, label: String) {
        guard isOutputConnected else {
            addLog("No MIDI output selected")
            return
        }
        var payload: [UInt8] = []
        let s = UInt16(min(max(slot, 0), 11))
        let p = UInt16(min(max(param, 0), 24))
        payload.append(UInt8(s & 0xFF)); payload.append(UInt8(s >> 8))
        payload.append(UInt8(p & 0xFF)); payload.append(UInt8(p >> 8))
        let bits = Float(value).bitPattern
        payload.append(UInt8(bits & 0xFF)); payload.append(UInt8((bits >> 8) & 0xFF))
        payload.append(UInt8((bits >> 16) & 0xFF)); payload.append(UInt8((bits >> 24) & 0xFF))
        sendEditCommand(0x01040003, payload: payload, label: label)
    }

    private func valueIndex(slot: Int, param: Int) -> Int {
        (currentScene * 12 + slot) * 25 + param
    }

    private func slotLabel(_ index: Int) -> String {
        (index < 6 ? "A" : "B") + "\(index % 6 + 1)"
    }

    private func patchLabel(_ zeroBased: Int) -> String {
        String(format: "P%02d-%d", zeroBased / 3, zeroBased % 3 + 1)
    }

    // MARK: - Undo and redo (preview edits only)

    /// Add an edit to the undo history. Fast changes with the same key (a slider
    /// drag, a run of taps) become one step. A new edit drops the redo history.
    /// The list is written to disk, so it is still there after a restart.
    private func record(_ key: String, _ title: String, _ edit: StompEditKind) {
        redoSteps = []
        let now = Date()
        if var last = undoSteps.last, last.key == key, now.timeIntervalSince(last.time) < 1.5,
           let merged = last.saved.merged(newFrom: edit) {
            last.redo = { [weak self] in self?.apply(merged, undo: false, title: title) }
            last.saved = merged
            last.time = now
            undoSteps[undoSteps.count - 1] = last
        } else {
            undoSteps.append(makeStep(key: key, title: title, edit: edit, time: now))
        }
        saveHistory()
    }

    /// A live undo step: the closures send the old (Undo) or new (Redo) side of
    /// the edit to the Stomp. The same step is kept as data in `saved`.
    private func makeStep(key: String, title: String, edit: StompEditKind, time: Date) -> EditStep {
        EditStep(key: key, title: title,
                 undo: { [weak self] in self?.apply(edit, undo: true, title: title) },
                 redo: { [weak self] in self?.apply(edit, undo: false, title: title) },
                 time: time, saved: edit)
    }

    /// Send the old (undo = true) or new (undo = false) side of one edit to the
    /// Stomp. Preview only: nothing is stored in the patch on the pedal.
    private func apply(_ edit: StompEditKind, undo: Bool, title: String) {
        let label = "\(undo ? "Undo" : "Redo"): \(title)"
        switch edit {
        case .slotState(let index, let old, let new):
            applySlotState(index, undo ? old : new, label: label)
        case .parameter(let index, let old, let new):
            applyParameter(index, value: undo ? old : new, label: label)
        case .slot(let slot, let old, let new):
            restoreSlot(slot, undo ? old : new, label: label)
        case .footswitch(let fs, let old, let new):
            _ = applyFootswitchClick(fs, undo ? old : new, label: label)
        }
    }

    /// Undo the last edit. Preview only: nothing is stored on the pedal.
    func undoEdit() {
        guard let step = undoSteps.popLast() else { return }
        redoSteps.append(step)
        saveHistory()
        step.undo()
    }

    /// Do the last undone edit again. Preview only: nothing is stored on the pedal.
    func redoEdit() {
        guard var step = redoSteps.popLast() else { return }
        step.time = .distantPast   // a redo step never joins the next edit
        undoSteps.append(step)
        saveHistory()
        step.redo()
    }

    /// Put every value changed since the patch was loaded back to what it was.
    func discardPendingEdits() {
        while let step = undoSteps.popLast() { step.undo() }
        redoSteps = []
        saveHistory()
    }

    /// Drop the history after the patch was saved or another patch was loaded.
    private func clearEditHistory() {
        undoSteps = []
        redoSteps = []
        pendingHistory = nil
        deleteHistoryFile()
    }

    // MARK: - Saved undo list (stomp-undo.json)

    private static var historyURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("AmperoDesk", isDirectory: true)
            .appendingPathComponent("stomp-undo.json")
    }

    /// Write the undo and redo list of the open patch to disk. An empty list
    /// removes the file.
    private func saveHistory() {
        guard !(undoSteps.isEmpty && redoSteps.isEmpty) else {
            deleteHistoryFile()
            return
        }
        guard let number = currentPresetNumber else { return }
        let saved = SavedStompHistory(patchNumber: number, patchName: currentPresetName, scene: currentScene,
                                      undo: undoSteps.map { SavedStompStep(key: $0.key, title: $0.title, edit: $0.saved, time: $0.time) },
                                      redo: redoSteps.map { SavedStompStep(key: $0.key, title: $0.title, edit: $0.saved, time: $0.time) })
        do {
            let url = Self.historyURL
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(saved).write(to: url, options: .atomic)
        } catch {
            addLog("INFO", "The undo list was not saved to disk: \(error.localizedDescription)")
        }
    }

    /// Read the undo list of the last session. It is put back when its patch is
    /// read from the Stomp again (`handlePresetArrived`).
    private func loadSavedHistory() {
        guard let data = try? Data(contentsOf: Self.historyURL),
              let saved = try? JSONDecoder().decode(SavedStompHistory.self, from: data) else { return }
        guard (0..<300).contains(saved.patchNumber), !(saved.undo.isEmpty && saved.redo.isEmpty) else {
            deleteHistoryFile()
            return
        }
        pendingHistory = saved
    }

    private func deleteHistoryFile() {
        try? FileManager.default.removeItem(at: Self.historyURL)
    }

    /// A patch dump arrived from the Stomp. Put the saved undo list back when the
    /// dump is the patch it belongs to (same number and same name); otherwise
    /// drop the old list.
    private func handlePresetArrived(_ preset: StompPresetInfo, patch arrivedPatch: Int?) {
        if let pending = pendingHistory {
            if arrivedPatch == pending.patchNumber, preset.name == pending.patchName {
                pendingHistory = nil
                undoSteps = pending.undo.map { makeStep(key: $0.key, title: $0.title, edit: $0.edit, time: $0.time) }
                redoSteps = pending.redo.map { makeStep(key: $0.key, title: $0.title, edit: $0.edit, time: $0.time) }
                if !undoSteps.isEmpty || !redoSteps.isEmpty {
                    addLog("INFO", "Undo list restored from the last session: \(undoSteps.count) change\(undoSteps.count == 1 ? "" : "s") to undo, \(redoSteps.count) to redo.")
                }
                saveHistory()
                return
            }
            if arrivedPatch == pending.patchNumber {
                // Same patch number, but the pedal holds another patch: the saved list is stale.
                pendingHistory = nil
                deleteHistoryFile()
                undoSteps = []
                redoSteps = []
                return
            }
            // Another patch arrived (for example the neighbour patch while the
            // app steps back to the current patch). Keep the saved list and wait.
            return
        }
        clearEditHistory()
    }

    // MARK: - FX chain slots

    /// Put another pedal of the same family into a slot. This changes the edit
    /// buffer only (preview): the sound changes at once, and the patch on the
    /// pedal stays as it was until Save patch. Nothing is erased.
    @discardableResult
    func replaceSlotEffect(slot: Int, with effect: StompEffect) -> Bool {
        guard (0..<12).contains(slot) else { return false }
        guard let category = StompEffectLibrary.category(forModule: effect.module) else {
            addLog("The app has no category for \(effect.module) pedals yet. Nothing was sent.")
            return false
        }
        // A pedal put into an empty slot starts ON.
        let wasEmpty = !(slotCodes.indices.contains(slot) && slotCodes[slot] != nil)
        let on = wasEmpty || !slotStates.indices.contains(slot) ? true : slotStates[slot]
        let old = snapshotSlot(slot)
        let title = "Change \(slotLabel(slot)) to \(effect.name)"
        guard applySlotAlgorithm(slot: slot, category: category, code: effect.code, on: on, name: effect.name,
                                 label: "\(title) (preview)") else { return false }
        let new = snapshotSlot(slot)
        record(UUID().uuidString, title, .slot(slot: slot, old: old, new: new))
        return true
    }

    /// Make an FX slot empty. This changes the edit buffer only (preview): the
    /// sound changes at once, and the patch on the pedal keeps the pedal until
    /// Save patch.
    @discardableResult
    func clearSlot(_ slot: Int) -> Bool {
        guard (0..<12).contains(slot) else { return false }
        let old = snapshotSlot(slot)
        let title = "Make \(slotLabel(slot)) empty"
        guard applySlotAlgorithm(slot: slot, category: 0xFF, code: 0xFFFFFFFF, on: false, name: nil,
                                 label: "\(title) (preview)") else { return false }
        let empty = snapshotSlot(slot)
        record(UUID().uuidString, title, .slot(slot: slot, old: old, new: empty))
        return true
    }

    // MARK: - Stomp footswitch functions (patch edit buffer)

    /// Set what Stomp footswitch `fs` (0...2) does in this patch: the Hotone
    /// edit command 0x01030001 with the click codes of FS 1...3 (u8 fs_func[3]).
    /// This changes the edit buffer only (preview): the patch on the pedal keeps
    /// the old switch until Save patch. Undo puts the old function back.
    @discardableResult
    func setFootswitchClick(_ fs: Int, to code: UInt8, name: String) -> Bool {
        guard (0..<3).contains(fs), footswitchClick.indices.contains(fs) else { return false }
        let old = footswitchClick[fs]
        guard old != code else { return false }
        let title = "FS \(fs + 1): \(name)"
        guard applyFootswitchClick(fs, code, label: "\(title) (preview)") else { return false }
        record(UUID().uuidString, title, .footswitch(fs: fs, old: old, new: code))
        return true
    }

    /// Put one click code into the app's copy of the patch and send all three
    /// click codes to the Stomp. 0xFF = no function.
    @discardableResult
    private func applyFootswitchClick(_ fs: Int, _ code: UInt8, label: String) -> Bool {
        guard isOutputConnected else {
            addLog("No MIDI output selected")
            return false
        }
        guard (0..<3).contains(fs), footswitchClick.indices.contains(fs) else { return false }
        footswitchClick[fs] = code
        sendEditCommand(0x01030001, payload: footswitchClick, label: label)
        return true
    }

    /// A slot's pedal and its values in the current scene, to put back with Undo.
    private func snapshotSlot(_ slot: Int) -> StompSlotSnapshot {
        let values = (0..<25).map { param -> Double in
            let index = valueIndex(slot: slot, param: param)
            return effectValues.indices.contains(index) ? effectValues[index] : 0
        }
        return StompSlotSnapshot(code: slotCodes.indices.contains(slot) ? slotCodes[slot] : nil,
                                 category: slotCategories.indices.contains(slot) ? slotCategories[slot] : nil,
                                 on: slotStates.indices.contains(slot) ? slotStates[slot] : false,
                                 values: values)
    }

    /// Put a slot's pedal back with that pedal's values in the current scene.
    private func restoreSlot(_ slot: Int, _ snapshot: StompSlotSnapshot, label: String) {
        guard let code = snapshot.code, let category = snapshot.category else {
            applySlotAlgorithm(slot: slot, category: 0xFF, code: 0xFFFFFFFF, on: false, name: nil, label: label)
            return
        }
        let effect = StompEffectLibrary.effect(code: code)
        guard applySlotAlgorithm(slot: slot, category: category, code: code, on: snapshot.on, name: effect?.name, label: label) else { return }
        // That command resets the slot's values in all scenes, so the current
        // scene's values follow (the other scenes keep the defaults).
        for param in 0..<25 {
            let index = valueIndex(slot: slot, param: param)
            guard effectValues.indices.contains(index) else { continue }
            let value = snapshot.values[param]
            effectValues[index] = value
            if value != (effect?.params.first { $0.id == param }?.defaultValue ?? 0) {
                sendParameterValue(slot: slot, param: param, value: value, label: "\(label) · value put back")
            }
        }
    }

    /// Send the Hotone edit command 0x01040002 for a slot: u8 slot, u8 category,
    /// u32 alg code, u8 on. Category 0xFF and code 0xFFFFFFFF make it empty.
    /// The Stomp sets the slot's values to the defaults of the new pedal in all
    /// scenes (zero for an empty slot), so the app shows the same.
    @discardableResult
    private func applySlotAlgorithm(slot: Int, category: UInt8, code: UInt32, on: Bool, name: String?, label: String) -> Bool {
        guard isOutputConnected else {
            addLog("No MIDI output selected")
            return false
        }
        guard (0..<12).contains(slot) else { return false }
        var payload: [UInt8] = [UInt8(slot), category]
        for shift in stride(from: 0, through: 24, by: 8) { payload.append(UInt8((code >> UInt32(shift)) & 0xFF)) }
        let empty = code == 0xFFFFFFFF
        payload.append(on && !empty ? 1 : 0)
        sendEditCommand(0x01040002, payload: payload, label: label)
        if slotStates.indices.contains(slot) { slotStates[slot] = on && !empty }
        slotCodes[slot] = empty ? nil : code
        slotNames[slot] = empty ? nil : name
        slotCategories[slot] = empty ? nil : category
        let effect = empty ? nil : StompEffectLibrary.effect(code: code)
        for scene in 0..<3 {
            for param in 0..<25 {
                let index = valueIndex(slot: slot, param: param) + scene * 300
                if effectValues.indices.contains(index) {
                    effectValues[index] = effect?.params.first { $0.id == param }?.defaultValue ?? 0
                }
            }
        }
        return true
    }

    // MARK: - Save all Stomp patches (backup)

    /// Ask the Stomp for every stored patch (300) and write each one into
    /// `folder` as `patches/P05-1.raw` (the patch data the Stomp sends over
    /// USB MIDI). The Stomp sends a patch only when it loads it, so the app
    /// switches through all patches and then goes back to the patch that was
    /// loaded. This only reads: nothing is saved or changed on the pedal.
    @discardableResult
    func startStompBackup(to folder: URL) -> Bool {
        guard isOutputConnected else {
            backupMessage = "Connect the Ampero II Stomp with USB first. Nothing was saved."
            return false
        }
        guard !isBackingUp else { return false }
        guard pendingEditCount == 0 else {
            backupMessage = "Save or cancel your changes first. The backup reloads every patch and drops unsaved edits."
            return false
        }
        guard pendingSend == nil else {
            backupMessage = "Answer the open question about saving first, then start the backup."
            return false
        }
        guard let original = currentPresetNumber else {
            backupMessage = "Read the current patch first (Read name or Read patch on the Stomp page)."
            return false
        }
        let patches = folder.appendingPathComponent("patches", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: patches, withIntermediateDirectories: true)
        } catch {
            backupMessage = "Could not make the backup folder: \(error.localizedDescription)"
            return false
        }
        cancelLoadRetry()
        backupFolder = folder
        backupOriginal = original
        backupIndex = 0
        backupAttempts = 0
        backupMissing = []
        backupDone = 0
        backupTotal = 300
        isBackingUp = true
        isReloading = true   // the app's own stepping: no info queries, no UI jumps
        backupMessage = "Reading patch 1 of 300…"
        addLog("Backup", "Save all Stomp patches: start at patch 1 of 300 → \(folder.path)")
        sendPatchChange(0)
        scheduleBackupTimeout()
        return true
    }

    /// Stop a running backup and put the Stomp back on the patch it had.
    func cancelStompBackup() {
        guard isBackingUp else { return }
        finishBackup(stopped: true)
    }

    private func scheduleBackupTimeout() {
        backupTimer?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isBackingUp else { return }
            self.backupAttempts += 1
            if self.backupAttempts < 2 {
                self.sendPatchChange(self.backupIndex)
                self.scheduleBackupTimeout()
            } else {
                self.backupMissing.append(self.backupIndex)
                self.addLog("Backup", "No patch data for \(self.patchLabel(self.backupIndex)). Skipped.")
                self.backupIndex += 1
                self.backupAttempts = 0
                self.backupNext()
            }
        }
        backupTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0, execute: work)
    }

    private func backupReceived(_ preset: StompPresetInfo, raw: [UInt8]) {
        backupTimer?.cancel()
        backupTimer = nil
        guard isBackingUp, let folder = backupFolder else { return }
        let file = folder.appendingPathComponent("patches").appendingPathComponent("\(patchLabel(backupIndex)).raw")
        var saved = true
        do {
            try Data(raw).write(to: file, options: .atomic)
        } catch {
            saved = false
            addLog("Backup", "Could not write \(file.lastPathComponent): \(error.localizedDescription)")
        }
        if saved { backupDone += 1 } else { backupMissing.append(backupIndex) }
        backupIndex += 1
        backupAttempts = 0
        backupNext()
    }

    private func backupNext() {
        guard isBackingUp else { return }
        if backupIndex >= backupTotal {
            finishBackup(stopped: false)
            return
        }
        backupMessage = "Reading patch \(backupIndex + 1) of \(backupTotal)…"
        backupAttempts = 0
        sendPatchChange(backupIndex)
        scheduleBackupTimeout()
    }

    private func finishBackup(stopped: Bool) {
        backupTimer?.cancel()
        backupTimer = nil
        let saved = backupDone
        let missing = backupMissing
        let folder = backupFolder
        let original = backupOriginal
        isBackingUp = false
        // Go back to the patch the Stomp had before the backup.
        if let original {
            sendPatchChange(original)
            currentPresetNumber = original
        }
        isReloading = false
        backupOriginal = nil
        backupFolder = nil
        if let original {
            sendInfoQuery()
            if original >= 0 { reloadCurrentPatch() }
            waitForPreset()
        }
        let text = stopped
            ? "Backup stopped. \(saved) of 300 patches were saved before you stopped it."
            : (missing.isEmpty
               ? "All 300 patches saved."
               : "\(saved) of 300 patches saved. \(missing.count) patches gave no answer and were skipped.")
        backupMessage = text
        addLog("Backup", stopped ? "Stopped: \(saved) patches saved." : text)
        if let folder { onBackupFinished?(folder, saved, missing, stopped) }
    }

    // MARK: - Restore Stomp patches from a backup folder

    /// Write patches from a backup folder back to the same slots on the Stomp.
    /// Each patch uses the imported preset command 0x01000001 (`u32 patch` +
    /// the patch data, the same bytes the backup saved). The Stomp answers with
    /// 0x06000000. The caller must ask "fuck, yeah" / "fuck, no" first.
    @discardableResult
    func startStompRestore(patches: [(index: Int, raw: [UInt8])]) -> Bool {
        guard isOutputConnected else {
            restoreMessage = "Connect the Ampero II Stomp with USB first. Nothing was written."
            return false
        }
        guard !isRestoring, !isBackingUp else { return false }
        guard pendingEditCount == 0 else {
            restoreMessage = "Save or cancel your changes first. Restoring patches reloads the current patch and drops unsaved edits."
            return false
        }
        guard pendingSend == nil else {
            restoreMessage = "Answer the open question about saving first, then start the restore."
            return false
        }
        guard !namUploading else {
            restoreMessage = "Wait for the NAM upload to finish first, then start the restore."
            return false
        }
        guard let original = currentPresetNumber else {
            restoreMessage = "Read the current patch first (Read name or Read patch on the Stomp page)."
            return false
        }
        var seen = Set<Int>()
        let queue: [(index: Int, raw: [UInt8])] = patches
            .filter { (0..<300).contains($0.index) && $0.raw.count == 5068 }
            .sorted { $0.index < $1.index }
            .filter { seen.insert($0.index).inserted }
        guard !queue.isEmpty else {
            restoreMessage = "The backup holds no usable Stomp patch files."
            return false
        }
        cancelLoadRetry()
        restoreQueue = queue
        restoreOriginal = original
        restorePosition = 0
        restoreAttempts = 0
        restoreDone = 0
        restoreTotal = queue.count
        restoreFailed = []
        isRestoring = true
        isReloading = true   // the app's own writing: no info queries, no UI jumps
        addLog("Restore", "Restore Stomp patches from the backup: \(queue.count) patch\(queue.count == 1 ? "" : "es")")
        sendRestorePatch()
        return true
    }

    /// Stop a running restore and put the Stomp back on the patch it had.
    func cancelStompRestore() {
        guard isRestoring else { return }
        finishRestore(stopped: true)
    }

    /// The Stomp answered the imported patch (0x06000000). One patch is in
    /// flight at a time, so the answer belongs to the patch we wait on.
    private func restoreAck(ok: Bool, number: Int?) {
        guard isRestoring, restorePosition < restoreQueue.count else { return }
        let item = restoreQueue[restorePosition]
        restoreTimer?.cancel()
        restoreTimer = nil
        if ok {
            restoreDone += 1
            let echoed = number.map { " (the Stomp reports patch \($0))" } ?? ""
            addLog("Restore", "Patch \(patchLabel(item.index)) written to the Stomp.\(echoed)")
        } else {
            restoreFailed.append(item.index)
            addLog("Restore", "Patch \(patchLabel(item.index)): the Stomp did not accept the data. Skipped.")
        }
        restorePosition += 1
        restoreAttempts = 0
        sendRestorePatch()
    }

    private func sendRestorePatch() {
        guard isRestoring else { return }
        guard restorePosition < restoreQueue.count else {
            finishRestore(stopped: false)
            return
        }
        let item = restoreQueue[restorePosition]
        restoreMessage = "Writing patch \(restorePosition + 1) of \(restoreTotal): \(patchLabel(item.index))…"
        var payload = le32(UInt32(item.index))
        payload.append(contentsOf: item.raw)
        restoreFrames = vendorFrames(cmd: 0x01000001, payload: payload)
        restoreFrameIndex = 0
        if restoreAttempts == 0 {
            addLog("Restore", "Send patch \(patchLabel(item.index)) to the Stomp")
        }
        sendNextRestoreFrame()
        scheduleRestoreTimeout()
    }

    private func sendNextRestoreFrame() {
        guard isRestoring else { return }
        if restoreFrameIndex >= restoreFrames.count {
            restoreMessage = "Waiting for the Stomp to confirm patch \(restorePosition + 1) of \(restoreTotal)…"
            return
        }
        let label = "Restore \(patchLabel(restoreQueue[restorePosition].index)) \(restoreFrameIndex + 1)/\(restoreFrames.count)"
        _ = sendRaw(restoreFrames[restoreFrameIndex], label: label, log: false)
        restoreFrameIndex += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.008) { [weak self] in self?.sendNextRestoreFrame() }
    }

    private func scheduleRestoreTimeout() {
        restoreTimer?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isRestoring, self.restorePosition < self.restoreQueue.count else { return }
            let item = self.restoreQueue[self.restorePosition]
            self.restoreAttempts += 1
            if self.restoreAttempts < 2 {
                self.addLog("Restore", "No answer for \(self.patchLabel(item.index)). Sending it again.")
                self.sendRestorePatch()
            } else {
                self.restoreFailed.append(item.index)
                self.addLog("Restore", "No answer for \(self.patchLabel(item.index)). Skipped.")
                self.restorePosition += 1
                self.restoreAttempts = 0
                self.sendRestorePatch()
            }
        }
        restoreTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: work)
    }

    private func finishRestore(stopped: Bool = false, refusal: String? = nil) {
        restoreTimer?.cancel()
        restoreTimer = nil
        isRestoring = false
        restoreFrames = []
        let done = restoreDone
        let total = restoreTotal
        let failed = restoreFailed
        let original = restoreOriginal
        restoreOriginal = nil
        isReloading = false
        // Go back to the patch the Stomp had before the restore and read it
        // again: if the restore replaced it, the app now shows the new data.
        if let original {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self else { return }
                self.sendPatchChange(original)
                self.currentPresetNumber = original
                self.sendInfoQuery()
                self.reloadCurrentPatch()
                self.waitForPreset()
            }
        }
        let text: String
        if let refusal {
            text = "\(refusal) \(done) of \(total) patches were written before it stopped."
        } else if stopped {
            text = "Restore stopped. \(done) of \(total) patches were written before you stopped it."
        } else if failed.isEmpty {
            text = "All \(total) patches written to the Stomp."
        } else {
            text = "\(done) of \(total) patches written to the Stomp. \(failed.count) patch\(failed.count == 1 ? "" : "es") did not answer and were skipped."
        }
        restoreMessage = text
        addLog("Restore", text)
    }

    /// Store the edit buffer in the patch slot on the Stomp (save preset).
    @discardableResult
    func saveCurrentPatch() -> Bool {
        guard isOutputConnected else {
            addLog("No MIDI output selected")
            return false
        }
        guard let number = currentPresetNumber else {
            addLog("No patch number yet. Read the patch first.")
            return false
        }
        let name = currentPresetName.isEmpty ? "Patch" : currentPresetName
        var payload: [UInt8] = []
        for shift in stride(from: 0, through: 24, by: 8) { payload.append(UInt8((UInt32(number) >> UInt32(shift)) & 0xFF)) }
        var nameBytes = Array(name.utf8.prefix(16))
        nameBytes.append(0)
        while nameBytes.count < 17 { nameBytes.append(0) }
        payload.append(contentsOf: nameBytes)
        clearEditHistory()
        let label = "Save patch \(patchLabel(number)) \"\(name)\""
        confirmGroup(label) {
            sendEditCommand(0x05000000, payload: payload, label: label)
        }
        // Read the patch back so the app shows what the Stomp stored.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.requestCurrentPreset()
        }
        return true
    }

    /// Old Ampero II protocol: F0 21 25 4D 50 00 00 | cs | kind | total | offset | nibbles | F7
    /// Stream = u32 cmd, u32 length of the LZO stream, LZO1X stream.
    private func sendEditCommand(_ cmd: UInt32, payload: [UInt8], label: String) {
        // Literal-only LZO1X stream: header byte, data, end marker. Enough for 1...30 bytes.
        let lzo: [UInt8] = [UInt8(17 + payload.count)] + payload + [0x11, 0x00, 0x00]
        var stream: [UInt8] = []
        for shift in stride(from: 0, through: 24, by: 8) { stream.append(UInt8((cmd >> UInt32(shift)) & 0xFF)) }
        for shift in stride(from: 0, through: 24, by: 8) { stream.append(UInt8((UInt32(lzo.count) >> UInt32(shift)) & 0xFF)) }
        stream.append(contentsOf: lzo)
        var nibbles: [UInt8] = []
        for byte in stream {
            nibbles.append(byte >> 4)
            nibbles.append(byte & 0x0F)
        }
        let checksum = nibbles.reduce(0) { ($0 + Int($1)) & 0x7F }
        let total = stream.count
        var frame: [UInt8] = [0xF0, 0x21, 0x25, 0x4D, 0x50, 0x00, 0x00,
                              UInt8(checksum), 0x12,
                              UInt8(total & 0x7F), UInt8(total >> 7), 0x00, 0x00]
        frame.append(contentsOf: nibbles)
        frame.append(0xF7)
        sendRaw(frame, label: label, log: false)
    }

    private func askForCurrentPresetIfNeeded() {
        guard isOutputConnected, let destination = selectedDestinationID, askedForDestination != destination else { return }
        askedForDestination = destination
        currentPresetName = ""
        currentPresetNumber = nil
        clearPresetDetails()
        presetReader.reset()
        cancelLoadRetry()
        wantsPresetAfterInfo = false
        isReloading = false
        reloadGeneration += 1
        // Give the MIDI input connection a moment before the first request.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.isOutputConnected, self.askedForDestination == destination, self.currentPresetName.isEmpty else { return }
            self.requestCurrentPreset()
        }
    }

    /// Ask the Stomp for the patch that is active now. The pedal answers with the
    /// full patch data, which contains the patch name.
    func requestCurrentPreset() {
        guard isOutputConnected else {
            addLog("No MIDI output selected")
            return
        }
        if pendingEditCount > 0 {
            addLog("Save or cancel your changes first. Reading the patch reloads it and drops unsaved edits.")
            return
        }
        if !receivingSysex { presetReader.reset() }
        clearPresetDetails()
        currentPresetName = ""
        cancelLoadRetry()
        loadAttempts = 0
        if currentPresetNumber != nil {
            // The full patch data comes when the Stomp changes patch (CC 0 + PC),
            // so re-select the current patch. That reloads it (no edits are open).
            reloadCurrentPatch()
            waitForPreset()
        } else {
            // Patch number unknown: the short info reply to this query carries it.
            wantsPresetAfterInfo = true
            sendInfoQuery()
            waitForInfo()
        }
    }

    private func sendInfoQuery() {
        sendRaw([0xF0, 0x21, 0x25, 0x4D, 0x50, 0x00, 0x00, 0x09, 0x11, 0x08,
                 0, 0, 0, 0, 0, 0, 0, 0, 0x09, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xF7],
                label: "Read current patch number", log: false)
    }

    private func cancelLoadRetry() {
        loadRetry?.cancel()
        loadRetry = nil
    }

    /// Ask again if the info reply (with the patch number) did not come.
    private func waitForInfo() {
        cancelLoadRetry()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.wantsPresetAfterInfo, self.currentPresetName.isEmpty else { return }
            self.loadAttempts += 1
            guard self.loadAttempts < 6 else {
                self.wantsPresetAfterInfo = false
                self.addLog("The Stomp did not answer. Check the USB cable and the MIDI output.")
                return
            }
            self.sendInfoQuery()
            self.waitForInfo()
        }
        loadRetry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    /// Ask again for the patch data if the Stomp did not send it.
    private func waitForPreset() {
        cancelLoadRetry()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.currentPresetName.isEmpty, self.pendingEditCount == 0 else { return }
            self.loadAttempts += 1
            guard self.loadAttempts < 5 else { return }
            self.reloadCurrentPatch()
            self.waitForPreset()
        }
        loadRetry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    /// Ask the Stomp for the patch that is active now. The Stomp sends its full
    /// patch data only when the patch really changes, so step to the neighbour
    /// patch and straight back to this one.
    private func reloadCurrentPatch() {
        guard let number = currentPresetNumber, (0..<300).contains(number) else { return }
        reloadGeneration += 1
        let generation = reloadGeneration
        isReloading = true
        let neighbour = number == 0 ? 1 : number - 1
        sendPatchChange(neighbour)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
            guard let self, self.reloadGeneration == generation else { return }
            self.sendPatchChange(number)
            // After the patch data has come back, the patch number is the one we picked.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, self.reloadGeneration == generation else { return }
                self.isReloading = false
                self.currentPresetNumber = number
                // The Stomp settled on another patch than the saved undo list: drop the list.
                if let pending = self.pendingHistory, pending.patchNumber != number {
                    self.pendingHistory = nil
                    self.deleteHistoryFile()
                }
            }
        }
    }

    private func sendPatchChange(_ zeroBased: Int) {
        let zeroBased = min(max(zeroBased, 0), 299)
        requestedPatch = zeroBased
        let bankMSB = zeroBased / 128
        let program = zeroBased % 128
        receivedBankMSB = bankMSB
        sendCC(0, bankMSB, label: "Read patch \(patchLabel(zeroBased)) · CC0=\(bankMSB)", log: false)
        sendPC(program, label: "Read patch \(patchLabel(zeroBased)) · PC \(program)", log: false)
    }

    /// The Stomp sent the short patch info frame: keep the patch number in step.
    private func handlePatchInfo(_ number: Int) {
        guard !isReloading else { return }   // step messages of our own read are not news
        currentPresetNumber = number
        if let pending = pendingHistory, pending.patchNumber != number {
            // The Stomp is on another patch than the saved undo list: drop the list.
            pendingHistory = nil
            deleteHistoryFile()
        }
        if wantsPresetAfterInfo, pendingEditCount == 0 {
            wantsPresetAfterInfo = false
            cancelLoadRetry()
            loadAttempts = 0
            reloadCurrentPatch()
            waitForPreset()
        }
    }

    // MARK: - Ask before a message goes to the Stomp

    /// A message that waits for the user's answer before it goes out.
    struct PendingSend: Identifiable {
        let id = UUID()
        let summary: String
        let run: () -> Void
    }

    /// The save that waits now for "fuck, yeah" or "fuck, no".
    @Published var pendingSend: PendingSend?
    /// True while the messages of a save are collected for its one prompt.
    private var collecting = false
    private var collected: [(bytes: [UInt8], label: String?, log: Bool)] = []

    /// Collect the messages `body` sends, then ask once before they go out.
    /// Used only for a permanent save on the Stomp.
    private func confirmGroup(_ summary: String, _ body: () -> Void) {
        collecting = true
        collected = []
        body()
        collecting = false
        let items = collected
        collected = []
        guard !items.isEmpty else { return }
        pendingSend = PendingSend(summary: summary) { [weak self] in
            guard let self else { return }
            for item in items {
                _ = self.sendRaw(item.bytes, label: item.label, log: item.log)
            }
        }
    }

    /// "fuck, yeah": save the patch that waits now.
    func approvePendingSend() {
        guard let pending = pendingSend else { return }
        pendingSend = nil
        pending.run()
    }

    /// "fuck, no": drop the save that waits now. Nothing is stored on the Stomp.
    func cancelPendingSend() {
        pendingSend = nil
    }

    /// Forward a message from the Ampero Control to the Stomp at once.
    @discardableResult
    func forwardFromControl(_ bytes: [UInt8]) -> Bool {
        let label = "Bridge → " + bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
        trackLooperMessage(bytes)
        return sendRaw(bytes, label: label)
    }

    // MARK: - Sending

    @discardableResult
    func send(_ bytes: [UInt8], label: String? = nil, log: Bool = true) -> Bool {
        if bytes.count == 3 {
            return sendCC(Int(bytes[1]), Int(bytes[2]), channel: Int(bytes[0] & 0x0F), label: label, log: log)
        }
        return sendRaw(bytes, label: label, log: log)
    }

    @discardableResult
    func sendRaw(_ bytes: [UInt8], label: String? = nil, log: Bool = true) -> Bool {
        guard let id = selectedDestinationID, let destination = destinationRefs[id] else {
            addLog("No MIDI output selected")
            return false
        }
        if collecting {
            // A save is being built: its messages wait for the prompt.
            collected.append((bytes, label, log))
            return true
        }
        var packetList = MIDIPacketList()
        let packet = MIDIPacketListInit(&packetList)
        let timestamp = MIDITimeStamp(0) // send now
        guard MIDIPacketListAdd(&packetList, MemoryLayout<MIDIPacketList>.size, packet, timestamp, bytes.count, bytes) != nil else {
            addLog("MIDI packet too large")
            return false
        }
        let status = MIDISend(outputPort, destination, &packetList)
        if status != noErr {
            addLog("MIDI send error \(status)")
            return false
        }
        if bytes.count <= 3, bytes[0] < 0xF0 { rememberSend(bytes) }
        if log && autoLog {
            let text = label ?? "MIDI " + bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
            addLog("OUT", text)
        }
        return true
    }

    @discardableResult
    func sendCC(_ controller: Int, _ value: Int, channel: Int = 0, label: String? = nil, log: Bool = true) -> Bool {
        // The tuner is a screen mode on the Stomp. Any other action closes it first.
        if isTunerOn && controller != StompCC.tuner {
            isTunerOn = false
            _ = sendCC(StompCC.tuner, 0, channel: channel, label: "Tuner off", log: log)
        }
        if controller == StompCC.tuner {
            isTunerOn = value >= 64
        }
        let c = UInt8(min(max(controller, 0), 127))
        let v = UInt8(min(max(value, 0), 127))
        let ch = UInt8(min(max(channel, 0), 15))
        let text = label ?? "CC \(c) = \(v) · ch \(ch + 1)"
        let ok = sendRaw([0xB0 | ch, c, v], label: text, log: log)
        if ok { trackLooper(controller: Int(c), value: Int(v)) }
        return ok
    }

    /// Follow the looper from the messages that go to the Stomp: CC 63
    /// (rec / dub) and CC 64 (play 127 / stop 0), and CC 68 (clear).
    /// A press of Rec/Dub runs Rec → Play → Dub → Play, as on FS 1 of the Stomp.
    private func trackLooper(controller: Int, value: Int) {
        switch controller {
        case StompCC.looperRec where value >= 64:
            switch looperPhase {
            case .stopped: looperPhase = .recording
            case .recording: looperPhase = .playing
            case .playing: looperPhase = .overdubbing
            case .overdubbing: looperPhase = .playing
            }
        case StompCC.looperPlay:
            looperPhase = value >= 64 ? .playing : .stopped
        case StompCC.looperClear where value >= 64:
            looperPhase = .stopped
        default:
            break
        }
    }

    /// Track a Control Change in a short MIDI message (for example from the Control).
    private func trackLooperMessage(_ bytes: [UInt8]) {
        guard bytes.count == 3, bytes[0] & 0xF0 == 0xB0 else { return }
        trackLooper(controller: Int(bytes[1]), value: Int(bytes[2]))
    }

    @discardableResult
    func sendPC(_ program: Int, channel: Int = 0, label: String? = nil, log: Bool = true) -> Bool {
        let p = UInt8(min(max(program, 0), 127))
        let ch = UInt8(min(max(channel, 0), 15))
        return sendRaw([0xC0 | ch, p], label: label ?? "PC \(p) · ch \(ch + 1)", log: log)
    }

    @discardableResult
    func sendToggle(_ controller: Int, on: Bool, channel: Int = 0, label: String) -> Bool {
        sendCC(controller, on ? 127 : 0, channel: channel, label: label)
    }

    func sendStompPreset(number: Int, log: Bool = true) {
        // Ampero II Stomp: 300 patches, 3 per bank. Bank MSB (CC0) + Program Change.
        let zeroBased = max(0, number - 1)
        let bankMSB = zeroBased / 128
        let program = zeroBased % 128
        currentPresetNumber = zeroBased
        currentPresetName = ""
        clearEditHistory()
        clearPresetDetails()
        rxMessage = []
        receivedBankMSB = bankMSB
        let patchText = String(format: "P%02d-%d", zeroBased / 3, zeroBased % 3 + 1)
        sendCC(0, bankMSB, label: "Patch \(patchText) · CC0=\(bankMSB)", log: log)
        sendPC(program, label: "Patch \(patchText) · PC \(program)", log: log)
        if log { addLog("OUT", "Preset P\(zeroBased + 1) selected") }
    }

    func sendStompTempo(bpm: Int) {
        // CC74 = MSB, CC75 = LSB. 40...127 => 74=0; 128...255 => 74=1; 256...300 => 74=2.
        let value = min(max(bpm, 40), 300)
        let msb = UInt8((value - 40) / 128)
        let lsb: Int
        let label: String
        if value < 128 {
            lsb = value - 40
            label = "Tempo \(value) BPM · CC75=\(lsb)"
        } else if value < 256 {
            lsb = value - 128
            label = "Tempo \(value) BPM · CC75=\(lsb)"
        } else {
            lsb = value - 256
            label = "Tempo \(value) BPM · CC75=\(lsb)"
        }
        sendCC(74, Int(msb), label: "Tempo MSB \(msb)")
        sendCC(75, lsb, label: label)
    }

    // MARK: - Global settings (groups 0x0001 ... 0x000a, Global EQ 0x0003)

    /// Values and read state of the global settings. A separate object, so a
    /// global answer or a read step does not redraw the whole Ampero II Stomp page.
    let globals = GlobalSettingsStore()
    private var globalQueue: [UInt32] = []
    private var globalPending: UInt32?
    private var globalAttempts = 0
    private var globalTimer: DispatchWorkItem?
    private var globalFailed: [UInt32] = []

    /// Read all global settings: the six groups plus the Global EQ. Each group
    /// is a get request (kind 0x11, no payload); the Stomp answers with the
    /// same command as kind 0x12. Reads are sent one after another.
    func readGlobals() {
        guard canSendGlobals else { return }
        guard !globals.reading else { return }
        globalFailed = []
        globals.beginRead()
        globalQueue = GlobalSettings.groups.map { $0.get } + [GlobalEQ.get]
        readNextGlobalGroup()
    }

    private func readNextGlobalGroup() {
        globalTimer?.cancel()
        globalTimer = nil
        guard let cmd = globalQueue.first else {
            globalPending = nil
            globals.finishRead(failed: globalFailed)
            addLog("INFO", "Global settings read")
            return
        }
        globalPending = cmd
        globalAttempts = 0
        sendGlobalRequest(cmd)
    }

    private func sendGlobalRequest(_ cmd: UInt32) {
        globalTimer?.cancel()
        for frame in vendorFrames(cmd: cmd, payload: [], kind: 0x11) {
            _ = sendRaw(frame, label: String(format: "Read global settings 0x%08X", cmd), log: false)
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.globalPending == cmd else { return }
            self.globalAttempts += 1
            if self.globalAttempts < 2 {
                self.sendGlobalRequest(cmd)
            } else {
                self.globalFailed.append(cmd)
                self.addLog("INFO", String(format: "No answer for global settings 0x%08X", cmd))
                if !self.globalQueue.isEmpty { self.globalQueue.removeFirst() }
                self.readNextGlobalGroup()
            }
        }
        globalTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    /// True when the Stomp can be reached. Else the reason goes to `globals.status`.
    private var canSendGlobals: Bool {
        if isOutputConnected { return true }
        globals.status = "No MIDI output selected. Pick the Stomp port first."
        return false
    }

    /// The Stomp answered a global group get request.
    private func handleGlobalReply(_ cmd: UInt32, data: [UInt8]) {
        // A late answer, or one nobody waits for, is kept too.
        globals.store(cmd, data)
        guard globalPending == cmd else { return }
        globalTimer?.cancel()
        globalTimer = nil
        globalPending = nil
        if !globalQueue.isEmpty { globalQueue.removeFirst() }
        readNextGlobalGroup()
    }

    /// Send one global set command. The Stomp does not answer it.
    @discardableResult
    private func sendGlobalSet(_ cmd: UInt32, payload: [UInt8], label: String) -> Bool {
        guard canSendGlobals else { return false }
        for frame in vendorFrames(cmd: cmd, payload: payload) {
            _ = sendRaw(frame, label: "Global \(label)", log: false)
        }
        addLog("OUT", "Global \(label)")
        return true
    }

    // Global changes go to the pedal at once (no prompt), so they have their
    // own Undo history, separate from the preview edits of a patch.

    /// One undoable global setting change.
    struct GlobalEdit {
        let key: String
        let title: String
        let undo: () -> Void
        var redo: () -> Void
        var time = Date()
    }
    @Published private(set) var globalUndo: [GlobalEdit] = []
    @Published private(set) var globalRedo: [GlobalEdit] = []
    var globalUndoTarget: String? { globalUndo.last?.title }
    var globalRedoTarget: String? { globalRedo.last?.title }

    private func recordGlobal(_ key: String, _ title: String, undo: @escaping () -> Void, redo: @escaping () -> Void) {
        globalRedo = []
        if var last = globalUndo.last, last.key == key, Date().timeIntervalSince(last.time) < 1.5 {
            last.redo = redo
            last.time = Date()
            globalUndo[globalUndo.count - 1] = last
        } else {
            globalUndo.append(GlobalEdit(key: key, title: title, undo: undo, redo: redo))
        }
    }

    /// Undo the last global setting change on the Stomp.
    func undoGlobalEdit() {
        guard let step = globalUndo.popLast() else { return }
        globalRedo.append(step)
        step.undo()
    }

    /// Do the last undone global setting change again.
    func redoGlobalEdit() {
        guard var step = globalRedo.popLast() else { return }
        step.time = .distantPast
        globalUndo.append(step)
        step.redo()
    }

    /// Write one global setting to the Stomp. The pedal does not answer, so
    /// the app updates its own copy of the group at once.
    @discardableResult
    func setGlobal(_ param: GlobalParam, value: Int) -> Bool {
        let old = globals.value(param)
        let title = "\(param.name) = \(param.describe(value))"
        guard applyGlobal(param, value: value, label: title) else { return false }
        if let old, old != value {
            recordGlobal("g\(param.addr)", title,
                         undo: { [weak self] in _ = self?.applyGlobal(param, value: old, label: "Undo: \(title)") },
                         redo: { [weak self] in _ = self?.applyGlobal(param, value: value, label: "Redo: \(title)") })
        }
        return true
    }

    @discardableResult
    private func applyGlobal(_ param: GlobalParam, value: Int, label: String) -> Bool {
        guard sendGlobalSet(param.addr, payload: param.payload(value), label: label) else { return false }
        globals.storeValue(param, value)
        return true
    }

    // Global EQ (the values live in `globals`)

    func setEqOn(_ on: Bool) {
        let old = globals.eqOn()
        let title = "Global EQ \(on ? "on" : "off")"
        guard applyEqOn(on, label: title) else { return }
        if old != on {
            recordGlobal("eqOn", title,
                         undo: { [weak self] in _ = self?.applyEqOn(old, label: "Undo: \(title)") },
                         redo: { [weak self] in _ = self?.applyEqOn(on, label: "Redo: \(title)") })
        }
    }

    @discardableResult
    private func applyEqOn(_ on: Bool, label: String) -> Bool {
        guard sendGlobalSet(GlobalEQ.switchCmd, payload: le32(on ? 1 : 0), label: label) else { return false }
        globals.setEqOn(on)
        return true
    }

    func setEqValue(_ index: Int, _ value: Float) {
        let old = globals.eqValue(index)
        let title = "Global EQ \(GlobalEQ.valueName(index)) = \(String(format: "%.2f", value))"
        guard applyEqValue(index, value, label: title) else { return }
        if old != value {
            recordGlobal("eq\(index)", title,
                         undo: { [weak self] in _ = self?.applyEqValue(index, old, label: "Undo: \(title)") },
                         redo: { [weak self] in _ = self?.applyEqValue(index, value, label: "Redo: \(title)") })
        }
    }

    @discardableResult
    private func applyEqValue(_ index: Int, _ value: Float, label: String) -> Bool {
        guard (0..<GlobalEQ.valueCount).contains(index) else { return false }
        var payload = le32(UInt32(index))
        let bits = value.bitPattern
        for shift in stride(from: 0, through: 24, by: 8) { payload.append(UInt8((bits >> UInt32(shift)) & 0xFF)) }
        guard sendGlobalSet(GlobalEQ.valueCmd, payload: payload, label: label) else { return false }
        globals.setEqValue(index, value)
        return true
    }

    /// Reset the Global EQ to its defaults and read it back. Undo puts the old values back.
    func resetEq() {
        let oldOn = globals.eqOn()
        let old = (0..<GlobalEQ.valueCount).map { globals.eqValue($0) }
        guard sendGlobalSet(GlobalEQ.resetCmd, payload: le32(0), label: "Global EQ reset") else { return }
        recordGlobal("eqReset", "Global EQ reset",
                     undo: { [weak self] in
                         guard let self else { return }
                         var jobs: [() -> Void] = [{ _ = self.applyEqOn(oldOn, label: "Undo: Global EQ \(oldOn ? "on" : "off")") }]
                         for index in 0..<GlobalEQ.valueCount {
                             jobs.append { _ = self.applyEqValue(index, old[index], label: "Undo: Global EQ \(GlobalEQ.valueName(index))") }
                         }
                         self.runOneByOne(jobs)
                     },
                     redo: { [weak self] in
                         guard let self, self.sendGlobalSet(GlobalEQ.resetCmd, payload: self.le32(0), label: "Redo: Global EQ reset") else { return }
                         DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.readGlobals() }
                     })
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.readGlobals()
        }
    }

    /// Run the jobs in order, a moment apart, so a burst of long SysEx frames
    /// does not overrun the Stomp.
    private func runOneByOne(_ jobs: [() -> Void], gap: Double = 0.025) {
        guard let first = jobs.first else { return }
        first()
        let rest = Array(jobs.dropFirst())
        DispatchQueue.main.asyncAfter(deadline: .now() + gap) { [weak self] in
            self?.runOneByOne(rest, gap: gap)
        }
    }

    // MARK: - NAM upload (command 0x08000000)

    /// Names of the 30 NAM slots on the Stomp, as the pedal reports them (0x08000003).
    @Published var namSlots: [String] = []
    @Published var namListKnown = false
    @Published var namUploading = false
    @Published var namStatus = ""
    private var namFrames: [[UInt8]] = []
    private var namFrameIndex = 0
    private var namPendingSlot: Int?
    private var namPendingName = ""
    /// Vendor command that waits for its 0x06000000 reply: 0x08000000 upload,
    /// 0x08000001 delete, 0x08000002 rename.
    private var namPendingCommand: UInt32 = 0x08000000
    private var namAckTimeout: DispatchWorkItem?
    private var namRxChunk: [UInt8] = []
    private var namRxTotal = 0

    private func u32(_ b: [UInt8], _ offset: Int) -> UInt32 {
        guard offset + 4 <= b.count else { return 0 }
        return UInt32(b[offset]) | (UInt32(b[offset + 1]) << 8) | (UInt32(b[offset + 2]) << 16) | (UInt32(b[offset + 3]) << 24)
    }

    /// Build the vendor SysEx frames for one transfer, like the Hotone editor:
    /// F0 21 25 4D 50 00 00 | cs | 12 | total | offset | nibbles | F7,
    /// stream = u32 cmd, u32 length of the LZO stream, LZO stream, 185 bytes per frame.
    private func vendorFrames(cmd: UInt32, payload: [UInt8], kind: UInt8 = 0x12) -> [[UInt8]] {
        // A real LZO1X-1 stream (same bytes as the Hotone editor). Literal-only
        // runs are not enough here: the Stomp rejects longer payloads built that way.
        let lzo = payload.isEmpty ? [] : Lzo1x.compress(payload)
        var stream: [UInt8] = []
        for shift in stride(from: 0, through: 24, by: 8) { stream.append(UInt8((cmd >> UInt32(shift)) & 0xFF)) }
        for shift in stride(from: 0, through: 24, by: 8) { stream.append(UInt8((UInt32(lzo.count) >> UInt32(shift)) & 0xFF)) }
        stream.append(contentsOf: lzo)
        var frames: [[UInt8]] = []
        // The Stomp V2.5.0 rejects host frames with more than about 120 stream
        // bytes (a 185-byte chunk is refused with error 0x13 at the second
        // frame). 100 bytes per frame is safe and still fast.
        let chunk = 100
        let total = stream.count
        var off = 0
        while off < total {
            let part = Array(stream[off..<min(off + chunk, total)])
            var nib: [UInt8] = []
            nib.reserveCapacity(part.count * 2)
            for b in part {
                nib.append(b >> 4)
                nib.append(b & 0x0F)
            }
            let checksum = UInt8(nib.reduce(0) { ($0 + Int($1)) & 0x7F })
            var frame: [UInt8] = [0xF0, 0x21, 0x25, 0x4D, 0x50, 0x00, 0x00, checksum, kind,
                                  UInt8(total & 0x7F), UInt8((total >> 7) & 0x7F),
                                  UInt8(off & 0x7F), UInt8((off >> 7) & 0x7F)]
            frame.append(contentsOf: nib)
            frame.append(0xF7)
            frames.append(frame)
            off += chunk
        }
        return frames
    }

    /// Ask the Stomp for the 30 NAM slot names.
    func requestNamList() {
        guard isOutputConnected else { return }
        // Reads are sent as kind 0x11 (request); the Stomp answers with 0x12.
        for frame in vendorFrames(cmd: 0x08000003, payload: [], kind: 0x11) {
            _ = sendRaw(frame, label: "NAM slot list request", log: false)
        }
    }

    /// Name of a NAM slot as shown in the app: the stored name, or "NAM Slot n".
    func namSlotName(_ slot: Int) -> String {
        let stored = (slot >= 0 && slot < namSlots.count) ? namSlots[slot] : ""
        return stored.isEmpty ? "NAM Slot \(slot + 1)" : stored
    }

    /// Convert a .nam model into the Stomp's .namb format and upload it to a
    /// NAM slot (0...29). The model is stored on the Stomp: the caller must
    /// confirm with the user first. Progress goes into `namStatus`.
    func uploadNam(fileURL: URL, slot: Int, displayName: String) {
        guard isOutputConnected else {
            namStatus = "No Stomp MIDI output. Pick one on the Ampero II Stomp page first."
            return
        }
        guard !namUploading else { return }
        let slotClamped = min(max(slot, 0), 29)
        let cleanName = String(displayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16))
        namUploading = true
        namStatus = "Converting \(fileURL.lastPathComponent) to the Stomp format…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let namb = try NamConverter.convert(namFile: fileURL)
                var body: [UInt8] = []
                let slotValue = UInt32(slotClamped)
                for shift in stride(from: 0, through: 24, by: 8) { body.append(UInt8((slotValue >> UInt32(shift)) & 0xFF)) }
                var nameBytes = [UInt8](repeating: 0, count: 16)
                for (i, byte) in Array(cleanName.utf8).enumerated() where i < 16 {
                    nameBytes[i] = (byte >= 0x20 && byte < 0x7F) ? byte : 0x20
                }
                body.append(contentsOf: nameBytes)
                body.append(contentsOf: [0, 0, 0, 0, 1, 0, 0, 0])
                body.append(contentsOf: namb)
                // u32 checksum = sum of all bytes that follow it, & 0xFFFF
                let sum = body.reduce(0) { ($0 + Int($1)) } & 0xFFFF
                var payload: [UInt8] = [UInt8(sum & 0xFF), UInt8(sum >> 8), 0, 0]
                payload.append(contentsOf: body)
                let frames = self?.vendorFrames(cmd: 0x08000000, payload: payload) ?? []
                DispatchQueue.main.async {
                    guard let self, !frames.isEmpty else { return }
                    self.namFrames = frames
                    self.namFrameIndex = 0
                    self.namPendingCommand = 0x08000000
                    self.namPendingSlot = slotClamped
                    self.namPendingName = cleanName
                    self.namStatus = "Sending \(namb.count / 1024) KB to NAM Slot \(slotClamped + 1): piece 0 of \(frames.count)…"
                    self.sendNextNamFrame()
                }
            } catch {
                DispatchQueue.main.async {
                    self?.namUploading = false
                    self?.namStatus = "Could not convert the model: \(error.localizedDescription)"
                }
            }
        }
    }

    private func sendNextNamFrame() {
        guard namUploading else { return }
        if namFrameIndex >= namFrames.count {
            namStatus = "All \(namFrames.count) pieces sent. Waiting for the Stomp to confirm…"
            startNamAckTimeout("The Stomp did not confirm the upload in time. It may still have the model: press Read slot list to check.")
            return
        }
        _ = sendRaw(namFrames[namFrameIndex], label: "NAM upload \(namFrameIndex + 1)/\(namFrames.count)", log: false)
        namFrameIndex += 1
        if namFrameIndex % 25 == 0 || namFrameIndex == namFrames.count {
            namStatus = "Sending to NAM Slot \((namPendingSlot ?? 0) + 1): piece \(namFrameIndex) of \(namFrames.count)…"
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.008) { [weak self] in self?.sendNextNamFrame() }
    }

    private func startNamAckTimeout(_ message: String) {
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.namUploading else { return }
            self.namUploading = false
            self.namStatus = message
        }
        namAckTimeout?.cancel()
        namAckTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
    }

    /// Little-endian u32, the number format of the Stomp vendor commands.
    private func le32(_ value: UInt32) -> [UInt8] {
        (0..<4).map { UInt8((value >> UInt32($0 * 8)) & 0xFF) }
    }

    /// 16 name bytes for the Stomp: plain ASCII, 0x20 for other bytes, 0 padded.
    private func namNameBytes(_ name: String) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 16)
        for (i, byte) in Array(name.utf8).enumerated() where i < 16 {
            bytes[i] = (byte >= 0x20 && byte < 0x7F) ? byte : 0x20
        }
        return bytes
    }

    /// Put a NAM slot (0...29) into an FX chain slot (0...11). Preview only:
    /// it changes the edit buffer like picking a pedal (0x01040002, category
    /// 0x11 = NAM in the Stomp catalog, code 0x10000000 + NAM slot). Save patch
    /// stores it.
    @discardableResult
    func replaceSlotWithNam(slot: Int, namSlot: Int) -> Bool {
        guard isOutputConnected else {
            addLog("No MIDI output selected")
            return false
        }
        guard slot >= 0, slot < 12, namSlot >= 0, namSlot < 30 else { return false }
        let code = UInt32(0x10000000) | UInt32(namSlot)
        let name = namSlotName(namSlot)
        let on = slotStates.indices.contains(slot) ? slotStates[slot] : true
        var payload: [UInt8] = [UInt8(slot & 0xFF), 0x11]
        for shift in stride(from: 0, through: 24, by: 8) { payload.append(UInt8((code >> UInt32(shift)) & 0xFF)) }
        payload.append(on ? 1 : 0)
        sendEditCommand(0x01040002, payload: payload,
                        label: "Change \(slotLabel(slot)) to \(name) (NAM, preview)")
        slotCodes[slot] = code
        slotNames[slot] = name
        slotCategories[slot] = 0x11
        addLog("INFO", "\(slotLabel(slot)) gets \(name). Preview only: press Save patch to keep it.")
        return true
    }

    /// Delete the model in a NAM slot on the Stomp (vendor command 0x08000001).
    /// The caller must confirm with the user first. The answer (0x06000000) and
    /// the new slot list go into `namStatus` / `namSlots`.
    @discardableResult
    func deleteNam(slot: Int) -> Bool {
        guard isOutputConnected else {
            namStatus = "No Stomp MIDI output. Pick one on the Ampero II Stomp page first."
            return false
        }
        guard !namUploading, slot >= 0, slot < 30 else { return false }
        let name = namSlotName(slot)
        namPendingCommand = 0x08000001
        namPendingSlot = slot
        namPendingName = name
        namUploading = true
        namStatus = "Deleting “\(name)” from NAM Slot \(slot + 1)…"
        addLog("OUT", namStatus)
        for frame in vendorFrames(cmd: 0x08000001, payload: le32(UInt32(slot))) {
            _ = sendRaw(frame, label: "NAM delete NAM Slot \(slot + 1)", log: false)
        }
        startNamAckTimeout("The Stomp did not confirm the delete in time. Press Read slot list to see the slots.")
        return true
    }

    /// Change the name of a NAM slot on the Stomp (vendor command 0x08000002:
    /// u32 slot, char name[16]). The caller must confirm with the user first.
    @discardableResult
    func renameNam(slot: Int, to newName: String) -> Bool {
        guard isOutputConnected else {
            namStatus = "No Stomp MIDI output. Pick one on the Ampero II Stomp page first."
            return false
        }
        guard !namUploading, slot >= 0, slot < 30 else { return false }
        let clean = String(newName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16))
        guard !clean.isEmpty else {
            namStatus = "Type a name for the slot first."
            return false
        }
        let oldName = namSlotName(slot)
        namPendingCommand = 0x08000002
        namPendingSlot = slot
        namPendingName = clean
        namUploading = true
        namStatus = "Renaming NAM Slot \(slot + 1) “\(oldName)” to “\(clean)”…"
        addLog("OUT", namStatus)
        var payload = le32(UInt32(slot))
        payload.append(contentsOf: namNameBytes(clean))
        for frame in vendorFrames(cmd: 0x08000002, payload: payload) {
            _ = sendRaw(frame, label: "NAM rename NAM Slot \(slot + 1)", log: false)
        }
        // The Stomp renames the slot but sends no receipt (0x06000000) for a
        // rename (checked on firmware V2.5.0). Read the list back to show the
        // new name and to check that the pedal took it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, self.namUploading, self.namPendingCommand == 0x08000002, self.namPendingSlot == slot else { return }
            self.namUploading = false
            self.namStatus = "Done. NAM Slot \(slot + 1) is now called “\(clean)”. (The Stomp sends no receipt for a rename; the slot list shows the new name.)"
            self.requestNamList()
        }
        return true
    }

    /// Reassemble a vendor SysEx transfer from the Stomp. Returns true when the
    /// transfer is an upload reply (0x06000000) or the NAM slot list (0x08000003),
    /// so the preset reader can skip those frames.
    private func handleNamFrame(_ frame: [UInt8]) -> Bool {
        var bytes = frame
        if bytes.first == 0xF0 { bytes.removeFirst() }
        if bytes.last == 0xF7 { bytes.removeLast() }
        let magic: [UInt8] = [0x21, 0x25, 0x4D, 0x50, 0x00, 0x00]
        guard bytes.count > 12, Array(bytes.prefix(6)) == magic, bytes[7] == 0x12 || bytes[7] == 0x13 else { return false }
        let kind = bytes[7]
        let total = Int(bytes[8]) | (Int(bytes[9]) << 7)
        let offset = Int(bytes[10]) | (Int(bytes[11]) << 7)
        let payload = bytes[12...]
        if kind == 0x13 {
            // Error frame: the Stomp refused a frame of our transfer. Its data is
            // an embedded frame F0 ... 13 | total | offset | F7 that names the
            // stream length and the byte offset that failed.
            var data: [UInt8] = []
            var i = payload.startIndex
            while i + 1 < payload.endIndex {
                data.append((payload[i] << 4) | payload[i + 1])
                i += 2
            }
            if namUploading {
                namAckTimeout?.cancel()
                namAckTimeout = nil
                namUploading = false
                let at = data.count >= 13 ? (Int(data[11]) | (Int(data[12]) << 7)) : 0
                let what: String
                switch namPendingCommand {
                case 0x08000001: what = "The Stomp refused the delete (error near byte \(at)), so the slot was not changed."
                case 0x08000002: what = "The Stomp refused the rename (error near byte \(at)), so the name was not changed."
                default: what = "The Stomp refused the upload (error near byte \(at)), so the slot was not changed."
                }
                namStatus = what + " Check the Stomp screen and try again."
                addLog("INFO", "NAM command 0x\(String(format: "%08X", namPendingCommand)) refused by the Stomp (byte offset \(at))")
            } else if isRestoring {
                let at = data.count >= 13 ? (Int(data[11]) | (Int(data[12]) << 7)) : 0
                finishRestore(refusal: "The Stomp refused the patch data (error near byte \(at)).")
            }
            return true
        }
        if offset == 0 {
            namRxChunk = []
            namRxTotal = total
        }
        guard total == namRxTotal, offset == namRxChunk.count else {
            namRxChunk = []
            return false
        }
        var index = payload.startIndex
        while index + 1 < payload.endIndex {
            let hi = payload[index]
            let lo = payload[index + 1]
            guard hi <= 0x0F, lo <= 0x0F else { namRxChunk = []; return false }
            namRxChunk.append((hi << 4) | lo)
            index += 2
        }
        guard namRxTotal >= 8, namRxChunk.count >= namRxTotal else { return false }
        let stream = Array(namRxChunk[0..<namRxTotal])
        namRxChunk = []
        let cmd = u32(stream, 0)
        // Global settings groups: 0xGGGG0000 with a non-zero group byte.
        let isGlobalGroup = cmd != 0x06000000 && (cmd & 0xFFFF) == 0 && (cmd >> 16) >= 0x0001 && (cmd >> 16) <= 0x000b
        guard cmd == 0x06000000 || cmd == 0x08000003 || isGlobalGroup else { return false }
        let length = Int(u32(stream, 4))
        let data: [UInt8]
        if length == 0 {
            data = []
        } else {
            guard 8 + length <= stream.count, let unpacked = StompPresetReader.decompressLZO(Array(stream[8..<(8 + length)])) else { return true }
            data = unpacked
        }
        if isGlobalGroup {
            handleGlobalReply(cmd, data: data)
            return true
        }
        if cmd == 0x08000003 {
            var names: [String] = []
            for i in 0..<30 {
                let start = i * 17
                guard start + 17 <= data.count else { break }
                // An empty a NAM slot is filled with 0xFF.
                let raw = data[start..<(start + 17)].prefix { $0 != 0 && $0 != 0xFF }
                names.append(String(bytes: raw, encoding: .ascii)?.trimmingCharacters(in: .whitespaces) ?? "")
            }
            namSlots = names
            namListKnown = true
        } else {
            // u32 cmd (the command that was answered), u32 ok (1 = stored), u32 slot number
            let acked = data.count >= 4 ? u32(data, 0) : 0
            let ok = data.count >= 8 && u32(data, 4) == 1
            let number: Int? = data.count >= 12 ? Int(u32(data, 8)) : nil
            if isRestoring, acked == 0x01000001 {
                restoreAck(ok: ok, number: number)
                return true
            }
            guard namUploading, ok, acked == namPendingCommand,
                  number == nil || number == namPendingSlot else { return true }
            namAckTimeout?.cancel()
            namAckTimeout = nil
            namUploading = false
            let slot = (namPendingSlot ?? 0) + 1
            switch namPendingCommand {
            case 0x08000001:
                namStatus = "Done. NAM Slot \(slot) on the Stomp is now empty."
                addLog("INFO", "NAM delete OK: NAM Slot \(slot) is empty")
            case 0x08000002:
                namStatus = "Done. NAM Slot \(slot) is now called “\(namPendingName)”."
                addLog("INFO", "NAM rename OK: NAM Slot \(slot) → “\(namPendingName)”")
            default:
                namStatus = "Done. The Stomp took “\(namPendingName)” into NAM Slot \(slot)."
                addLog("INFO", "NAM upload OK: “\(namPendingName)” → NAM Slot \(slot)")
            }
            requestNamList()
        }
        return true
    }

    // MARK: - Receiving

    /// Bytes from the MIDI thread wait here until the main thread takes them.
    private let rxLock = NSLock()
    private var rxPending: [UInt8] = []
    private var rxFlushScheduled = false
    private var rxLastFlush = Date.distantPast

    private func handleIncoming(_ packetList: UnsafePointer<MIDIPacketList>) {
        var bytes: [UInt8] = []
        let list = packetList.pointee
        var packet = list.packet
        for _ in 0..<list.numPackets {
            withUnsafeBytes(of: packet.data) { raw in
                let count = min(Int(packet.length), raw.count)
                bytes.append(contentsOf: raw.prefix(count))
            }
            packet = MIDIPacketNext(&packet).pointee
        }
        guard !bytes.isEmpty else { return }
        // The Stomp sends one answer as a stream of small USB MIDI packets.
        // Take them together and hand them to the main thread at most every
        // 80 ms. One UI update per packet made the app freeze while it read.
        rxLock.lock()
        rxPending.append(contentsOf: bytes)
        var wait: TimeInterval = 0
        if !rxFlushScheduled {
            rxFlushScheduled = true
            wait = max(0, 0.08 - Date().timeIntervalSince(rxLastFlush))
            rxLock.unlock()
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in self?.flushIncoming() }
        } else {
            rxLock.unlock()
        }
    }

    private func flushIncoming() {
        rxLock.lock()
        let bytes = rxPending
        rxPending.removeAll(keepingCapacity: true)
        rxFlushScheduled = false
        rxLock.unlock()
        guard !bytes.isEmpty else { return }
        rxLastFlush = Date()
        // The raw answers of a global settings read are not shown in the log:
        // they are many small packets, and every log line would redraw the
        // whole Stomp page behind the settings sheet.
        if !globals.reading {
            let hex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
            incomingCount += 1
            lastIncoming = hex
            if autoLog { addLog("IN", "MIDI " + hex) }
        }
        consumeIncoming(bytes)
    }

    /// Split incoming bytes into SysEx frames and short MIDI messages.
    private func consumeIncoming(_ bytes: [UInt8]) {
        for byte in bytes {
            if receivingSysex {
                sysexBuffer.append(byte)
                if byte == 0xF7 {
                    receivingSysex = false
                    let frame = sysexBuffer
                    sysexBuffer = []
                    if let preset = presetReader.handle(frame: frame) {
                        cancelLoadRetry()
                        let arrivedPatch = requestedPatch ?? currentPresetNumber
                        requestedPatch = nil
                        if isBackingUp {
                            backupReceived(preset, raw: presetReader.lastRaw)
                            continue
                        }
                        currentPresetName = preset.name
                        slotNames = preset.slotNames
                        slotCodes = preset.slotCodes
                        slotCategories = preset.slotCategories
                        effectValues = preset.sceneValues
                        sceneOn = preset.sceneOn
                        footswitchClick = preset.footswitchClick
                        ctrlTargets = preset.ctrlTargets
                        slotStates = (0..<12).map { sceneOn[currentScene * 12 + $0] }
                        handlePresetArrived(preset, patch: arrivedPatch)
                        // A patch that changed on the Stomp itself (Patch ±, Bank ±,
                        // a footswitch, another app) sends the full patch data but no
                        // patch number. Ask for the number, so the app follows it.
                        if !isReloading { sendInfoQuery() }
                    } else if let number = StompPresetReader.patchNumber(frame: frame) {
                        handlePatchInfo(number)
                    } else {
                        _ = handleNamFrame(frame)
                    }
                }
                continue
            }
            if byte == 0xF0 {
                receivingSysex = true
                sysexBuffer = [byte]
                rxMessage = []
                continue
            }
            if byte >= 0xF8 { continue }
            if byte >= 0x80 {
                if (byte & 0xF0) == 0xF0 {
                    rxMessage = []
                    continue
                }
                rxMessage = [byte]
            } else if !rxMessage.isEmpty {
                rxMessage.append(byte)
            }
            guard let status = rxMessage.first, rxMessage.count == messageLength(status) else { continue }
            handleMessage(rxMessage)
            rxMessage = []
        }
    }

    private func messageLength(_ status: UInt8) -> Int {
        switch status & 0xF0 {
        case 0xC0, 0xD0: return 2
        default: return 3
        }
    }

    private func handleMessage(_ message: [UInt8]) {
        if !isEcho(message) {
            lastInputMessage = message
            lastInputDate = Date()
        }
        switch message[0] & 0xF0 {
        case 0xB0:
            if message[1] == UInt8(StompCC.bankMSB) { receivedBankMSB = Int(message[2]) }
            if message[1] == UInt8(StompCC.tuner) { isTunerOn = message[2] >= 64 }
            // The Stomp's own footswitches and the Control (wired to the Stomp)
            // show up here. Echoes of the app's own messages are already counted.
            if !isEcho(message) { trackLooperMessage(message) }
        case 0xC0:
            // The Stomp echoes patch changes on channel 1. Keep the patch number in step.
            // Echoes of the app's own read steps are ignored; the read sets the number itself.
            guard !isReloading else { break }
            let index = receivedBankMSB * 128 + Int(message[1])
            if (0..<300).contains(index), index != currentPresetNumber { currentPresetNumber = index }
        default:
            break
        }
    }

    // MARK: - Helpers

    private func messageKey(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined()
    }

    private func rememberSend(_ bytes: [UInt8]) {
        let now = Date()
        recentSends = recentSends.filter { now.timeIntervalSince($0.value) < 1.0 }
        recentSends[messageKey(bytes)] = now
    }

    /// True when this message is the Stomp's echo of a message the app sent.
    private func isEcho(_ message: [UInt8]) -> Bool {
        let key = messageKey(message)
        guard let sent = recentSends[key] else { return false }
        recentSends.removeValue(forKey: key)
        return Date().timeIntervalSince(sent) < 1.0
    }

    func addLog(_ text: String) {
        addLog("INFO", text)
    }

    func addLog(_ direction: String, _ text: String) {
        log.insert(LogEntry(direction: direction, text: text), at: 0)
        // Keep enough entries for several full patch changes: one patch stream is
        // about 200 packets, and the whole stream must stay in the log.
        if log.count > 5000 { log.removeLast(log.count - 5000) }
    }

    private func uniqueID(of endpoint: MIDIEndpointRef) -> MIDIUniqueID {
        var value: MIDIUniqueID = 0
        MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyUniqueID, &value)
        return value
    }

    private func name(of endpoint: MIDIEndpointRef) -> String {
        stringProperty(endpoint, kMIDIPropertyName) ?? "MIDI Device"
    }

    private func displayName(of endpoint: MIDIEndpointRef) -> String {
        stringProperty(endpoint, kMIDIPropertyDisplayName) ?? name(of: endpoint)
    }

    private func stringProperty(_ object: MIDIObjectRef, _ key: CFString) -> String? {
        var value: Unmanaged<CFString>?
        guard MIDIObjectGetStringProperty(object, key, &value) == noErr, let string = value?.takeRetainedValue() else { return nil }
        return string as String
    }

    private func isOffline(_ endpoint: MIDIEndpointRef) -> Bool {
        var value: Int32 = 0
        MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyOffline, &value)
        return value != 0
    }
}

/// All MIDI controls used by the Ampero II Stomp page, taken from Hotone's
/// "MIDI Control Information List" for firmware V2.0.0.
enum StompCC {
    static let bankMSB = 0
    static let patchVolume = 7
    static let expression = 11
    static let expSwitch = 13
    static let bankDown = 22
    static let bankUp = 23
    static let preSelect = 24
    static let scene = 25
    static let patchDown = 26
    static let patchUp = 27
    static let unitMode = 28
    static let displayMode = 29
    static let drumMenu = 36
    static let drumPlay = 37
    static let drumRhythm = 38
    static let drumVolume = 39
    static let tuner = 60
    static let looperMenu = 62
    static let looperRec = 63
    static let looperPlay = 64
    static let looperSpeed = 65
    static let looperReverse = 66
    static let looperUndo = 67
    static let looperClear = 68
    static let looperRecLevel = 69
    static let looperLoopLevel = 70
    static let looperPrePost = 71
    static let looperChain = 72
    static let tempoMSB = 74
    static let tempoLSB = 75
    static let tapTempo = 76
    static let screenLock = 77
    static let engage = 78
    static let fs1Slot = 79
    static let fs2Slot = 80
    static let fs3Slot = 81
    /// CC 48...53 = A1...A6, CC 54...59 = B1...B6
    static let slotBase = 48

    /// Short name of a Stomp control change, for the Control → Stomp view.
    static func name(for controller: Int) -> String? {
        let names: [Int: String] = [
            bankMSB: "Bank MSB (patch read)", patchVolume: "Patch volume", expression: "Expression",
            expSwitch: "EXP switch", bankDown: "Bank −", bankUp: "Bank +", preSelect: "Pre-select menu",
            scene: "Scene", patchDown: "Patch −", patchUp: "Patch +", unitMode: "Unit mode",
            displayMode: "Display mode", drumMenu: "Drum menu", drumPlay: "Drum play / stop",
            drumRhythm: "Drum rhythm", drumVolume: "Drum volume", tuner: "Tuner",
            looperMenu: "Looper menu", looperRec: "Looper rec / dub", looperPlay: "Looper play / stop",
            looperSpeed: "Looper ½ speed", looperReverse: "Looper reverse", looperUndo: "Looper undo / redo",
            looperClear: "Looper clear", looperRecLevel: "Looper rec level", looperLoopLevel: "Looper loop level",
            looperPrePost: "Looper pre / post", looperChain: "Looper chain A / B", tempoMSB: "Tempo MSB",
            tempoLSB: "Tempo LSB", tapTempo: "Tap tempo", screenLock: "Screen lock",
            engage: "Engage / bypass", fs1Slot: "FS 1 slot", fs2Slot: "FS 2 slot", fs3Slot: "FS 3 slot"
        ]
        if let name = names[controller] { return name }
        if (slotBase..<(slotBase + 6)).contains(controller) { return "FX A\(controller - slotBase + 1)" }
        if ((slotBase + 6)..<(slotBase + 12)).contains(controller) { return "FX B\(controller - slotBase - 5)" }
        return nil
    }
}

/// What the Stomp looper does now, as far as the app can tell from the CC
/// messages that go to the Stomp (the Stomp does not report its looper state).
enum LooperPhase: String {
    case stopped = "Stopped"
    case recording = "Recording"
    case playing = "Playing"
    case overdubbing = "Overdubbing"
}

/// The four keys of the looper card and the Stomp CC message each one sends
/// (Hotone MIDI list: CC 63 = Looper Rec/Overdub, CC 64 = Looper Play/Stop).
enum StompLooperKey: Int, CaseIterable, Identifiable {
    case rec, play, dub, stop

    var id: Int { rawValue }
    var label: String {
        switch self {
        case .rec: return "REC"
        case .play: return "PLAY"
        case .dub: return "DUB"
        case .stop: return "STOP"
        }
    }
    var title: String { "Looper \(label)" }
    /// Short text under a Control footswitch: "REC/DUB", "PLAY", "DUB" or "STOP".
    var short: String { self == .rec ? "REC/DUB" : label }
    var cc: Int { (self == .rec || self == .dub) ? StompCC.looperRec : StompCC.looperPlay }
    var value: Int { self == .stop ? 0 : 127 }
    var icon: String {
        switch self {
        case .rec: return "record.circle.fill"
        case .play: return "play.fill"
        case .dub: return "plus.circle.fill"
        case .stop: return "stop.fill"
        }
    }
}

/// The 100 drum machine rhythms of the Ampero II Stomp, from Hotone's
/// "Drum Rhythm List" (firmware V2.x). CC 38 takes the rhythm number 1...100.
enum StompDrumRhythm {
    struct Rhythm: Identifiable {
        let id: Int          // CC 38 value, 1...100
        let genre: String
        let name: String
        let signature: String

        /// Text for the rhythm menu: "11 · Rock n' Roll · 4/4".
        var menuTitle: String { "\(id) · \(name) · \(signature)" }
    }

    /// Genres in the order of the Hotone list.
    static let genres = ["Metro", "Rock", "Funk", "Jazz", "Blues", "Latin", "Electronic",
                         "World", "8Beat", "16Beat", "4Beat", "Various Beat"]

    static let all: [Rhythm] = [
        Rhythm(id: 1, genre: "Metro", name: "Metro 1/4", signature: "1/4"),
        Rhythm(id: 2, genre: "Metro", name: "Metro 2/4", signature: "2/4"),
        Rhythm(id: 3, genre: "Metro", name: "Metro 3/4", signature: "3/4"),
        Rhythm(id: 4, genre: "Metro", name: "Metro 4/4", signature: "4/4"),
        Rhythm(id: 5, genre: "Metro", name: "Metro 5/4", signature: "5/4"),
        Rhythm(id: 6, genre: "Metro", name: "Metro 6/4", signature: "6/4"),
        Rhythm(id: 7, genre: "Metro", name: "Metro 7/4", signature: "7/4"),
        Rhythm(id: 8, genre: "Metro", name: "Metro 6/8", signature: "6/8"),
        Rhythm(id: 9, genre: "Metro", name: "Metro 7/8", signature: "7/8"),
        Rhythm(id: 10, genre: "Metro", name: "Metro 9/8", signature: "9/8"),
        Rhythm(id: 11, genre: "Rock", name: "Rock n' Roll", signature: "4/4"),
        Rhythm(id: 12, genre: "Rock", name: "Classic Rock", signature: "4/4"),
        Rhythm(id: 13, genre: "Rock", name: "Pop Rock", signature: "4/4"),
        Rhythm(id: 14, genre: "Rock", name: "Slow Rock", signature: "4/4"),
        Rhythm(id: 15, genre: "Rock", name: "Rock Shuffle", signature: "4/4"),
        Rhythm(id: 16, genre: "Rock", name: "Rock Ballad", signature: "4/4"),
        Rhythm(id: 17, genre: "Rock", name: "Punk", signature: "4/4"),
        Rhythm(id: 18, genre: "Rock", name: "New Wave", signature: "4/4"),
        Rhythm(id: 19, genre: "Rock", name: "Hard Rock", signature: "4/4"),
        Rhythm(id: 20, genre: "Rock", name: "Metal", signature: "4/4"),
        Rhythm(id: 21, genre: "Funk", name: "Classic Funk", signature: "4/4"),
        Rhythm(id: 22, genre: "Funk", name: "Funk Rock", signature: "4/4"),
        Rhythm(id: 23, genre: "Funk", name: "Electric Funk", signature: "4/4"),
        Rhythm(id: 24, genre: "Funk", name: "Soul", signature: "4/4"),
        Rhythm(id: 25, genre: "Funk", name: "R&B", signature: "4/4"),
        Rhythm(id: 26, genre: "Jazz", name: "Jazz", signature: "4/4"),
        Rhythm(id: 27, genre: "Jazz", name: "Big Band", signature: "4/4"),
        Rhythm(id: 28, genre: "Jazz", name: "Fusion", signature: "4/4"),
        Rhythm(id: 29, genre: "Jazz", name: "Swing", signature: "4/4"),
        Rhythm(id: 30, genre: "Jazz", name: "Dixieland", signature: "4/4"),
        Rhythm(id: 31, genre: "Blues", name: "Blues", signature: "4/4"),
        Rhythm(id: 32, genre: "Blues", name: "Country", signature: "4/4"),
        Rhythm(id: 33, genre: "Blues", name: "Country Folk", signature: "4/4"),
        Rhythm(id: 34, genre: "Blues", name: "Rockabilly", signature: "4/4"),
        Rhythm(id: 35, genre: "Blues", name: "Bluegrass", signature: "2/4"),
        Rhythm(id: 36, genre: "Latin", name: "Bossanova", signature: "4/4"),
        Rhythm(id: 37, genre: "Latin", name: "Rumba", signature: "4/4"),
        Rhythm(id: 38, genre: "Latin", name: "Samba", signature: "4/4"),
        Rhythm(id: 39, genre: "Latin", name: "Cha Cha", signature: "4/4"),
        Rhythm(id: 40, genre: "Latin", name: "Tango", signature: "4/4"),
        Rhythm(id: 41, genre: "Latin", name: "Reggae", signature: "4/4"),
        Rhythm(id: 42, genre: "Latin", name: "Beguine", signature: "4/4"),
        Rhythm(id: 43, genre: "Latin", name: "Latin Pop", signature: "4/4"),
        Rhythm(id: 44, genre: "Latin", name: "Latin Rock", signature: "4/4"),
        Rhythm(id: 45, genre: "Latin", name: "Latin Dance", signature: "4/4"),
        Rhythm(id: 46, genre: "Electronic", name: "Hip Hop", signature: "4/4"),
        Rhythm(id: 47, genre: "Electronic", name: "Trip Hop", signature: "4/4"),
        Rhythm(id: 48, genre: "Electronic", name: "Techno", signature: "4/4"),
        Rhythm(id: 49, genre: "Electronic", name: "Break Beat", signature: "4/4"),
        Rhythm(id: 50, genre: "Electronic", name: "Drum n' Bass", signature: "4/4"),
        Rhythm(id: 51, genre: "World", name: "Waltz", signature: "3/4"),
        Rhythm(id: 52, genre: "World", name: "Polka", signature: "4/4"),
        Rhythm(id: 53, genre: "World", name: "March", signature: "4/4"),
        Rhythm(id: 54, genre: "World", name: "6/8 March", signature: "6/8"),
        Rhythm(id: 55, genre: "World", name: "Army March", signature: "4/4"),
        Rhythm(id: 56, genre: "World", name: "Mazurke", signature: "3/4"),
        Rhythm(id: 57, genre: "World", name: "Musette", signature: "3/4"),
        Rhythm(id: 58, genre: "World", name: "Ska", signature: "4/4"),
        Rhythm(id: 59, genre: "World", name: "New Age", signature: "4/4"),
        Rhythm(id: 60, genre: "World", name: "World", signature: "4/4"),
        Rhythm(id: 61, genre: "8Beat", name: "8Beat1", signature: "4/4"),
        Rhythm(id: 62, genre: "8Beat", name: "8Beat2", signature: "4/4"),
        Rhythm(id: 63, genre: "8Beat", name: "8Beat3", signature: "4/4"),
        Rhythm(id: 64, genre: "8Beat", name: "8Beat4", signature: "4/4"),
        Rhythm(id: 65, genre: "8Beat", name: "8Beat5", signature: "4/4"),
        Rhythm(id: 66, genre: "8Beat", name: "8Beat6", signature: "4/4"),
        Rhythm(id: 67, genre: "8Beat", name: "8Beat7", signature: "4/4"),
        Rhythm(id: 68, genre: "8Beat", name: "8Beat8", signature: "4/4"),
        Rhythm(id: 69, genre: "8Beat", name: "8Beat9", signature: "4/4"),
        Rhythm(id: 70, genre: "8Beat", name: "8Beat10", signature: "4/4"),
        Rhythm(id: 71, genre: "16Beat", name: "16Beat1", signature: "4/4"),
        Rhythm(id: 72, genre: "16Beat", name: "16Beat2", signature: "4/4"),
        Rhythm(id: 73, genre: "16Beat", name: "16Beat3", signature: "4/4"),
        Rhythm(id: 74, genre: "16Beat", name: "16Beat4", signature: "4/4"),
        Rhythm(id: 75, genre: "16Beat", name: "16Beat5", signature: "4/4"),
        Rhythm(id: 76, genre: "16Beat", name: "16Beat6", signature: "4/4"),
        Rhythm(id: 77, genre: "16Beat", name: "16Beat7", signature: "4/4"),
        Rhythm(id: 78, genre: "16Beat", name: "16Beat8", signature: "4/4"),
        Rhythm(id: 79, genre: "16Beat", name: "16Beat9", signature: "4/4"),
        Rhythm(id: 80, genre: "16Beat", name: "16Beat10", signature: "4/4"),
        Rhythm(id: 81, genre: "4Beat", name: "4Beat1", signature: "4/4"),
        Rhythm(id: 82, genre: "4Beat", name: "4Beat2", signature: "4/4"),
        Rhythm(id: 83, genre: "4Beat", name: "4Beat3", signature: "4/4"),
        Rhythm(id: 84, genre: "4Beat", name: "4Beat4", signature: "4/4"),
        Rhythm(id: 85, genre: "4Beat", name: "4Beat5", signature: "4/4"),
        Rhythm(id: 86, genre: "4Beat", name: "4Beat6", signature: "4/4"),
        Rhythm(id: 87, genre: "4Beat", name: "4Beat7", signature: "4/4"),
        Rhythm(id: 88, genre: "4Beat", name: "4Beat8", signature: "4/4"),
        Rhythm(id: 89, genre: "4Beat", name: "4Beat9", signature: "4/4"),
        Rhythm(id: 90, genre: "4Beat", name: "4Beat10", signature: "4/4"),
        Rhythm(id: 91, genre: "Various Beat", name: "3/4 Beat1", signature: "3/4"),
        Rhythm(id: 92, genre: "Various Beat", name: "3/4 Beat2", signature: "3/4"),
        Rhythm(id: 93, genre: "Various Beat", name: "6/8 Beat1", signature: "6/8"),
        Rhythm(id: 94, genre: "Various Beat", name: "6/8 Beat2", signature: "6/8"),
        Rhythm(id: 95, genre: "Various Beat", name: "5/4 Beat", signature: "5/4"),
        Rhythm(id: 96, genre: "Various Beat", name: "6/4 Beat", signature: "6/4"),
        Rhythm(id: 97, genre: "Various Beat", name: "7/4 Beat", signature: "7/4"),
        Rhythm(id: 98, genre: "Various Beat", name: "9/8 Beat", signature: "9/8"),
        Rhythm(id: 99, genre: "Various Beat", name: "10/8 Beat", signature: "10/8"),
        Rhythm(id: 100, genre: "Various Beat", name: "11/8 Beat", signature: "11/8")
    ]

    static func rhythms(in genre: String) -> [Rhythm] {
        all.filter { $0.genre == genre }
    }

    /// "11 · Rock n' Roll" for logs; the plain number when it is not 1...100.
    static func label(_ number: Int) -> String {
        guard let rhythm = all.first(where: { $0.id == number }) else { return "\(number)" }
        return "\(number) · \(rhythm.name)"
    }
}
