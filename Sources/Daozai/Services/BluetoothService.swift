import Foundation
import IOKit
import IOBluetooth
import DaozaiCore

/// Native macOS Bluetooth & Wireless peripheral battery monitor.
/// Combines IOKit HID battery properties (Magic Mouse/Keyboard/Trackpad, BLE HID)
/// with `system_profiler SPBluetoothDataType` (AirPods Left/Right/Case & Bluetooth audio).
public final class BluetoothService: @unchecked Sendable {
    private let workQueue = DispatchQueue(label: "com.daozai.bluetooth-service", qos: .utility)

    public init() {}

    public func scanDevices(completion: @escaping @Sendable ([BluetoothDeviceInfo]) -> Void) {
        workQueue.async {
            var byName: [String: BluetoothDeviceInfo] = [:]

            // 1. Fast IOKit scan for AppleDeviceManagementHIDEventService & IOHIDDevice battery percent
            for device in Self.scanIOKitHIDBatteries() {
                byName[device.name.lowercased()] = device
            }

            // 2. IOBluetooth paired connected devices
            if let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] {
                for dev in paired where dev.isConnected() {
                    let name = dev.name ?? "蓝牙设备"
                    let key = name.lowercased()
                    if byName[key] == nil {
                        byName[key] = BluetoothDeviceInfo(
                            id: dev.addressString ?? key,
                            name: name,
                            connected: true,
                            batteryPercent: nil,
                            sourceLabel: "蓝牙"
                        )
                    }
                }
            }

            // 3. system_profiler SPBluetoothDataType -json for AirPods L/R/Case & headset battery levels
            for profDev in Self.scanSystemProfilerBluetooth() {
                let key = profDev.name.lowercased()
                if var existing = byName[key] {
                    existing.batteryPercent = existing.batteryPercent ?? profDev.batteryPercent
                    existing.leftBattery = existing.leftBattery ?? profDev.leftBattery
                    existing.rightBattery = existing.rightBattery ?? profDev.rightBattery
                    existing.caseBattery = existing.caseBattery ?? profDev.caseBattery
                    byName[key] = existing
                } else {
                    byName[key] = profDev
                }
            }

            let sorted = byName.values.sorted { lhs, rhs in
                let lHasBat = lhs.primaryBattery != nil
                let rHasBat = rhs.primaryBattery != nil
                if lHasBat != rHasBat { return lHasBat }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
            completion(sorted)
        }
    }

    private static func scanIOKitHIDBatteries() -> [BluetoothDeviceInfo] {
        var results: [BluetoothDeviceInfo] = []
        let serviceClasses = ["AppleDeviceManagementHIDEventService", "IOBluetoothHIDDriver"]

        for cls in serviceClasses {
            var iterator: io_iterator_t = 0
            guard let matching = IOServiceMatching(cls),
                  IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS
            else { continue }
            defer { IOObjectRelease(iterator) }

            var entry = IOIteratorNext(iterator)
            while entry != 0 {
                var propsRef: Unmanaged<CFMutableDictionary>?
                if IORegistryEntryCreateCFProperties(entry, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                   let props = propsRef?.takeRetainedValue() as? [String: Any],
                   let battery = props["BatteryPercent"] as? Int,
                   battery >= 0 && battery <= 100 {
                    let product = (props["Product"] as? String)
                        ?? (props["DeviceName"] as? String)
                        ?? "无线外设"
                    let addr = (props["DeviceAddress"] as? String) ?? product
                    let transport = (props["Transport"] as? String) ?? "蓝牙"
                    results.append(BluetoothDeviceInfo(
                        id: addr,
                        name: product,
                        connected: true,
                        batteryPercent: battery,
                        sourceLabel: transport == "USB" ? "2.4G / USB" : "蓝牙"
                    ))
                }
                IOObjectRelease(entry)
                entry = IOIteratorNext(iterator)
            }
        }
        return results
    }

    private static func scanSystemProfilerBluetooth() -> [BluetoothDeviceInfo] {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        proc.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            return []
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let btList = root["SPBluetoothDataType"] as? [[String: Any]]
        else { return [] }

        var devices: [BluetoothDeviceInfo] = []
        for entry in btList {
            guard let connectedList = entry["device_connected"] as? [[String: Any]] else { continue }
            for item in connectedList {
                for (name, value) in item {
                    guard let info = value as? [String: Any] else { continue }
                    let addr = (info["device_address"] as? String) ?? name
                    let mainBat = parsePercent(info["device_batteryLevelMain"] as? String)
                    let leftBat = parsePercent(info["device_batteryLevelLeft"] as? String)
                    let rightBat = parsePercent(info["device_batteryLevelRight"] as? String)
                    let caseBat = parsePercent(info["device_batteryLevelCase"] as? String)
                    devices.append(BluetoothDeviceInfo(
                        id: addr,
                        name: name,
                        connected: true,
                        batteryPercent: mainBat,
                        leftBattery: leftBat,
                        rightBattery: rightBat,
                        caseBattery: caseBat,
                        sourceLabel: "蓝牙"
                    ))
                }
            }
        }
        return devices
    }

    private static func parsePercent(_ text: String?) -> Int? {
        guard let text else { return nil }
        let digits = text.filter(\.isNumber)
        return Int(digits)
    }
}
