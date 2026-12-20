import Cocoa
import IOKit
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
    var flow = power("BatteryPower")
    if let ma = (p["InstantAmperage"] ?? p["Amperage"]) as? NSNumber,
       let mv = p["Voltage"] as? NSNumber {
        let measured = Double(ma.int32Value) * mv.doubleValue / 1e6
        if abs(measured) < 500 && (!plugged || flow == nil || (flow! * measured < 0)) {
            flow = measured
        }
    }
    let input = plugged ? power("SystemPowerIn") : nil
    let load = power("SystemLoad") ?? (!plugged ? flow : nil)
    let charging = plugged && (p["IsCharging"] as? Bool ?? true) && (flow ?? 0) > 0
    let draining = !plugged || (flow ?? 0) < 0
    let label = charging ? "Charging" : draining ? "Battery draw" : "Not charging"
    let percent = (p["CurrentCapacity"] as? NSNumber).map { " · \($0)%" } ?? ""
    let title = charging ? "↑ " + watts(flow) : draining ? "↓ " + watts(flow) : "⚡︎ " + watts(input)
    return [title, (plugged ? "Plugged in" : "On battery") + percent,
            label + "    " + watts(flow), "Adapter input    " + (plugged ? watts(input) : "Disconnected"),
            "System power    " + watts(load)]
}

if CommandLine.arguments.contains("--check") {
    for (ac, ma, prefix) in [(false,-2000,"↓ 24.0 W"),(true,2000,"↑ 24.0 W"),(true,0,"⚡︎ 10.0 W")] {
        let test: Props = ["ExternalConnected":ac,"InstantAmperage":NSNumber(value:Int64(ma)),"Voltage":12000,"PowerTelemetryData":["SystemPowerIn":10000]]
        precondition(display(test)[0] == prefix)
    }
    let rows = display(battery())
    print(rows.joined(separator:"\n"))
    exit(rows[0] == "— W" ? 1 : 0)
}

final class Controller: NSObject {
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
        let timer = Timer(timeInterval: 2, repeats:true) { [weak self] _ in self?.update() }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode:.common)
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
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
}
let app = NSApplication.shared
if NSRunningApplication.runningApplications(withBundleIdentifier:"local.cannuhlar.WattBar").count > 1 { exit(0) }
let controller = Controller()
app.run()
