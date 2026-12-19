import Foundation
import AppKit
import CoreAudio
import AudioToolbox
import IOKit.ps
import Network
import Carbon
import DaozaiCore

/// Monitors native macOS system signals: volume/mute, Caps Lock, battery/charging, network, and idle seconds.
@MainActor
public final class SystemEventMonitor {
    public var onVolumeChanged: ((Double, Bool) -> Void)?
    public var onBrightnessChanged: ((Double) -> Void)?
    public var onInputSourceChanged: ((InputSourceInfo) -> Void)?
    public var onCapsLockChanged: ((Bool) -> Void)?
    public var onNetworkChanged: ((Bool, String) -> Void)?
    public var onBatteryChanged: ((Int?, Bool, Bool) -> Void)? // percent, isCharging, chargingStateChanged
    public var onScreenLockChanged: ((Bool) -> Void)?

    public private(set) var volume: Double = 0.5
    public private(set) var isMuted: Bool = false
    public private(set) var brightness: Double? = nil
    public private(set) var inputSource: InputSourceInfo? = nil
    public private(set) var capsLockOn: Bool = false
    public private(set) var networkConnected: Bool = true
    public private(set) var networkKind: String = "Wi-Fi"
    public private(set) var batteryPercent: Int? = nil
    public private(set) var isCharging: Bool = false
    public private(set) var screenLocked: Bool = false

    private let pathMonitor = NWPathMonitor()
    private let pathQueue = DispatchQueue(label: "com.daozai.network-monitor")
    private let brightnessReader = DisplayBrightnessReader()
    private var pollTimer: Timer?
    private var initialized = false

    public init() {
        let initialVol = Self.readSystemVolume()
        volume = initialVol.0
        isMuted = initialVol.1
        brightness = brightnessReader.readMainBrightness()
        inputSource = Self.readCurrentInputSource()
        capsLockOn = NSEvent.modifierFlags.contains(.capsLock)
        let initialBat = Self.readBattery()
        batteryPercent = initialBat.0
        isCharging = initialBat.1
    }

    public func start() {
        startNetworkMonitor()
        startLockMonitor()
        startInputSourceMonitor()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollTick()
            }
        }
        initialized = true
    }

    public func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        pathMonitor.cancel()
        DistributedNotificationCenter.default().removeObserver(self)
    }

    private func startLockMonitor() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.screenLocked = true
                self?.onScreenLockChanged?(true)
            }
        }
        dnc.addObserver(forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.screenLocked = false
                self?.onScreenLockChanged?(false)
            }
        }
    }

    private func startInputSourceMonitor() {
        let dnc = DistributedNotificationCenter.default()
        let name = NSNotification.Name(rawValue: kTISNotifySelectedKeyboardInputSourceChanged as String)
        dnc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.checkInputSourceChange()
            }
        }
    }

    private func checkInputSourceChange() {
        guard let next = Self.readCurrentInputSource() else { return }
        if next.sourceID != inputSource?.sourceID {
            inputSource = next
            if initialized {
                onInputSourceChanged?(next)
            }
        }
    }

    public static func readCurrentInputSource() -> InputSourceInfo? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        let idPtr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
        let namePtr = TISGetInputSourceProperty(source, kTISPropertyLocalizedName)
        let sourceID = idPtr.map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } ?? ""
        let localizedName = namePtr.map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } ?? ""
        guard !sourceID.isEmpty else { return nil }
        return InputSourceClassifier.classify(sourceID: sourceID, localizedName: localizedName)
    }

    private func startNetworkMonitor() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            let kind: String
            if path.usesInterfaceType(.wifi) {
                kind = "Wi-Fi"
            } else if path.usesInterfaceType(.wiredEthernet) {
                kind = "以太网"
            } else {
                kind = "网络"
            }
            Task { @MainActor in
                guard let self else { return }
                let changed = self.networkConnected != connected || (connected && self.networkKind != kind)
                self.networkConnected = connected
                self.networkKind = kind
                if self.initialized && changed {
                    self.onNetworkChanged?(connected, kind)
                }
            }
        }
        pathMonitor.start(queue: pathQueue)
    }

    private func pollTick() {
        // 1. Volume & Mute
        let (newVol, newMuted) = Self.readSystemVolume()
        if abs(newVol - volume) >= 0.015 || newMuted != isMuted {
            volume = newVol
            isMuted = newMuted
            if initialized {
                onVolumeChanged?(newVol, newMuted)
            }
        }

        // 1.5. Screen Brightness (built-in Apple display via safe dynamic DisplayServices lookup)
        if let newB = brightnessReader.readMainBrightness() {
            if let prevB = brightness, abs(newB - prevB) >= 0.015 {
                brightness = newB
                if initialized {
                    onBrightnessChanged?(newB)
                }
            } else if brightness == nil {
                brightness = newB
            }
        }

        // 2. Input Source (fallback check) & Caps Lock
        checkInputSourceChange()
        let caps = NSEvent.modifierFlags.contains(.capsLock)
        if caps != capsLockOn {
            capsLockOn = caps
            if initialized {
                onCapsLockChanged?(caps)
            }
        }

        // 3. Battery & Power source
        let (bat, charging) = Self.readBattery()
        let chargingChanged = charging != isCharging
        if bat != batteryPercent || chargingChanged {
            batteryPercent = bat
            isCharging = charging
            if initialized {
                onBatteryChanged?(bat, charging, chargingChanged)
            }
        }
    }

    public static func systemIdleSeconds() -> Double {
        let types: [CGEventType] = [.mouseMoved, .leftMouseDown, .keyDown, .scrollWheel]
        let times = types.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }
        return times.min() ?? 0
    }

    // MARK: - CoreAudio Volume Read & Write

    private static func defaultOutputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        return status == noErr ? deviceID : nil
    }

    public static func readSystemVolume() -> (Double, Bool) {
        guard let deviceID = defaultOutputDeviceID() else { return (0.5, false) }

        var volumeFloat: Float32 = 0.5
        var size = UInt32(MemoryLayout<Float32>.size)
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        let hasVol = AudioObjectHasProperty(deviceID, &volAddr)
        if hasVol {
            AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &size, &volumeFloat)
        } else {
            // Fallback to channel 1 scalar volume
            volAddr.mSelector = kAudioDevicePropertyVolumeScalar
            volAddr.mElement = 1
            AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &size, &volumeFloat)
        }

        var mutedUInt: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &muteAddr) {
            AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &muteSize, &mutedUInt)
        }
        return (Double(max(0, min(1, volumeFloat))), mutedUInt != 0)
    }

    public static func setSystemVolume(_ value: Double) {
        guard let deviceID = defaultOutputDeviceID() else { return }
        var vol = Float32(max(0, min(1, value)))
        let size = UInt32(MemoryLayout<Float32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &addr) {
            AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &vol)
        }
    }

    public static func toggleMute() {
        guard let deviceID = defaultOutputDeviceID() else { return }
        let (_, currentlyMuted) = readSystemVolume()
        var next: UInt32 = currentlyMuted ? 0 : 1
        let size = UInt32(MemoryLayout<UInt32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &addr) {
            AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &next)
        }
    }

    // MARK: - IOKit Battery

    nonisolated public static func readBattery() -> (Int?, Bool) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef]
        else { return (nil, false) }

        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            if let current = desc[kIOPSCurrentCapacityKey as String] as? Int,
               let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int,
               maxCap > 0 {
                let pct = Int(round(Double(current) / Double(maxCap) * 100.0))
                let state = desc[kIOPSPowerSourceStateKey as String] as? String
                let charging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? (state == kIOPSACPowerValue as String)
                return (pct, charging)
            }
        }
        return (nil, false)
    }
}

/// Safe dynamic screen brightness reader (`DisplayServicesGetBrightness`, zero private-header linking).
private final class DisplayBrightnessReader {
    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32

    private let handle: UnsafeMutableRawPointer?
    private let getBrightness: GetBrightnessFn?

    init() {
        let h = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
        self.handle = h
        if let h, let sym = dlsym(h, "DisplayServicesGetBrightness") {
            self.getBrightness = unsafeBitCast(sym, to: GetBrightnessFn.self)
        } else {
            self.getBrightness = nil
        }
    }

    deinit {
        if let handle { dlclose(handle) }
    }

    func readMainBrightness() -> Double? {
        guard let getBrightness else { return nil }
        var value: Float = 0
        let rc = getBrightness(CGMainDisplayID(), &value)
        guard rc == 0, value.isFinite else { return nil }
        return Double(max(0, min(1, value)))
    }
}
