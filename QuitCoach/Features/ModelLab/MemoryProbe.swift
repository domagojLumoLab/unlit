import Darwin
import os

/// Reads the app's memory headroom so Model Lab can report peak usage.
struct MemoryProbe: Sendable {
    /// Bytes the app can still allocate before iOS terminates it
    /// (`os_proc_available_memory`; 0 where there is no limit, e.g. the simulator).
    func availableBytes() -> Int {
        Int(os_proc_available_memory())
    }

    /// Converts the lowest recorded `availableBytes()` into megabytes used:
    /// the app's limit is its current footprint plus what is still available,
    /// so peak usage is that limit minus the lowest headroom seen.
    func peakUsedMB(lowestAvailableBytes: Int) -> Int {
        let limit = footprintBytes() + availableBytes()
        return max(0, limit - lowestAvailableBytes) / 1_048_576
    }

    private func footprintBytes() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint) : 0
    }
}
