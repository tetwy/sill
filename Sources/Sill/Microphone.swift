import Carbon.HIToolbox
import Combine
import CoreAudio
import IOKit.hidsystem
import SillCore

/// Mutes every microphone from the Dictation key. Uses the devices' own mute switch and never records.
final class Microphone: ObservableObject {
    @Published private(set) var muted = false
    /// False when mute is on but the microphone in use has no mute switch.
    @Published private(set) var muteWorks = true
    private(set) var enabled = false
    private var hotKey: EventHotKeyRef?
    private var installed = false

    func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        enabled = on
        if on {
            install()
            muted = isMuted(defaultInput()) ?? false
            let id = EventHotKeyID(signature: 0x5349_4C4C, id: 1)
            let status = RegisterEventHotKey(UInt32(kVK_F18), 0, id, GetApplicationEventTarget(), 0, &hotKey)
            if status != noErr { log.error("mute key: \(status)") }
        } else {
            if let hotKey { UnregisterEventHotKey(hotKey) }
            hotKey = nil
            // Nothing would be left to turn the microphone back on.
            if muted { toggle() }
        }
        remap(on)
    }

    func toggle() {
        muted.toggle()
        apply()
    }

    private func apply() {
        for device in inputDevices() { setMuted(device, muted) }
        muteWorks = !muted || isMuted(defaultInput()) == true
    }

    private func install() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, me in
            Unmanaged<Microphone>.fromOpaque(me!).takeUnretainedValue().toggle()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        // A microphone plugged in while mute is on must be muted too.
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice] {
            var a = address(selector)
            AudioObjectAddPropertyListenerBlock(system, &a, .main) { [weak self] _, _ in
                if let self, enabled, muted { apply() }
            }
        }
    }

    /// The remap is lost at restart, so it is set again each time Sill opens.
    private func remap(_ on: Bool) {
        let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
        let key = kIOHIDUserKeyUsageMapKey as CFString
        let map = IOHIDEventSystemClientCopyProperty(client, key) as? [[String: Int64]] ?? []
        if !IOHIDEventSystemClientSetProperty(client, key, KeyRemap.updated(map, on: on) as CFArray) { log.error("key remap failed") }
    }
}

private let system = AudioObjectID(kAudioObjectSystemObject)

private func address(_ selector: AudioObjectPropertySelector,
                     _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
    .init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

private func inputDevices() -> [AudioObjectID] {
    var a = address(kAudioHardwarePropertyDevices), size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(system, &a, 0, nil, &size, &ids) == noErr else { return [] }
    return ids.filter {
        var s = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput), size: UInt32 = 0
        return AudioObjectGetPropertyDataSize($0, &s, 0, nil, &size) == noErr && size > 0
    }
}

private func defaultInput() -> AudioObjectID {
    var a = address(kAudioHardwarePropertyDefaultInputDevice), id: AudioObjectID = 0, size: UInt32 = 4
    AudioObjectGetPropertyData(system, &a, 0, nil, &size, &id)
    return id
}

private func isMuted(_ device: AudioObjectID) -> Bool? {
    var a = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput), value: UInt32 = 0, size: UInt32 = 4
    return AudioObjectGetPropertyData(device, &a, 0, nil, &size, &value) == noErr ? value != 0 : nil
}

private func setMuted(_ device: AudioObjectID, _ on: Bool) {
    var a = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput), value: UInt32 = on ? 1 : 0
    AudioObjectSetPropertyData(device, &a, 0, nil, 4, &value)
}
