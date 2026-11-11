import AppKit
import CoreAudio

struct AudioFailure: LocalizedError {
  let message: String
  var errorDescription: String? { message }
}
protocol AudioScalar {}
extension UInt32: AudioScalar {}
extension Int32: AudioScalar {}
extension Float32: AudioScalar {}
struct Control {
  let element: AudioObjectPropertyElement
  let selector: AudioObjectPropertySelector
}
struct InputClient {
  let pid: Int32
  let name: String
  let devices: [AudioObjectID]?
}
struct InputActivity {
  let clients: [InputClient]
  let complete: Bool
}
final class Audio {
  func objects(
    _ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
    _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) -> [AudioObjectID]? {
    var a = address(selector, scope)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size) == noErr else { return nil }
    if size == 0 { return [] }
    guard size % 4 == 0 else { return nil }
    var result = [AudioObjectID](repeating: 0, count: Int(size) / 4)
    let status = result.withUnsafeMutableBytes {
      AudioObjectGetPropertyData(id, &a, 0, nil, &size, $0.baseAddress!)
    }
    guard status == noErr else { return nil }
    return Array(result.prefix(Int(size) / 4))
  }
  // Process objects report input IO without opening an audio stream.
  func inputActivity() -> InputActivity {
    guard #available(macOS 14.2, *),
      let processes = objects(
        AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList)
    else { return InputActivity(clients: [], complete: false) }
    var clients = [InputClient]()
    var complete = true
    for process in processes {
      guard
        let active = read(
          process, address(kAudioProcessPropertyIsRunningInput, kAudioObjectPropertyScopeGlobal),
          UInt32(0))
      else {
        complete = false
        continue
      }
      guard active != 0 else { continue }
      guard
        let pid = read(
          process, address(kAudioProcessPropertyPID, kAudioObjectPropertyScopeGlobal), Int32(0))
      else {
        complete = false
        continue
      }
      let bundleID = string(process, kAudioProcessPropertyBundleID)
      let running = NSRunningApplication(processIdentifier: pid)
      let name =
        running?.localizedName
        ?? (bundleID == "Unknown" || bundleID.isEmpty ? "Audio process \(pid)" : bundleID)
      let inputs = objects(process, kAudioProcessPropertyDevices, kAudioObjectPropertyScopeInput)
      if inputs == nil { complete = false }
      clients.append(InputClient(pid: pid, name: name, devices: inputs))
    }
    return InputActivity(clients: clients, complete: complete)
  }

  func address(
    _ s: AudioObjectPropertySelector,
    _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeInput,
    _ e: AudioObjectPropertyElement = 0
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: e)
  }
  func read<T: AudioScalar>(_ id: AudioObjectID, _ a: AudioObjectPropertyAddress, _ initial: T)
    -> T?
  {
    var a = a
    var v = initial
    var size = UInt32(MemoryLayout<T>.size)
    let status = withUnsafeMutablePointer(to: &v) {
      AudioObjectGetPropertyData(id, &a, 0, nil, &size, $0)
    }
    guard status == noErr else { return nil }
    return v
  }
  func write<T: AudioScalar>(_ id: AudioObjectID, _ c: Control, _ value: T) throws {
    var a = address(c.selector, kAudioObjectPropertyScopeInput, c.element)
    var v = value
    let status = withUnsafePointer(to: &v) {
      AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<T>.size), $0)
    }
    guard status == noErr else {
      throw AudioFailure(message: "CoreAudio refused the change (\(status)).")
    }
  }
  func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String {
    var a = address(selector, kAudioObjectPropertyScopeGlobal)
    var value: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    let status = withUnsafeMutablePointer(to: &value) {
      AudioObjectGetPropertyData(id, &a, 0, nil, &size, $0)
    }
    guard status == noErr, let value else { return "Unknown" }
    return value.takeRetainedValue() as String
  }
  func channels(_ id: AudioObjectID) -> Int {
    var a = address(kAudioDevicePropertyStreamConfiguration)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size) == noErr, size > 0 else { return 0 }
    let p = UnsafeMutableRawPointer.allocate(
      byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
    defer { p.deallocate() }
    guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, p) == noErr else { return 0 }
    return UnsafeMutableAudioBufferListPointer(p.assumingMemoryBound(to: AudioBufferList.self))
      .reduce(0) { $0 + Int($1.mNumberChannels) }
  }
  func devices() -> [AudioDeviceID] {
    var a = address(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
    var size: UInt32 = 0
    guard
      AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size)
        == noErr, size > 0
    else { return [] }
    var ids = [AudioDeviceID](repeating: 0, count: Int(size) / 4)
    let result = ids.withUnsafeMutableBytes {
      AudioObjectGetPropertyData(
        AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, $0.baseAddress!)
    }
    return result == noErr ? ids.filter { channels($0) > 0 } : []
  }
  var defaultInput: AudioDeviceID {
    read(
      AudioObjectID(kAudioObjectSystemObject),
      address(kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal), UInt32(0))
      ?? 0
  }
  func controls(_ id: AudioDeviceID, _ selector: AudioObjectPropertySelector) -> [Control] {
    func writable(_ e: UInt32) -> Bool {
      var a = address(selector, kAudioObjectPropertyScopeInput, e)
      var b: DarwinBoolean = false
      return AudioObjectHasProperty(id, &a) && AudioObjectIsPropertySettable(id, &a, &b) == noErr
        && b.boolValue
    }
    if writable(0) { return [Control(element: 0, selector: selector)] }
    let n = channels(id)
    guard n > 0 else { return [] }
    let all = (1...n).map { Control(element: UInt32($0), selector: selector) }
    return all.allSatisfy { writable($0.element) } ? all : []
  }
  func muted(_ id: AudioDeviceID, _ cs: [Control]) -> Bool? {
    guard !cs.isEmpty else { return nil }
    let values = cs.map {
      read(id, address($0.selector, kAudioObjectPropertyScopeInput, $0.element), UInt32(0))
    }
    guard values.allSatisfy({ $0 != nil }) else { return nil }
    return values.allSatisfy { $0! != 0 }
  }
  func volumes(_ id: AudioDeviceID, _ cs: [Control]) -> [Float32]? {
    guard !cs.isEmpty else { return nil }
    let v = cs.map {
      read(id, address($0.selector, kAudioObjectPropertyScopeInput, $0.element), Float32(0))
    }
    guard v.allSatisfy({ $0 != nil }) else { return nil }
    return v.map { $0! }
  }
}
