import CoreMIDI
import Foundation
import os.log

private let midiLog = OSLog(subsystem: "com.freedj", category: "MIDI")
final class MIDIInputManager: ObservableObject {

    var onNoteOn:    ((Int, Int, Int) -> Void)?   // channel, note, velocity
    var onNoteOff:   ((Int, Int) -> Void)?         // channel, note
    var onCC:        ((Int, Int, Int) -> Void)?    // channel, cc, value
    var onTransport: ((MIDITransportType) -> Void)?

    private var client: MIDIClientRef = 0
    private var inputPort: MIDIPortRef = 0

    init() {
        os_log("[MIDI] Initializing MIDIInputManager", log: midiLog)
        MIDIClientCreateWithBlock("FreeDJ" as CFString, &client) { [weak self] notification in
            os_log("[MIDI] Setup changed notification", log: midiLog)
            if notification.pointee.messageID == .msgSetupChanged { self?.reconnect() }
        }
        createPort()
        connectSources()
    }

    private func createPort() {
        MIDIInputPortCreateWithProtocol(client, "FreeDJIn" as CFString, ._1_0, &inputPort) { [weak self] evtList, _ in
            self?.handleEventList(evtList)
        }
    }

    private func connectSources() {
        let count = MIDIGetNumberOfSources()
        os_log("[MIDI] Found %d MIDI sources", log: midiLog, type: .info, count)
        for i in 0..<count {
            let src = MIDIGetSource(i)
            var name: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(src, kMIDIPropertyDisplayName, &name)
            let displayName = name?.takeRetainedValue() as String? ?? "Unknown"
            os_log("[MIDI] Connecting to source: %{public}@", log: midiLog, displayName)
            MIDIPortConnectSource(inputPort, src, nil)
        }
    }

    private func reconnect() {
        MIDIPortDispose(inputPort)
        createPort()
        connectSources()
    }

    private func handleEventList(_ evtList: UnsafePointer<MIDIEventList>) {
        var packet = evtList.pointee.packet
        for _ in 0..<evtList.pointee.numPackets {
            let bytes = withUnsafeBytes(of: packet.words) { Array($0.prefix(Int(packet.wordCount) * 4)) }
            
            if bytes.count >= 4 {
                let status = bytes[2]
                let type = status & 0xF0
                let channel = Int(status & 0x0F) + 1
                let controlID = Int(bytes[1])
                let value = Int(bytes[0])
                
                DispatchQueue.main.async {
                    switch type {
                    case 0xB0:
                        self.onCC?(channel, controlID, value)
                    case 0x90 where value > 0:
                        self.onNoteOn?(channel, controlID, value)
                    case 0x80, 0x90:
                        self.onNoteOff?(channel, controlID)
                    default:
                        break
                    }

                    // Transport
                    switch status {
                    case 0xFA: 
                        self.onTransport?(.start)
                    case 0xFC:
                        self.onTransport?(.stop)
                    case 0xFB:
                        self.onTransport?(.cont)
                    default: break
                    }
                }
            }
            packet = MIDIEventPacketNext(&packet).pointee
        }
    }
}
