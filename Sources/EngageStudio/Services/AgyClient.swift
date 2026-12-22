import Foundation

public enum AgyClientError: LocalizedError, Sendable {
    case binaryNotFound(searched: [String])
    case executionFailed(exitCode: Int32, stderr: String, stdout: String)
    case apiError(String)
    case cancelled
    case invalidOutput(String)

    public var errorDescription: String? {
        switch self {
        case .binaryNotFound(let searched):
            return "Could not find the agy CLI executable. Checked:\n" + searched.joined(separator: "\n")
        case .executionFailed(let code, let stderr, let stdout):
            let detail = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if !detail.isEmpty {
                return "agy exited with code \(code): \(detail)"
            }
            let out = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            return out.isEmpty ? "agy exited with code \(code)." : "agy exited with code \(code): \(out.prefix(400))"
        case .apiError(let message):
            return "agy returned an error: \(message)"
        case .cancelled:
            return "Generation cancelled."
        case .invalidOutput(let sample):
            return "Could not parse agy JSON output: \(sample.prefix(300))"
        }
    }
}

public struct AgyPrintResponse: Sendable {
    public let conversationId: String
    public let status: String
    public let response: String
    public let structuredOutputData: Data?
    public let durationSeconds: Double
    public let errorMessage: String?
}

public struct AgyClient: Sendable {
    public static let knownCandidatePaths: [String] = [
        "/Applications/Gemini.app/Contents/Helpers/agy",
        "/Applications/Antigravity.app/Contents/Helpers/agy",
        "/opt/homebrew/bin/agy",
        "/usr/local/bin/agy",
        "~/.local/bin/agy",
        "~/.gemini/bin/agy"
    ]

    public init() {}

    public static func candidateSearchPaths(
        pathOverride: String,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String] {
        var candidates: [String] = []
        let trimmedOverride = pathOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedOverride.isEmpty {
            candidates.append((trimmedOverride as NSString).expandingTildeInPath)
        }
        for path in knownCandidatePaths {
            let expanded = (path as NSString).expandingTildeInPath
            if !candidates.contains(expanded) {
                candidates.append(expanded)
            }
        }
        if let pathEnv = environment["PATH"] {
            for entry in pathEnv.split(separator: ":") {
                let candidate = URL(fileURLWithPath: String(entry)).appendingPathComponent("agy").path
                if !candidates.contains(candidate) {
                    candidates.append(candidate)
                }
            }
        }
        return candidates
    }

    public static func resolveBinaryPath(
        pathOverride: String,
        fileManager: FileManager = .default,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> String? {
        for candidate in candidateSearchPaths(pathOverride: pathOverride, environment: environment) {
            if fileManager.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    public static func modelHasEmbeddedEffort(_ model: String) -> Bool {
        let lower = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for suffix in ["-xhigh", "-high", "-medium", "-low", "-none", "-max"] {
            if lower.hasSuffix(suffix) {
                return true
            }
        }
        return false
    }

    /// Builds flags for `agy` print mode.
    /// Quirks handled:
    /// 1. Uses `--print=<prompt>` so prompts starting with `-` or bare flags cannot break flag parsing.
    /// 2. Omits `--effort` when the selected model ID already embeds an effort suffix (`-low`, `-medium`, `-high`, `-xhigh`),
    ///    because `agy` exits with code 1 when `--model` and `--effort` conflict.
    public static func buildPrintArguments(
        prompt: String,
        model: String,
        effortLevel: String,
        jsonSchema: String? = nil,
        timeoutSeconds: Int = 180
    ) -> [String] {
        var args: [String] = [
            "--print=\(prompt)",
            "--output-format", "json",
            "--disable-slash-commands",
            "--print-timeout", "\(timeoutSeconds)s"
        ]
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedModel.isEmpty {
            args.append(contentsOf: ["--model", trimmedModel])
        }
        let trimmedEffort = effortLevel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !trimmedEffort.isEmpty && !modelHasEmbeddedEffort(trimmedModel) {
            args.append(contentsOf: ["--effort", trimmedEffort])
        }
        if let jsonSchema, !jsonSchema.isEmpty {
            args.append(contentsOf: ["--json-schema", jsonSchema])
        }
        return args
    }

    public static func parseModelsOutput(_ raw: String) -> [AgyModelOption] {
        let stripped = stripANSI(raw)
        var results: [AgyModelOption] = []
        var seen = Set<String>()

        for rawLine in stripped.components(separatedBy: .newlines) {
            // Spinner frames use carriage return; take the final segment after '\r'.
            let segment = rawLine.split(separator: "\r").last.map(String.init) ?? rawLine
            let trimmed = segment.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if trimmed.contains("Fetching available models") || trimmed.hasPrefix("Error:") {
                continue
            }

            // Expected format: "<model-id><2+ spaces><Display Name>"
            let parts = trimmed.split(maxSplits: 1, omittingEmptySubsequences: true, whereSeparator: { $0 == " " || $0 == "\t" })
            guard let first = parts.first else { continue }
            let id = String(first)
            // Sanity check: model IDs are lowercase/alphanumeric with hyphens/dots/underscores.
            let validChars = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.")
            guard !id.isEmpty, id.unicodeScalars.allSatisfy({ validChars.contains($0) }), id.contains("-") else {
                continue
            }
            let display = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : id
            if seen.insert(id).inserted {
                results.append(AgyModelOption(id: id, displayName: display.isEmpty ? id : display))
            }
        }
        return results
    }

    public static func parsePrintJSON(_ raw: String) throws -> AgyPrintResponse {
        guard let data = raw.data(using: .utf8) else {
            throw AgyClientError.invalidOutput(raw)
        }
        let jsonData = extractJSONObjectData(from: data) ?? data
        guard let object = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            throw AgyClientError.invalidOutput(raw)
        }
        let status = (object["status"] as? String) ?? ""
        let conversationId = (object["conversation_id"] as? String) ?? ""
        let responseText = (object["response"] as? String) ?? ""
        let duration = (object["duration_seconds"] as? Double) ?? 0
        let errorMessage = object["error"] as? String

        var structuredData: Data?
        if let structured = object["structured_output"], !(structured is NSNull) {
            if let encoded = try? JSONSerialization.data(withJSONObject: structured) {
                structuredData = encoded
            }
        }

        if status.uppercased() == "ERROR" || (errorMessage?.isEmpty == false) {
            throw AgyClientError.apiError(errorMessage ?? "Unknown CLI error")
        }

        return AgyPrintResponse(
            conversationId: conversationId,
            status: status,
            response: responseText,
            structuredOutputData: structuredData,
            durationSeconds: duration,
            errorMessage: errorMessage
        )
    }

    public func listModels(pathOverride: String) async throws -> (models: [AgyModelOption], binaryPath: String) {
        let searched = Self.candidateSearchPaths(pathOverride: pathOverride)
        guard let binary = Self.resolveBinaryPath(pathOverride: pathOverride) else {
            throw AgyClientError.binaryNotFound(searched: searched)
        }
        let result = try await runProcess(executable: binary, arguments: ["models"], timeoutSeconds: 45)
        if result.exitCode != 0 {
            throw AgyClientError.executionFailed(exitCode: result.exitCode, stderr: result.stderr, stdout: result.stdout)
        }
        let models = Self.parseModelsOutput(result.stdout)
        if models.isEmpty {
            let fallback = Self.parseModelsOutput(result.stderr)
            if !fallback.isEmpty {
                return (fallback, binary)
            }
            throw AgyClientError.invalidOutput(result.stdout + "\n" + result.stderr)
        }
        return (models, binary)
    }

    public func runPrint(
        prompt: String,
        model: String,
        effortLevel: String,
        pathOverride: String,
        jsonSchema: String? = nil,
        timeoutSeconds: Int = 180
    ) async throws -> (response: AgyPrintResponse, binaryPath: String) {
        let searched = Self.candidateSearchPaths(pathOverride: pathOverride)
        guard let binary = Self.resolveBinaryPath(pathOverride: pathOverride) else {
            throw AgyClientError.binaryNotFound(searched: searched)
        }
        let args = Self.buildPrintArguments(
            prompt: prompt,
            model: model,
            effortLevel: effortLevel,
            jsonSchema: jsonSchema,
            timeoutSeconds: timeoutSeconds
        )
        let result = try await runProcess(executable: binary, arguments: args, timeoutSeconds: timeoutSeconds + 20)
        // Even on non-zero exit, agy may print a structured JSON error payload to stdout.
        if result.exitCode != 0 {
            if let parsed = try? Self.parsePrintJSON(result.stdout) {
                return (parsed, binary)
            }
            if let data = result.stdout.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: Self.extractJSONObjectData(from: data) ?? data) as? [String: Any],
               let errMsg = obj["error"] as? String {
                throw AgyClientError.apiError(errMsg)
            }
            throw AgyClientError.executionFailed(exitCode: result.exitCode, stderr: result.stderr, stdout: result.stdout)
        }
        let parsed = try Self.parsePrintJSON(result.stdout)
        return (parsed, binary)
    }

    private struct ProcessOutput: Sendable {
        let exitCode: Int32
        let stdout: String
        let stderr: String
    }

    private func runProcess(
        executable: String,
        arguments: [String],
        timeoutSeconds: Int
    ) async throws -> ProcessOutput {
        try Task.checkCancellation()

        final class ProcessBox: @unchecked Sendable {
            let process = Process()
        }
        let box = ProcessBox()

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let outPipe = Pipe()
                let errPipe = Pipe()
                let proc = box.process
                proc.executableURL = URL(fileURLWithPath: executable)
                proc.arguments = arguments
                proc.standardOutput = outPipe
                proc.standardError = errPipe
                proc.standardInput = FileHandle.nullDevice

                // Ensure PATH and HOME are inherited cleanly for GUI-launched .app bundles.
                var env = ProcessInfo.processInfo.environment
                let extraPaths = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
                let currentPath = env["PATH"] ?? ""
                let combined = (extraPaths + currentPath.split(separator: ":").map(String.init))
                    .reduce(into: [String]()) { acc, item in
                        if !item.isEmpty && !acc.contains(item) { acc.append(item) }
                    }
                    .joined(separator: ":")
                env["PATH"] = combined
                proc.environment = env

                final class OutputCollector: @unchecked Sendable {
                    var stdoutData = Data()
                    var stderrData = Data()
                    var timedOut = false
                    var finished = false
                    let lock = NSLock()

                    func markTimedOutIfNeeded() -> Bool {
                        lock.withLock {
                            guard !finished else { return false }
                            timedOut = true
                            return true
                        }
                    }

                    func setStdout(_ data: Data) {
                        lock.withLock { stdoutData = data }
                    }

                    func setStderr(_ data: Data) {
                        lock.withLock { stderrData = data }
                    }

                    func finish() -> (stdout: String, stderr: String, timedOut: Bool) {
                        lock.withLock {
                            finished = true
                            return (
                                String(data: stdoutData, encoding: .utf8) ?? "",
                                String(data: stderrData, encoding: .utf8) ?? "",
                                timedOut
                            )
                        }
                    }
                }
                let collector = OutputCollector()
                let readGroup = DispatchGroup()

                readGroup.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    let data = outPipe.fileHandleForReading.readDataToEndOfFile()
                    collector.setStdout(data)
                    readGroup.leave()
                }

                readGroup.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    let data = errPipe.fileHandleForReading.readDataToEndOfFile()
                    collector.setStderr(data)
                    readGroup.leave()
                }

                let timeoutTask = Task.detached(priority: .utility) {
                    do {
                        try await Task.sleep(nanoseconds: UInt64(timeoutSeconds) * 1_000_000_000)
                    } catch {
                        return
                    }
                    if collector.markTimedOutIfNeeded() && box.process.isRunning {
                        box.process.terminate()
                    }
                }

                proc.terminationHandler = { process in
                    timeoutTask.cancel()
                    readGroup.wait()
                    let collected = collector.finish()

                    if Task.isCancelled {
                        continuation.resume(throwing: AgyClientError.cancelled)
                    } else if collected.timedOut {
                        continuation.resume(throwing: AgyClientError.apiError("Request timed out after \(timeoutSeconds)s."))
                    } else {
                        continuation.resume(returning: ProcessOutput(
                            exitCode: process.terminationStatus,
                            stdout: collected.stdout,
                            stderr: collected.stderr
                        ))
                    }
                }

                do {
                    try proc.run()
                } catch {
                    timeoutTask.cancel()
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            if box.process.isRunning {
                box.process.terminate()
            }
        }
    }

    private static func stripANSI(_ input: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "\\u{001B}\\[[0-9;]*[a-zA-Z]", options: []) else {
            return input
        }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        return regex.stringByReplacingMatches(in: input, options: [], range: range, withTemplate: "")
    }

    private static func extractJSONObjectData(from data: Data) -> Data? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        // agy occasionally emits non-JSON preamble/spinner lines; grab the last top-level JSON line or brace span.
        let lines = text.components(separatedBy: .newlines).reversed()
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("{") && trimmed.hasSuffix("}") {
                return trimmed.data(using: .utf8)
            }
        }
        guard let first = text.firstIndex(of: "{"),
              let last = text.lastIndex(of: "}"),
              first < last else {
            return nil
        }
        return String(text[first...last]).data(using: .utf8)
    }
}
