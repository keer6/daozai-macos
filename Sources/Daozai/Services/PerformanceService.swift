import Foundation
import Darwin
import IOKit
import DaozaiCore

/// Real native macOS system performance sampler (CPU per-core, Memory, Disk I/O, Network throughput).
public final class PerformanceService: @unchecked Sendable {
    private var prevCPUInfo: processor_info_array_t?
    private var prevCPUInfoCount: mach_msg_type_number_t = 0
    private var prevNetBytes: (inBytes: UInt64, outBytes: UInt64, time: Date)?
    private var prevDiskBytes: (readBytes: UInt64, writeBytes: UInt64, time: Date)?

    public init() {
        _ = sampleCPU()
        _ = sampleNetwork()
        _ = sampleDisk()
    }

    deinit {
        if let prevCPUInfo {
            let size = Int(prevCPUInfoCount) * MemoryLayout<integer_t>.stride
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: prevCPUInfo), vm_size_t(size))
        }
    }

    public func sample() -> PerformanceSnapshot {
        var snap = PerformanceSnapshot()
        let (totalCPU, perCore) = sampleCPU()
        snap.cpuUsage = totalCPU
        snap.perCoreUsage = perCore
        snap.cpuCores = max(perCore.count, ProcessInfo.processInfo.processorCount)

        let (usedGB, totalGB, memPct) = sampleMemory()
        snap.memoryUsedGB = usedGB
        snap.memoryTotalGB = totalGB
        snap.memoryPercent = memPct

        let (readMBs, writeMBs) = sampleDisk()
        snap.diskReadMBs = readMBs
        snap.diskWriteMBs = writeMBs

        let (downKBs, upKBs) = sampleNetwork()
        snap.netDownKBs = downKBs
        snap.netUpKBs = upKBs

        let (bat, charging) = SystemEventMonitor.readBattery()
        snap.batteryPercent = bat
        snap.isCharging = charging
        return snap
    }

    // MARK: - CPU via Mach host_processor_info

    private func sampleCPU() -> (Double, [Double]) {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let err = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCPUInfo
        )
        guard err == KERN_SUCCESS, let cpuInfo else {
            return (0, [])
        }

        var perCore: [Double] = []
        var totalUsed: Double = 0
        var totalAll: Double = 0

        let count = Int(numCPUs)
        for i in 0..<count {
            let base = Int(CPU_STATE_MAX) * i
            let user = Double(cpuInfo[base + Int(CPU_STATE_USER)])
            let sys = Double(cpuInfo[base + Int(CPU_STATE_SYSTEM)])
            let nice = Double(cpuInfo[base + Int(CPU_STATE_NICE)])
            let idle = Double(cpuInfo[base + Int(CPU_STATE_IDLE)])

            let used: Double
            let total: Double
            if let prev = prevCPUInfo, Int(prevCPUInfoCount) >= base + Int(CPU_STATE_MAX) {
                let dUser = user - Double(prev[base + Int(CPU_STATE_USER)])
                let dSys = sys - Double(prev[base + Int(CPU_STATE_SYSTEM)])
                let dNice = nice - Double(prev[base + Int(CPU_STATE_NICE)])
                let dIdle = idle - Double(prev[base + Int(CPU_STATE_IDLE)])
                used = max(0, dUser + dSys + dNice)
                total = max(0, used + dIdle)
            } else {
                used = max(0, user + sys + nice)
                total = max(0, used + idle)
            }

            let pct = total > 0 ? min(100, (used / total) * 100.0) : 0
            perCore.append(pct)
            totalUsed += used
            totalAll += total
        }

        if let prev = prevCPUInfo {
            let prevSize = Int(prevCPUInfoCount) * MemoryLayout<integer_t>.stride
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: prev), vm_size_t(prevSize))
        }
        prevCPUInfo = cpuInfo
        prevCPUInfoCount = numCPUInfo

        let overall = totalAll > 0 ? min(100, (totalUsed / totalAll) * 100.0) : 0
        return (overall, perCore)
    }

    // MARK: - Memory via Mach host_statistics64

    private func sampleMemory() -> (usedGB: Double, totalGB: Double, percent: Double) {
        let totalBytes = Double(ProcessInfo.processInfo.physicalMemory)
        let totalGB = totalBytes / 1_073_741_824.0

        var vmStat = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &vmStat) { ptr -> kern_return_t in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            return (0, totalGB, 0)
        }

        let pageSize = Double(vm_kernel_page_size)
        let active = Double(vmStat.active_count) * pageSize
        let wired = Double(vmStat.wire_count) * pageSize
        let compressed = Double(vmStat.compressor_page_count) * pageSize
        let usedBytes = active + wired + compressed
        let usedGB = usedBytes / 1_073_741_824.0
        let pct = totalBytes > 0 ? min(100, (usedBytes / totalBytes) * 100.0) : 0
        return (usedGB, totalGB, pct)
    }

    // MARK: - Network throughput via getifaddrs

    private func sampleNetwork() -> (downKBs: Double, upKBs: Double) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return (0, 0) }
        defer { freeifaddrs(first) }

        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            if isUp && !isLoopback,
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let dataPtr = current.pointee.ifa_data {
                let data = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                totalIn &+= UInt64(data.ifi_ibytes)
                totalOut &+= UInt64(data.ifi_obytes)
            }
            ptr = current.pointee.ifa_next
        }

        let now = Date()
        defer { prevNetBytes = (totalIn, totalOut, now) }
        guard let prev = prevNetBytes else { return (0, 0) }
        let dt = now.timeIntervalSince(prev.time)
        guard dt > 0.05 else { return (0, 0) }

        let dIn = totalIn >= prev.inBytes ? Double(totalIn - prev.inBytes) : 0
        let dOut = totalOut >= prev.outBytes ? Double(totalOut - prev.outBytes) : 0
        return ((dIn / 1024.0) / dt, (dOut / 1024.0) / dt)
    }

    // MARK: - Disk I/O via IOKit IOBlockStorageDriver

    private func sampleDisk() -> (readMBs: Double, writeMBs: Double) {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("IOBlockStorageDriver") else { return (0, 0) }
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return (0, 0)
        }
        defer { IOObjectRelease(iterator) }

        var totalRead: UInt64 = 0
        var totalWrite: UInt64 = 0

        var service = IOIteratorNext(iterator)
        while service != 0 {
            var propsRef: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let props = propsRef?.takeRetainedValue() as? [String: Any],
               let stats = props["Statistics"] as? [String: Any] {
                if let r = stats["Bytes (Read)"] as? UInt64 { totalRead &+= r }
                if let w = stats["Bytes (Write)"] as? UInt64 { totalWrite &+= w }
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }

        let now = Date()
        defer { prevDiskBytes = (totalRead, totalWrite, now) }
        guard let prev = prevDiskBytes else { return (0, 0) }
        let dt = now.timeIntervalSince(prev.time)
        guard dt > 0.05 else { return (0, 0) }

        let dRead = totalRead >= prev.readBytes ? Double(totalRead - prev.readBytes) : 0
        let dWrite = totalWrite >= prev.writeBytes ? Double(totalWrite - prev.writeBytes) : 0
        return ((dRead / 1_048_576.0) / dt, (dWrite / 1_048_576.0) / dt)
    }
}
