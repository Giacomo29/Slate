import Foundation
import Darwin

final class SystemMetrics {
    private var previous: [UInt32]?
    private func cpu() -> Int {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return -1 }
        let ticks = [info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3]
        defer { previous = ticks }
        guard let old = previous else { return -1 }
        let d = zip(ticks,old).map { UInt64($0.0 &- $0.1) }
        let total = d.reduce(0,+)
        return total == 0 ? -1 : Int((total-d[2])*100/total)
    }
    private func ram() -> Int {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &vm) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return -1 }
        var size: vm_size_t = 0
        guard host_page_size(mach_host_self(), &size) == KERN_SUCCESS else { return -1 }
        // Approximation of resident non-reclaimable memory, not Activity Monitor's exact value.
        let used = UInt64(size)*(UInt64(vm.active_count)+UInt64(vm.wire_count)+UInt64(vm.compressor_page_count))
        return min(100, Int(used*100/ProcessInfo.processInfo.physicalMemory))
    }
    func packet() -> [String:Any] {
        ["type":"metrics","cpu":cpu(),"ram":ram(),"thermal":ProcessInfo.processInfo.thermalState.rawValue]
    }
}
