import CoreMIDI
import Foundation

/// Receives MIDI from all sources and dispatches Note/CC/Transport events.
final class MIDIInputManager: ObservableObject {

    var onNoteOn:    ((Int, Int, Int) -> Void)?   // channel, note, velocity
    var onNoteOff:   ((Int, Int) -> Void)?         // channel, note
    var onCC:        ((Int, Int, Int) -> Void)?    // channel, cc, value
    var onTransport: ((MIDITransportType) -> Void)?

    private var client: MIDIClientRef = 0
    private var inputPort: MIDIPortRef = 0

    init() {
        MIDIClientCreateWithBlock("FreeDJ" as CFString, &client) { [weak self] notification in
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
        for i in 0..<count {
            let src = MIDIGetSource(i)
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
            if bytes.count >= 3 {
                let status  = bytes[0]
                let type    = status & 0xF0
                let channel = Int(status & 0x0F) + 1
                let data1   = Int(bytes[1])
                let data2   = Int(bytes[2])

                DispatchQueue.main.async {
                    switch type {
                    case 0x90 where data2 > 0: self.onNoteOn?(channel, data1, data2)
                    case 0x80, 0x90:           self.onNoteOff?(channel, data1)
                    case 0xB0:                 self.onCC?(channel, data1, data2)
                    default: break
                    }

                    // Transport
                    switch status {
                    case 0xFA: self.onTransport?(.start)
                    case 0xFC: self.onTransport?(.stop)
                    case 0xFB: self.onTransport?(.cont)
                    default: break
                    }
                }
            }
            packet = MIDIEventPacketNext(&packet).pointee
        }
    }
}
