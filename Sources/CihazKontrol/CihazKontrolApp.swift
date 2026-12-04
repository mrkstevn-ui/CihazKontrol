import AppKit
import CihazKontrolCore
import SwiftUI

@main
struct CihazKontrolApp: App {
    @State private var model = InspectionModel()

    init() {
        // `CihazKontrol --report` prints the cable findings to the terminal and exits.
        if CommandLine.arguments.contains("--report") { Self.printReportAndExit() }

        // Lets the window come to the front when the binary runs outside an .app bundle.
        NSApplication.shared.setActivationPolicy(.regular)
    }

    private static func printReportAndExit() -> Never {
        guard let reader = DeviceReader() else {
            print("libimobiledevice bulunamadı: brew install libimobiledevice")
            exit(2)
        }
        guard let udid = reader.connectedDevice() else {
            print("Bağlı iPhone yok.")
            exit(1)
        }
        do {
            let device = try reader.read(udid: udid)
            print(Inspector.reportText(device: device, findings: Inspector.findings(for: device)))
            exit(0)
        } catch {
            print("Cihaz okunamadı: \(error)")
            exit(1)
        }
    }

    var body: some Scene {
        Window("Cihaz Kontrol", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 620, idealWidth: 700, minHeight: 560, idealHeight: 820)
                .onAppear {
                    model.start()
                    NSApplication.shared.activate(ignoringOtherApps: true)
                }
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .saveItem) {
                Button("PDF Olarak Kaydet…") { model.savePDF() }
                    .keyboardShortcut("s")
                    .disabled(model.device == nil)
            }
            CommandGroup(after: .toolbar) {
                Button("Yeniden Tara") { model.rescan() }
                    .keyboardShortcut("r")
                Button("Raporu Kopyala") { model.copyReport() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(model.device == nil)
            }
        }
    }
}
