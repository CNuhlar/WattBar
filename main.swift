import Cocoa
import IOKit
import IOKit.ps
import ServiceManagement

typealias Props = [String:Any]
func battery() -> Props {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
    guard service != 0 else { return [:] }
    defer { IOObjectRelease(service) }
    var props: Unmanaged<CFMutableDictionary>?
    guard IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS else { return [:] }
    return props?.takeRetainedValue() as? Props ?? [:]
}

func watts(_ w: Double?) -> String {
    guard let w else { return "— W" }
    return String(format: "%.1f W", abs(w))
}

func display(_ p: Props) -> [String] {
    guard let plugged = p["ExternalConnected"] as? Bool else {
        return ["— W", "Battery data unavailable", "Battery —", "Adapter —", "System —"]
    }
    let t = p["PowerTelemetryData"] as? Props ?? [:]
    func power(_ key: String) -> Double? {
        guard let n = t[key] as? NSNumber else { return nil }
        let value = Double(n.int64Value) / 1000
        return abs(value) < 500 ? value : nil
    }
    let reported = power("BatteryPower")
    var instant: Double?
    if let ma = (p["InstantAmperage"] ?? p["Amperage"]) as? NSNumber,
       let mv = p["Voltage"] as? NSNumber {
        let measured = Double(ma.int32Value) * mv.doubleValue / 1e6
        if abs(measured) < 500 { instant = measured }
    }
    let systemLoad = power("SystemLoad")
    let flow: Double?
    if !plugged {
        // The battery current may stay positive after unplugging. SystemLoad
        // excludes charge power and can itself be signed on battery.
        let discharge = [instant, reported].compactMap { $0 }.first { $0 < 0 }
        if let systemLoad, systemLoad > 0 {
            flow = -systemLoad
        } else if let discharge {
            flow = discharge
        } else if let systemLoad, power("SystemPowerIn") == 0 {
            flow = -abs(systemLoad)
        } else {
            flow = nil
        }
    } else if let instant, let reported, instant * reported < 0 {
        flow = instant
    } else {
        flow = reported ?? instant
    }
    let input = plugged ? power("SystemPowerIn") : nil
    let load = plugged ? systemLoad : flow
    let charging = plugged && (p["IsCharging"] as? Bool ?? true) && (flow ?? 0) > 0
    let draining = !plugged || (flow ?? 0) < 0
    let label = charging ? "Charging" : draining ? "Battery draw" : "Not charging"
    let percent = (p["CurrentCapacity"] as? NSNumber).map { " · \($0)%" } ?? ""
    // External power can be detected before charging starts.
    // Never show residual battery draw as the connected wattage.
    let title: String
    if !plugged {
        title = "↓ " + watts(flow)
    } else if charging {
        title = "↑ " + watts(flow)
    } else {
        title = "— " + watts(input)
    }
    return [title, (plugged ? "Plugged in" : "On battery") + percent,
            label + "    " + watts(flow), "Adapter input    " + (plugged ? watts(input) : "Disconnected"),
            "System power    " + watts(load)]
}

if CommandLine.arguments.contains("--check") {
    for (ac, ma, prefix) in [(false,-2000,"↓ 24.0 W"),(true,2000,"↑ 24.0 W"),(true,0,"— 10.0 W")] {
        let test: Props = ["ExternalConnected":ac,"InstantAmperage":NSNumber(value:Int64(ma)),"Voltage":12000,"PowerTelemetryData":["SystemPowerIn":10000]]
        precondition(display(test)[0] == prefix)
    }
    var unplug: Props = ["ExternalConnected": true, "IsCharging": true,
                         "InstantAmperage": 2320, "Voltage": 12500,
                         "PowerTelemetryData": ["BatteryPower": 29000, "SystemPowerIn": 34600]]
    precondition(display(unplug)[0] == "↑ 29.0 W")
    unplug["ExternalConnected"] = false
    precondition(display(unplug)[0] == "↓ — W")
    precondition(!display(unplug).joined().contains("29.0 W"))
    unplug["InstantAmperage"] = -448
    precondition(display(unplug)[0] == "↓ 5.6 W")
    unplug["InstantAmperage"] = 2320
    unplug["PowerTelemetryData"] = ["BatteryPower": -5600]
    precondition(display(unplug)[0] == "↓ 5.6 W")
    unplug["PowerTelemetryData"] = ["BatteryPower": 29000, "SystemLoad": 5600, "SystemPowerIn": 34600]
    precondition(display(unplug)[0] == "↓ 5.6 W")
    unplug["IsCharging"] = false
    unplug["InstantAmperage"] = 754
    unplug["Voltage"] = 12842
    unplug["PowerTelemetryData"] = ["BatteryPower": 9682, "SystemLoad": NSNumber(value: UInt64.max - 9681), "SystemPowerIn": 0]
    precondition(display(unplug)[0] == "↓ 9.7 W")
    precondition(display(unplug)[2] == "Battery draw    9.7 W")
    var reconnect: Props = ["ExternalConnected": false, "IsCharging": false,
                            "PowerTelemetryData": ["BatteryPower": -5878, "SystemPowerIn": 0]]
    precondition(display(reconnect)[0] == "↓ 5.9 W")
    reconnect["ExternalConnected"] = true
    precondition(display(reconnect)[0] == "— 0.0 W")
    precondition(display(reconnect)[2] == "Battery draw    5.9 W")
    reconnect["PowerTelemetryData"] = ["BatteryPower": -1200, "SystemPowerIn": 7700]
    precondition(display(reconnect)[0] == "— 7.7 W")
    reconnect["IsCharging"] = true
    reconnect["PowerTelemetryData"] = ["BatteryPower": 31500, "SystemPowerIn": 38100]
    precondition(display(reconnect)[0] == "↑ 31.5 W")
    reconnect["IsCharging"] = false
    reconnect["PowerTelemetryData"] = ["BatteryPower": 0, "SystemPowerIn": 0]
    precondition(display(reconnect)[0] == "— 0.0 W")
    reconnect["PowerTelemetryData"] = ["BatteryPower": 0, "SystemPowerIn": 15000]
    precondition(display(reconnect)[0] == "— 15.0 W")
    let rows = display(battery())
    print(rows.joined(separator:"\n"))
    exit(rows[0] == "— W" ? 1 : 0)
}

final class Controller: NSObject {
    private var samplesLeft = CommandLine.arguments.contains("--verify-menu") ? 4 : 0
    private var source: CFRunLoopSource?
    private var timer: Timer?
    deinit {
        timer?.invalidate()
        if let source { CFRunLoopSourceInvalidate(source) }
    }
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let rows = (0..<4).map { _ in NSMenuItem() }
    let login = NSMenuItem(title:"Open at Login", action:#selector(toggle), keyEquivalent:"")
    override init() {
        super.init()
        let menu = NSMenu()
        for row in rows { menu.addItem(row) }
        menu.addItem(.separator())
        login.target = self
        menu.addItem(login)
        menu.addItem(withTitle:"Quit WattBar", action:#selector(NSApplication.terminate(_:)), keyEquivalent:"q")
        item.menu = menu
        item.button?.font = .monospacedDigitSystemFont(ofSize:13, weight:.medium)
        update()
        let refresh = Timer(timeInterval: 5, repeats:true) { [weak self] _ in self?.update() }
        refresh.tolerance = 0.5
        timer = refresh
        RunLoop.main.add(refresh, forMode:.common)
        source = IOPSCreateLimitedPowerNotification({ ptr in
            guard let ptr else { return }
            Unmanaged<Controller>.fromOpaque(ptr).takeUnretainedValue().powerChanged()
        }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke),
            name: NSWorkspace.didWakeNotification, object: nil)
    }
    private func powerChanged() {
        update()
        // A source notification can precede the registry update.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.update()
        }
    }
    @objc func woke() {
        update()
    }
    @objc func toggle() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() }
            else if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            else { try service.register() }
        } catch { NSAlert(error:error).runModal() }
        update()
    }
    func update() {
        let result = display(battery())
        item.button?.title = result[0]
        item.button?.toolTip = result.dropFirst().joined(separator:"\n")
        for (row, title) in zip(rows, result.dropFirst()) { row.title = title }
        if samplesLeft > 0, let title = item.button?.title {
            print(Date(), title, rows.map { $0.title })
            fflush(stdout)
            samplesLeft -= 1
        }
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
}
let app = NSApplication.shared
if NSRunningApplication.runningApplications(withBundleIdentifier:"local.cannuhlar.WattBar").count > 1 { exit(0) }
let controller = Controller()
app.run()
