// Thu thập số liệu hệ thống trên macOS, trả về đúng cấu trúc `state` như system-hud/sensors.js của bản Ubuntu
// để hud.js vẽ nguyên văn. Không cần quyền root.
//  - CPU: host_processor_info (từng nhân), getloadavg, top (số tiến trình / luồng, vì top có setuid)
//  - RAM: host_statistics64 + vm.swapusage
//  - GPU: IOAccelerator "PerformanceStatistics"; nhiệt độ qua IOHIDEventSystem; quạt + công suất qua AppleSMC
//  - Ổ đĩa: getfsstat + IOBlockStorageDriver "Statistics"
//  - Mạng: SCDynamicStore (card mặc định), sysctl NET_RT_IFLIST2 (bộ đếm 64 bit, tốc độ link)

import Darwin
import Foundation
import IOKit
import SystemConfiguration

let HISTORY = 60

private func push(_ arr: inout [Double], _ v: Double) {
    arr.append(v)
    if arr.count > HISTORY { arr.removeFirst(arr.count - HISTORY) }
}

private func sysctlString(_ name: String) -> String? {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    var buf = [CChar](repeating: 0, count: size)
    guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
    return String(cString: buf)
}

private func sysctlInt<T: FixedWidthInteger>(_ name: String, _ type: T.Type) -> T? {
    var v: T = 0
    var size = MemoryLayout<T>.size
    return sysctlbyname(name, &v, &size, nil, 0) == 0 ? v : nil
}

// MARK: - Nhiệt độ (IOHIDEventSystem)

final class Thermal {
    private let client: AnyObject?
    private var services: [(name: String, svc: AnyObject)] = []

    init() {
        client = IOHIDEventSystemClientCreate(kCFAllocatorDefault)
        guard let client else { return }
        let match: [String: Any] = ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5]
        _ = IOHIDEventSystemClientSetMatching(client, match as CFDictionary)
        let list = (IOHIDEventSystemClientCopyServices(client) as? [AnyObject]) ?? []
        for svc in list {
            let name = IOHIDServiceClientCopyProperty(svc, "Product" as CFString) as? String ?? ""
            if !name.isEmpty { services.append((name, svc)) }
        }
    }

    /// Đọc mọi cảm biến một lần: tên -> °C (bỏ giá trị vô lý)
    func read() -> [String: Double] {
        var out: [String: Double] = [:]
        for (name, svc) in services {
            guard let ev = IOHIDServiceClientCopyEvent(svc, Int64(HUD_IOHID_EVENT_TYPE_TEMPERATURE), 0, 0) else { continue }
            let t = IOHIDEventGetFloatValue(ev, Int32(HUD_IOHID_TEMPERATURE_FIELD))
            if t > 0 && t < 150 { out[name] = t }
        }
        return out
    }

    static func max(_ temps: [String: Double], _ match: (String) -> Bool) -> Double? {
        temps.filter { match($0.key) }.values.max()
    }
}

// MARK: - AppleSMC (quạt, công suất)

final class SMC {
    private var conn: io_connect_t = 0

    init() {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard svc != 0 else { return }
        if IOServiceOpen(svc, mach_task_self_, 0, &conn) != kIOReturnSuccess { conn = 0 }
        IOObjectRelease(svc)
    }

    deinit {
        if conn != 0 { IOServiceClose(conn) }
    }

    private static func fourCC(_ s: String) -> UInt32 { s.utf8.reduce(0) { ($0 << 8) | UInt32($1) } }

    private func call(_ input: inout HudSMCKeyData) -> HudSMCKeyData? {
        var output = HudSMCKeyData()
        var size = MemoryLayout<HudSMCKeyData>.stride
        let r = IOConnectCallStructMethod(conn, 2, &input, MemoryLayout<HudSMCKeyData>.stride, &output, &size)
        return r == kIOReturnSuccess && output.result == 0 ? output : nil
    }

    /// Đọc khoá kiểu "flt " (số thực 4 byte), kiểu ui8/ui16 cũng chấp nhận
    func float(_ key: String) -> Double? {
        guard conn != 0 else { return nil }
        var info = HudSMCKeyData()
        info.key = SMC.fourCC(key)
        info.data8 = 9 // đọc thông tin khoá
        guard let ki = call(&info) else { return nil }
        var rd = HudSMCKeyData()
        rd.key = SMC.fourCC(key)
        rd.keyInfo.dataSize = ki.keyInfo.dataSize
        rd.data8 = 5 // đọc giá trị
        guard let o = call(&rd) else { return nil }
        var bytes = o.bytes
        let type = ki.keyInfo.dataType
        return withUnsafeBytes(of: &bytes) { raw -> Double? in
            switch type {
            case SMC.fourCC("flt "): return Double(raw.load(as: Float.self))
            case SMC.fourCC("ui8 "): return Double(raw[0])
            case SMC.fourCC("ui16"): return Double(UInt16(raw[0]) << 8 | UInt16(raw[1]))
            default: return nil
            }
        }
    }
}

// MARK: - Ổ đĩa vật lý (IOKit)

private struct PhysDisk {
    let name: String   // disk0
    let model: String  // APPLE SSD AP0256Q
    let driverID: UInt64
}

private func ioProp(_ entry: io_registry_entry_t, _ key: String) -> Any? {
    IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
}

/// Lần ngược từ IOMedia của phân vùng (vd disk3s1s1, ổ APFS ảo) lên IOBlockStorageDriver của ổ vật lý
private func physicalDisk(bsd: String) -> PhysDisk? {
    var entry = IOServiceGetMatchingService(kIOMainPortDefault, IOBSDNameMatching(kIOMainPortDefault, 0, bsd))
    guard entry != 0 else { return nil }
    for _ in 0..<24 {
        if IOObjectConformsTo(entry, "IOBlockStorageDriver") != 0 {
            defer { IOObjectRelease(entry) }
            var id: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(entry, &id)
            // ổ nguyên (con của driver) có BSD name diskN
            var name = bsd
            var it: io_iterator_t = 0
            if IORegistryEntryGetChildIterator(entry, kIOServicePlane, &it) == KERN_SUCCESS {
                while case let child = IOIteratorNext(it), child != 0 {
                    if let n = ioProp(child, "BSD Name") as? String { name = n }
                    IOObjectRelease(child)
                }
                IOObjectRelease(it)
            }
            var model = name
            var parent: io_registry_entry_t = 0
            if IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent) == KERN_SUCCESS {
                if let dc = ioProp(parent, "Device Characteristics") as? [String: Any],
                   let p = dc["Product Name"] as? String {
                    model = p.trimmingCharacters(in: .whitespaces)
                }
                IOObjectRelease(parent)
            }
            return PhysDisk(name: name, model: model, driverID: id)
        }
        var parent: io_registry_entry_t = 0
        let r = IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent)
        IOObjectRelease(entry)
        guard r == KERN_SUCCESS else { return nil }
        entry = parent
    }
    IOObjectRelease(entry)
    return nil
}

private struct DiskStat { var rd: Double; var wr: Double; var busyNs: Double }

private func diskStats(driverID: UInt64) -> DiskStat? {
    let entry = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(driverID))
    guard entry != 0 else { return nil }
    defer { IOObjectRelease(entry) }
    guard let st = ioProp(entry, "Statistics") as? [String: Any] else { return nil }
    let n = { (k: String) in (st[k] as? NSNumber)?.doubleValue ?? 0 }
    return DiskStat(rd: n("Bytes (Read)"), wr: n("Bytes (Write)"),
                    busyNs: n("Total Time (Read)") + n("Total Time (Write)"))
}

// MARK: - Sensors

final class Sensors {
    var state: [String: Any] = [:]

    private var tick = 0
    private var cpu = (usage: 0.0, perCore: [Double](), history: [Double](), load: [0.0, 0.0, 0.0],
                       procs: 0, threads: 0, temp: Double?.none)
    private var mem = (history: [Double](), last: [String: Any]())
    private var gpuHist: [Double] = []
    private var gpuName = ""
    private var gpuCores = 0
    private var prevTicks: [[UInt32]] = []
    private var prevTime = 0.0
    private let thermal = Thermal()
    private let smc = SMC()
    private var fanMax: Double?

    private struct DiskEntry {
        var name: String, mount: String, device: String, driverID: UInt64
        var total: Double, used: Double
        var readRate = 0.0, writeRate = 0.0, active: Double? = nil, temp: Double? = nil
    }
    private var disks: [DiskEntry] = []
    private var prevDisk: [String: DiskStat] = [:]
    private var rootReadHist: [Double] = [], rootWriteHist: [Double] = []
    private var bsdCache: [String: PhysDisk?] = [:]

    private var net = (iface: "", ip: "", rxRate: 0.0, txRate: 0.0, rxTotal: 0.0, txTotal: 0.0, linkSpeed: 0.0,
                       rxHist: [Double](), txHist: [Double]())
    private var prevNet: (rx: Double, tx: Double)?

    private let cpuModel: String
    private let threadsCount: Int
    private let osName: String
    private let kernel: String
    private var hostname: String

    /// Tên máy cho tiêu đề HUD: macOS đặt kiểu "Mac-mini-cua-an" / "MacBook-Pro-of-an", bỏ phần chung chung
    /// phía trước cho khỏi đè lên đồng hồ (tiêu đề chỉ chứa được khoảng 14 ký tự). Đặt "hostname" trong
    /// config.json để tự chọn tên.
    static var hostOverride = ""
    static func shortHost(_ full: String) -> String {
        if !hostOverride.isEmpty { return hostOverride }
        let generic: Set<String> = ["mac", "mini", "macbook", "pro", "air", "imac", "studio", "cua", "của", "of", "de", "s"]
        var parts = full.split(separator: "-").map(String.init)
        while parts.count > 1, generic.contains(parts[0].lowercased()) { parts.removeFirst() }
        let name = parts.joined(separator: "-")
        return name.count > 14 ? String(name.prefix(14)) : name
    }

    init() {
        cpuModel = sysctlString("machdep.cpu.brand_string") ?? "CPU"
        threadsCount = Int(sysctlInt("hw.logicalcpu", Int32.self) ?? 0)
        let v = ProcessInfo.processInfo.operatingSystemVersion
        osName = "macOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
        var u = utsname()
        uname(&u)
        kernel = withUnsafeBytes(of: &u.release) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        hostname = Sensors.shortHost(SCDynamicStoreCopyLocalHostName(nil) as String? ?? ProcessInfo.processInfo.hostName)

        // GPU: tên chip và số nhân từ IOAccelerator
        let acc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
        if acc != 0 {
            gpuName = ioProp(acc, "model") as? String ?? ""
            gpuCores = (ioProp(acc, "gpu-core-count") as? NSNumber)?.intValue ?? 0
            IOObjectRelease(acc)
        }
        fanMax = smc.float("F0Mx")
        findDisks()
        readProcCount()
    }

    func update() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = prevTime > 0 ? now - prevTime : 0
        prevTime = now
        tick += 1

        let temps = thermal.read()
        readCpu(temps)
        let memState = readMem()
        if tick % 10 == 1 { findDisks(); readProcCount() }
        readDisks(dt, temps)
        readNet(dt)
        let gpuState = readGpu(temps)

        let root = disks.first
        var boot = timeval()
        var size = MemoryLayout<timeval>.size
        sysctlbyname("kern.boottime", &boot, &size, nil, 0)
        let uptime = Date().timeIntervalSince1970 - Double(boot.tv_sec)
        if let h = SCDynamicStoreCopyLocalHostName(nil) as String? { hostname = Sensors.shortHost(h) }

        state = [
            "tick": tick,
            "sys": ["hostname": hostname, "os": osName, "kernel": kernel, "uptime": uptime],
            "cpu": [
                "model": cpuModel, "threads": threadsCount,
                "usage": cpu.usage, "perCore": cpu.perCore, "temp": cpu.temp as Any? ?? NSNull(),
                "freq": NSNull(), "freqMax": NSNull(), // Apple Silicon không cho đọc xung nhịp khi không có root
                "load": cpu.load, "procs": cpu.procs, "threadCount": cpu.threads, "history": cpu.history,
            ],
            "mem": memState,
            "gpu": gpuState,
            "disk": [
                "mount": "/", "device": root?.device ?? "", "total": root?.total ?? 0, "used": root?.used ?? 0,
                "percent": root.map { $0.total > 0 ? 100 * $0.used / $0.total : 0 } ?? 0,
                "readRate": root?.readRate ?? 0, "writeRate": root?.writeRate ?? 0,
                "readHist": rootReadHist, "writeHist": rootWriteHist,
                "temp": root?.temp as Any? ?? NSNull(),
            ],
            "disks": disks.map { d -> [String: Any] in
                ["name": d.name, "mount": d.mount, "device": d.device, "total": d.total, "used": d.used,
                 "percent": d.total > 0 ? 100 * d.used / d.total : 0,
                 "readRate": d.readRate, "writeRate": d.writeRate,
                 "active": d.active as Any? ?? NSNull(), "temp": d.temp as Any? ?? NSNull()]
            },
            "net": [
                "iface": net.iface, "ip": net.ip, "rxRate": net.rxRate, "txRate": net.txRate,
                "rxTotal": net.rxTotal, "txTotal": net.txTotal, "linkSpeed": net.linkSpeed,
                "rxHist": net.rxHist, "txHist": net.txHist,
            ],
        ]
    }

    // MARK: CPU

    private func readCpu(_ temps: [String: Double]) {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        let n = Int(CPU_STATE_MAX)
        var cur: [[UInt32]] = []
        for i in 0..<Int(count) {
            cur.append((0..<n).map { UInt32(bitPattern: info[i * n + $0]) })
        }
        var perCore: [Double] = []
        var busyAll = 0.0, totalAll = 0.0
        for (i, t) in cur.enumerated() {
            guard i < prevTicks.count else { perCore.append(0); continue }
            let p = prevTicks[i]
            // bộ đếm 32 bit có thể quay vòng: phép trừ &- vẫn đúng
            let d = (0..<n).map { Double(t[$0] &- p[$0]) }
            let total = d.reduce(0, +)
            let idle = d[Int(CPU_STATE_IDLE)]
            perCore.append(total > 0 ? max(0, min(100, 100 * (1 - idle / total))) : 0)
            busyAll += total - idle
            totalAll += total
        }
        prevTicks = cur
        cpu.perCore = perCore
        cpu.usage = totalAll > 0 ? 100 * busyAll / totalAll : 0
        push(&cpu.history, cpu.usage)

        var load = [Double](repeating: 0, count: 3)
        getloadavg(&load, 3)
        cpu.load = load
        cpu.temp = Thermal.max(temps) { $0.hasPrefix("pACC") || $0.hasPrefix("eACC") || $0.hasPrefix("PMU tdie") }
    }

    /// Số tiến trình và tổng số luồng: chỉ `top` (setuid root) đọc được của mọi tiến trình
    private func readProcCount() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/top")
        p.arguments = ["-l", "1", "-n", "0", "-s", "0"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        p.terminationHandler = { [weak self] _ in
            let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            guard let line = out.split(separator: "\n").first(where: { $0.hasPrefix("Processes:") }) else { return }
            let nums = line.split(separator: " ").compactMap { Int($0.trimmingCharacters(in: .punctuationCharacters)) }
            DispatchQueue.main.async {
                if let first = nums.first { self?.cpu.procs = first }
                if let last = nums.last, nums.count > 1 { self?.cpu.threads = last }
            }
        }
        try? p.run()
    }

    // MARK: RAM

    private func readMem() -> [String: Any] {
        let total = Double(sysctlInt("hw.memsize", UInt64.self) ?? 0)
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let ok = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        } == KERN_SUCCESS
        var used = 0.0, cached = 0.0
        if ok {
            let page = Double(vm_kernel_page_size)
            // như Activity Monitor: Memory Used = App Memory + Wired + Compressed
            let app = Double(vm.internal_page_count) - Double(vm.purgeable_count)
            used = (app + Double(vm.wire_count) + Double(vm.compressor_page_count)) * page
            cached = (Double(vm.external_page_count) + Double(vm.purgeable_count)) * page
        }
        var sw = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        sysctlbyname("vm.swapusage", &sw, &size, nil, 0)
        let swapTotal = Double(sw.xsu_total), swapUsed = Double(sw.xsu_used)
        let percent = total > 0 ? 100 * used / total : 0
        push(&mem.history, percent)
        return [
            "total": total, "used": used, "percent": percent, "cached": cached,
            "swapTotal": swapTotal, "swapUsed": swapUsed,
            "swapPercent": swapTotal > 0 ? 100 * swapUsed / swapTotal : 0, "history": mem.history,
        ]
    }

    // MARK: GPU

    private func readGpu(_ temps: [String: Double]) -> [String: Any] {
        var util = 0.0, memUsed = 0.0
        var available = false
        let acc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOAccelerator"))
        if acc != 0 {
            if let ps = ioProp(acc, "PerformanceStatistics") as? [String: Any] {
                available = true
                util = (ps["Device Utilization %"] as? NSNumber)?.doubleValue ?? 0
                memUsed = (ps["In use system memory"] as? NSNumber)?.doubleValue ?? 0
            }
            IOObjectRelease(acc)
        }
        push(&gpuHist, util)
        // bộ nhớ hợp nhất: GPU dùng chung RAM, tổng = RAM máy
        let memTotal = Double(sysctlInt("hw.memsize", UInt64.self) ?? 0)
        let fan = smc.float("F0Ac")
        let name = gpuName.isEmpty ? "GPU" : (gpuCores > 0 ? "\(gpuName) · \(gpuCores)-core GPU" : "\(gpuName) GPU")
        return [
            "available": available, "name": name, "util": util,
            "temp": Thermal.max(temps) { $0.hasPrefix("GPU") } as Any? ?? NSNull(),
            "memUsed": memUsed, "memTotal": memTotal, "memPercent": memTotal > 0 ? 100 * memUsed / memTotal : 0,
            // công suất toàn hệ thống (SMC PSTR): Apple Silicon không tách riêng công suất GPU khi không có root
            "power": smc.float("PSTR") as Any? ?? NSNull(), "powerLimit": NSNull(),
            "fan": fan.flatMap { f in fanMax.map { $0 > 0 ? min(100, 100 * f / $0) : 0 } } as Any? ?? NSNull(),
            "clock": NSNull(),
            "history": gpuHist,
        ]
    }

    // MARK: Ổ đĩa

    /// Danh sách ổ vật lý có phân vùng đang mount. APFS: các volume chung một container chung dung lượng, chỉ
    /// tính một lần. Mount hệ thống ẩn (MNT_DONTBROWSE: /System/Volumes/...) vẫn tính dung lượng nhưng không ghi tên.
    private func findDisks() {
        let n = getfsstat(nil, 0, MNT_NOWAIT)
        guard n > 0 else { return }
        let buf = UnsafeMutablePointer<statfs>.allocate(capacity: Int(n))
        defer { buf.deallocate() }
        let got = getfsstat(buf, Int32(MemoryLayout<statfs>.stride * Int(n)), MNT_NOWAIT)
        let fs = UnsafeBufferPointer(start: buf, count: Int(max(0, got)))
        struct Acc { var disk: PhysDisk; var mounts: [String] = []; var seen = Set<String>(); var total = 0.0; var used = 0.0 }
        var by: [String: Acc] = [:]
        var order: [String] = []
        for fsEntry in fs {
            var f = fsEntry
            let from = withUnsafeBytes(of: &f.f_mntfromname) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
            let on = withUnsafeBytes(of: &f.f_mntonname) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
            guard from.hasPrefix("/dev/disk"), f.f_flags & UInt32(MNT_LOCAL) != 0 else { continue }
            let bsd = String(from.dropFirst(5))
            if bsdCache[bsd] == nil { bsdCache[bsd] = physicalDisk(bsd: bsd) }
            guard let pd = bsdCache[bsd] ?? nil else { continue }
            if by[pd.name] == nil { by[pd.name] = Acc(disk: pd); order.append(pd.name) }
            let bs = Double(f.f_bsize)
            // dung lượng trống như Finder/df (f_bavail)
            let total = Double(f.f_blocks) * bs, free = Double(f.f_bavail) * bs
            // APFS: mọi volume trong một container (diskN của diskNsM) dùng chung dung lượng -> tính một lần
            let fsType = withUnsafeBytes(of: &f.f_fstypename) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
            let key = fsType == "apfs" ? (bsd.range(of: #"^disk\d+"#, options: .regularExpression).map { String(bsd[$0]) } ?? bsd) : bsd
            if !by[pd.name]!.seen.contains(key) {
                by[pd.name]!.seen.insert(key)
                by[pd.name]!.total += total
                by[pd.name]!.used += total - free
            }
            if f.f_flags & UInt32(MNT_DONTBROWSE) == 0 { by[pd.name]!.mounts.append(on) }
        }
        let old = Dictionary(disks.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        var list: [DiskEntry] = []
        for name in order {
            guard let a = by[name], !a.mounts.isEmpty else { continue }
            let mounts = a.mounts.sorted { $0.count < $1.count }
            var e = DiskEntry(name: name, mount: mounts.joined(separator: " "), device: a.disk.model,
                              driverID: a.disk.driverID, total: a.total, used: a.used)
            if let p = old[name] { e.readRate = p.readRate; e.writeRate = p.writeRate; e.active = p.active; e.temp = p.temp }
            list.append(e)
        }
        list.sort { a, b in
            let ra = a.mount.split(separator: " ").contains("/"), rb = b.mount.split(separator: " ").contains("/")
            return ra != rb ? ra : a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        disks = list
    }

    private func readDisks(_ dt: Double, _ temps: [String: Double]) {
        for i in disks.indices {
            guard let cur = diskStats(driverID: disks[i].driverID) else { continue }
            if let p = prevDisk[disks[i].name], dt > 0 {
                disks[i].readRate = max(0, (cur.rd - p.rd) / dt)
                disks[i].writeRate = max(0, (cur.wr - p.wr) / dt)
                // tổng thời gian các lệnh đọc/ghi (ns): xấp xỉ % thời gian ổ bận
                disks[i].active = max(0, min(100, (cur.busyNs - p.busyNs) / (dt * 1e7)))
            }
            prevDisk[disks[i].name] = cur
            // SSD trong của Apple Silicon có cảm biến "NAND CH0 temp"
            if i == 0 { disks[i].temp = Thermal.max(temps) { $0.hasPrefix("NAND") } }
        }
        push(&rootReadHist, disks.first?.readRate ?? 0)
        push(&rootWriteHist, disks.first?.writeRate ?? 0)
    }

    // MARK: Mạng

    private func primaryInterface() -> String {
        guard let store = SCDynamicStoreCreate(nil, "SystemHud" as CFString, nil, nil),
              let v = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any]
        else { return "" }
        return v["PrimaryInterface"] as? String ?? ""
    }

    private func ipv4(_ iface: String) -> String {
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return "" }
        defer { freeifaddrs(ifap) }
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let a = p.pointee
            guard String(cString: a.ifa_name) == iface, let sa = a.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                return String(cString: host)
            }
        }
        return ""
    }

    /// Bộ đếm byte 64 bit và tốc độ link (bit/s) của một card mạng qua sysctl NET_RT_IFLIST2
    private func ifCounters(_ iface: String) -> (rx: Double, tx: Double, baud: Double)? {
        let idx = if_nametoindex(iface)
        guard idx > 0 else { return nil }
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, Int32(idx)]
        var len = 0
        guard sysctl(&mib, 6, nil, &len, nil, 0) == 0, len > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: len)
        guard sysctl(&mib, 6, &buf, &len, nil, 0) == 0 else { return nil }
        return buf.withUnsafeBytes { raw -> (Double, Double, Double)? in
            var off = 0
            while off + MemoryLayout<if_msghdr>.size <= len {
                let hdr = raw.loadUnaligned(fromByteOffset: off, as: if_msghdr.self)
                if Int32(hdr.ifm_type) == RTM_IFINFO2 {
                    let m2 = raw.loadUnaligned(fromByteOffset: off, as: if_msghdr2.self)
                    if m2.ifm_index == UInt16(idx) {
                        return (Double(m2.ifm_data.ifi_ibytes), Double(m2.ifm_data.ifi_obytes), Double(m2.ifm_data.ifi_baudrate))
                    }
                }
                guard hdr.ifm_msglen > 0 else { break }
                off += Int(hdr.ifm_msglen)
            }
            return nil
        }
    }

    private func readNet(_ dt: Double) {
        let iface = primaryInterface()
        if iface != net.iface {
            net.iface = iface
            prevNet = nil
            net.ip = ipv4(iface)
        } else if tick % 30 == 1 {
            net.ip = ipv4(iface)
        }
        if let c = ifCounters(iface) {
            net.rxTotal = c.rx
            net.txTotal = c.tx
            net.linkSpeed = c.baud > 0 ? c.baud / 8 : 0
            if let p = prevNet, dt > 0 {
                net.rxRate = max(0, (c.rx - p.rx) / dt)
                net.txRate = max(0, (c.tx - p.tx) / dt)
            }
            prevNet = (c.rx, c.tx)
        } else {
            net.rxRate = 0
            net.txRate = 0
        }
        push(&net.rxHist, net.rxRate)
        push(&net.txHist, net.txRate)
    }
}
