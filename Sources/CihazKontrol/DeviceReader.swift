import CihazKontrolCore
import Foundation

/// Talks to the phone through the libimobiledevice command-line tools.
/// Everything stays on this Mac; nothing here touches the network.
struct DeviceReader: Sendable {
    enum ReadError: Error, Equatable {
        case toolsMissing
        case needsTrust
        case locked
        case failed(String)
    }

    private let toolDirectory: URL

    /// Only fixed, well-known install locations are searched, never the caller's PATH.
    init?() {
        let candidates = ["/opt/homebrew/bin", "/usr/local/bin"].map { URL(fileURLWithPath: $0) }
        guard let directory = candidates.first(where: {
            FileManager.default.isExecutableFile(atPath: $0.appendingPathComponent("ideviceinfo").path)
        }) else { return nil }
        toolDirectory = directory
    }

    /// UDID of the first phone on the cable, or nil when nothing is plugged in.
    func connectedDevice() -> String? {
        guard let output = try? run("idevice_id", ["-l"]) else { return nil }
        return String(decoding: output, as: UTF8.self)
            .split(whereSeparator: \.isNewline)
            .map(String.init)
            .first(where: Self.isPlausibleUDID)
    }

    func read(udid: String) throws -> DeviceSnapshot {
        guard Self.isPlausibleUDID(udid) else { throw ReadError.failed("Geçersiz cihaz kimliği.") }

        let lockdown = SnapshotParser.plist(from: try run("ideviceinfo", ["-u", udid, "-x"]))
        guard !lockdown.isEmpty else { throw ReadError.failed("Cihaz bilgisi boş döndü.") }

        // The remaining reads are optional: a failure leaves that check as "could not read".
        let disk = (try? run("ideviceinfo", ["-u", udid, "-q", "com.apple.disk_usage", "-x"]))
            .map(SnapshotParser.plist) ?? [:]
        let battery = (try? run("idevicediagnostics", ["-u", udid, "ioregentry", "AppleSmartBattery"]))
            .map(SnapshotParser.plist) ?? [:]

        // The camera driver is named after the chip generation, so try each until one answers.
        var camera: [String: Any] = [:]
        for generation in 9...24 {
            guard let data = try? run("idevicediagnostics", ["-u", udid, "ioregentry", "AppleH\(generation)CamIn"]) else { continue }
            let entry = SnapshotParser.plist(from: data)
            if !((entry["IORegistry"] as? [String: Any]) ?? [:]).isEmpty {
                camera = entry
                break
            }
        }

        var findMy: [String: Any] = [:]
        if let raw = try? run("ideviceinfo", ["-u", udid, "-q", "com.apple.fmip", "-k", "IsAssociated"]) {
            switch String(decoding: raw, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) {
            case "true": findMy["IsAssociated"] = true
            case "false": findMy["IsAssociated"] = false
            default: break
            }
        }

        return SnapshotParser.snapshot(lockdown: lockdown, diskUsage: disk, findMy: findMy, batteryRegistry: battery, cameraRegistry: camera)
    }

    static func isPlausibleUDID(_ value: String) -> Bool {
        (20...64).contains(value.count) && value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }

    /// Runs one tool with an argument array (no shell) and a hard timeout.
    private func run(_ tool: String, _ arguments: [String], timeout: TimeInterval = 15) throws -> Data {
        let process = Process()
        process.executableURL = toolDirectory.appendingPathComponent(tool)
        process.arguments = arguments
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        process.standardInput = FileHandle.nullDevice

        do { try process.run() } catch { throw ReadError.toolsMissing }

        let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        // Drain both pipes before waiting so a large plist cannot fill the buffer and stall the tool.
        var errorData = Data()
        let errorDrain = DispatchWorkItem { errorData = errors.fileHandleForReading.readDataToEndOfFile() }
        DispatchQueue.global().async(execute: errorDrain)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        errorDrain.wait()
        process.waitUntilExit()
        watchdog.cancel()

        guard process.terminationStatus == 0 else {
            throw Self.error(from: String(decoding: errorData + data, as: UTF8.self))
        }
        return data
    }

    private static func error(from message: String) -> ReadError {
        let text = message.lowercased()
        if text.contains("pairing dialog") || text.contains("user denied") || text.contains("invalid hostid") || text.contains("not paired") {
            return .needsTrust
        }
        if text.contains("password protected") { return .locked }
        let firstLine = message.split(whereSeparator: \.isNewline).first.map(String.init) ?? "Bilinmeyen hata."
        return .failed(String(firstLine.prefix(200)))
    }
}
