import Foundation

/// The app binary doubles as a command-line tool: `Upstager <command> …` talks to the running
/// app over its control socket (starting the app if needed) and prints JSON.
enum ControlClient {
    static let bundleID = "io.github.jhammond045.upstager"

    /// The Upstager.app this binary lives in, if any.
    static var appBundle: URL? {
        guard let exe = Bundle.main.executableURL?.resolvingSymlinksInPath() else { return nil }
        let app = exe.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return app.pathExtension == "app" ? app : nil
    }

    static func connect(launch: Bool) throws -> Int32 {
        if let fd = ControlSocket.connect() { return fd }
        guard launch else { throw ControlError("Upstager isn't running (or automation is off in Settings › Automation).") }
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = appBundle.map { ["-g", $0.path] } ?? ["-g", "-b", bundleID]
        open.standardOutput = FileHandle.nullDevice
        open.standardError = FileHandle.nullDevice
        try? open.run()
        open.waitUntilExit()
        for _ in 0..<100 {
            if let fd = ControlSocket.connect() { return fd }
            usleep(150_000)
        }
        throw ControlError("Upstager didn't answer. Is it installed, and is Settings › Automation › “Allow scripts and agents” on?")
    }

    /// Runs one command and returns its result, or throws the app's error message.
    static func call(_ cmd: String, _ args: [String: Any], launch: Bool = true) throws -> Any {
        let fd = try connect(launch: launch)
        defer { close(fd) }
        guard ControlSocket.writeLine(fd, ["cmd": cmd, "args": args]) else { throw ControlError("Lost the connection to Upstager.") }
        guard let line = LineReader(fd).next(),
              let response = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else {
            throw ControlError("No answer from Upstager.")
        }
        guard response["ok"] as? Bool == true else {
            throw ControlError(response["error"] as? String ?? "Upstager reported an error.")
        }
        return response["result"] ?? NSNull()
    }

    /// JSON text with sorted keys and the shortest form of each number (0.2, not
    /// 0.20000000000000001, which JSONSerialization writes).
    static func json(_ value: Any, pretty: Bool = true) -> String {
        var out = ""
        write(value, into: &out, pretty: pretty, indent: 0)
        return out
    }

    private static func write(_ value: Any, into out: inout String, pretty: Bool, indent: Int) {
        let pad = pretty ? String(repeating: "  ", count: indent + 1) : ""
        let close = pretty ? String(repeating: "  ", count: indent) : ""
        let nl = pretty ? "\n" : ""
        switch value {
        case let d as [String: Any]:
            guard !d.isEmpty else { out += "{}"; return }
            out += "{" + nl
            for (i, key) in d.keys.sorted().enumerated() {
                out += pad + quote(key) + (pretty ? ": " : ":")
                write(d[key]!, into: &out, pretty: pretty, indent: indent + 1)
                out += (i < d.count - 1 ? "," : "") + nl
            }
            out += close + "}"
        case let a as [Any]:
            guard !a.isEmpty else { out += "[]"; return }
            out += "[" + nl
            for (i, item) in a.enumerated() {
                out += pad
                write(item, into: &out, pretty: pretty, indent: indent + 1)
                out += (i < a.count - 1 ? "," : "") + nl
            }
            out += close + "]"
        case let s as String:
            out += quote(s)
        case let n as NSNumber:
            if CFGetTypeID(n) == CFBooleanGetTypeID() {
                out += n.boolValue ? "true" : "false"
            } else if CFNumberIsFloatType(n) {
                let d = n.doubleValue
                out += d.isFinite ? (d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : "\(d)") : "null"
            } else {
                out += n.stringValue
            }
        default:
            out += "null"
        }
    }

    private static func quote(_ s: String) -> String {
        var r = "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": r += "\\\""
            case "\\": r += "\\\\"
            case "\n": r += "\\n"
            case "\r": r += "\\r"
            case "\t": r += "\\t"
            case _ where scalar.value < 0x20: r += String(format: "\\u%04x", scalar.value)
            default: r.unicodeScalars.append(scalar)
            }
        }
        return r + "\""
    }
}

enum CLI {
    static func printError(_ message: String) {
        FileHandle.standardError.write(("upstager: " + message + "\n").data(using: .utf8)!)
    }

    static func main(_ argv: [String]) -> Int32 {
        var words = Array(argv.dropFirst())
        var compact = false
        var launch = true
        words.removeAll { w in
            switch w {
            case "--compact": compact = true; return true
            case "--no-launch": launch = false; return true
            default: return false
            }
        }
        guard let command = words.first else { printHelp(); return 0 }
        let rest = Array(words.dropFirst())

        switch command {
        case "help", "-h", "--help":
            if let name = rest.first, let spec = ControlSpec.command(name) { printCommandHelp(spec) } else { printHelp() }
            return 0
        case "--version":
            print(ControlClient.json(["version": AppDelegate.appVersionFromBundle], pretty: !compact))
            return 0
        case "schema":
            print(ControlClient.json(schema(), pretty: !compact))
            return 0
        case "mcp":
            return MCPServer.run()
        case "watch":
            return watch(launch: launch)
        default:
            break
        }

        guard let spec = ControlSpec.command(command) else {
            printError("unknown command “\(command)”. Run `upstager help`.")
            return 2
        }
        let args: [String: Any]
        do {
            args = try parse(rest, spec)
        } catch {
            printError("\(error)\nusage: \(spec.usage)")
            return 2
        }
        do {
            let result = try ControlClient.call(spec.name, args, launch: launch && spec.name != "quit")
            print(ControlClient.json(result, pretty: !compact))
            return 0
        } catch {
            printError("\(error)")
            return 1
        }
    }

    /// Positionals in the spec's order; --name value or --name=value; booleans as flags.
    static func parse(_ words: [String], _ spec: CommandSpec) throws -> [String: Any] {
        var args: [String: Any] = [:]
        var positional = spec.positional[...]
        var i = 0
        while i < words.count {
            let w = words[i]
            if w.hasPrefix("--"), w.count > 2 {
                var name = String(w.dropFirst(2))
                var value: String?
                if let eq = name.firstIndex(of: "=") {
                    value = String(name[name.index(after: eq)...])
                    name = String(name[..<eq])
                }
                guard let param = spec.params.first(where: { $0.name == name }) else {
                    throw ControlError("\(spec.name) has no option --\(name)")
                }
                if value == nil {
                    if param.type == "boolean" {
                        if i + 1 < words.count, ["true", "false"].contains(words[i + 1].lowercased()) {
                            value = words[i + 1]
                            i += 1
                        } else {
                            value = "true"
                        }
                    } else {
                        guard i + 1 < words.count else { throw ControlError("--\(name) needs a value") }
                        value = words[i + 1]
                        i += 1
                    }
                }
                args[name] = value
            } else {
                guard let name = positional.popFirst() else { throw ControlError("unexpected “\(w)”") }
                args[name] = w
            }
            i += 1
        }
        return args
    }

    static func watch(launch: Bool) -> Int32 {
        do {
            let fd = try ControlClient.connect(launch: launch)
            defer { close(fd) }
            guard ControlSocket.writeLine(fd, ["cmd": "watch"]) else { throw ControlError("Lost the connection.") }
            let reader = LineReader(fd)
            setvbuf(stdout, nil, _IOLBF, 0)
            while let line = reader.next() {
                guard let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { continue }
                if let status = object["status"] ?? object["result"] {
                    print(ControlClient.json(status, pretty: false))
                } else if let error = object["error"] as? String {
                    printError(error)
                    return 1
                }
            }
            return 0
        } catch {
            printError("\(error)")
            return 1
        }
    }

    static func schema() -> [String: Any] {
        [
            "commands": ControlSpec.commands.map { c -> [String: Any] in
                ["name": c.name, "help": c.help, "usage": c.usage,
                 "params": c.params.map { p -> [String: Any] in
                     var d: [String: Any] = ["name": p.name, "type": p.type, "help": p.help, "required": p.required]
                     if let v = p.values { d["values"] = v }
                     return d
                 }]
            },
            "settings": ControlSpec.settings.map { s -> [String: Any] in
                var d: [String: Any] = ["key": s.key, "type": s.type, "help": s.help]
                if let v = s.values { d["values"] = v }
                return d
            },
            "socket": ControlSocket.path,
        ]
    }

    static func printHelp() {
        var out = """
        Upstager command-line control. Prints JSON; errors go to stderr with exit status 1.
        Starts Upstager if it isn't running (--no-launch to skip). --compact for one-line JSON.

        Commands:

        """
        let width = (ControlSpec.commands.map(\.name.count).max() ?? 10) + 2
        for c in ControlSpec.commands {
            out += "  " + c.name.padding(toLength: width, withPad: " ", startingAt: 0) + c.help + "\n"
        }
        out += """
          \("mcp".padding(toLength: width, withPad: " ", startingAt: 0))Run as an MCP server on stdin/stdout, for AI agents.
          \("schema".padding(toLength: width, withPad: " ", startingAt: 0))Every command and setting as JSON.

        Examples:
          upstager windows --app Safari
          upstager show 4821 --allow
          upstager hide
          upstager set stage.switchDelay 0.25
          upstager card hidden "Back in 5" "Grabbing coffee"
          upstager snapshot ~/Desktop/stage.png

        `upstager help <command>` for details. Settings keys: `upstager settings`.
        """
        print(out)
    }

    static func printCommandHelp(_ spec: CommandSpec) {
        var out = "usage: \(spec.usage)\n\n\(spec.help)\n"
        if !spec.params.isEmpty {
            out += "\n"
            for p in spec.params {
                out += "  \(p.name) (\(p.type)\(p.required ? ", required" : ""))  \(p.help)"
                if let v = p.values { out += " One of: \(v.joined(separator: ", "))." }
                out += "\n"
            }
        }
        print(out)
    }
}

extension AppDelegate {
    /// Readable without the app running (the CLI isn't on the main actor's app).
    nonisolated static var appVersionFromBundle: String {
        if let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String { return v }
        // Run through a link (e.g. Homebrew's), Bundle.main doesn't find the app's Info.plist.
        if let app = ControlClient.appBundle, let v = Bundle(url: app)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
            return v
        }
        return "dev"
    }
}

/// A Model Context Protocol server on stdin/stdout, so agents get Upstager's commands as tools.
enum MCPServer {
    static let readOnly: Set<String> = ["status", "windows", "rules", "settings", "get", "presets", "snapshot", "version"]

    static func run() -> Int32 {
        setvbuf(stdout, nil, _IOLBF, 0)
        while let line = readLine(strippingNewline: true) {
            guard !line.isEmpty, let data = line.data(using: .utf8),
                  let message = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
            let id = message["id"]
            let method = message["method"] as? String ?? ""
            let params = message["params"] as? [String: Any] ?? [:]
            guard id != nil else { continue }  // notifications need no answer
            switch method {
            case "initialize":
                let asked = params["protocolVersion"] as? String
                let known = ["2024-11-05", "2025-03-26", "2025-06-18"]
                reply(id, [
                    "protocolVersion": asked.flatMap { known.contains($0) ? $0 : nil } ?? "2025-06-18",
                    "capabilities": ["tools": ["listChanged": false]],
                    "serverInfo": ["name": "upstager", "title": "Upstager", "version": AppDelegate.appVersionFromBundle],
                    "instructions": ControlSpec.agentInstructions,
                ])
            case "ping":
                reply(id, [:])
            case "tools/list":
                reply(id, ["tools": tools()])
            case "tools/call":
                reply(id, call(params))
            default:
                send(["jsonrpc": "2.0", "id": id!, "error": ["code": -32601, "message": "Method not found: \(method)"]])
            }
        }
        return 0
    }

    static func tools() -> [[String: Any]] {
        ControlSpec.commands.filter { !$0.cliOnly }.map { c in
            var properties: [String: Any] = [:]
            var required: [String] = []
            for p in c.params where p.name != "target" {
                var prop: [String: Any] = ["type": p.type, "description": p.help]
                if let v = p.values { prop["enum"] = v }
                properties[p.name] = prop
                if p.required { required.append(p.name) }
            }
            var help = c.help
            if c.name == "set" || c.name == "get" {
                help += " Keys: " + ControlSpec.settings.map(\.key).joined(separator: ", ") + ". Run settings for meanings and values."
            }
            return [
                "name": c.mcpName,
                "title": c.name.split(separator: "-").map { $0.capitalized }.joined(separator: " "),
                "description": help,
                "inputSchema": ["type": "object", "properties": properties, "required": required],
                "annotations": ["readOnlyHint": readOnly.contains(c.name), "destructiveHint": c.name == "quit",
                                "openWorldHint": false],
            ]
        }
    }

    static func call(_ params: [String: Any]) -> [String: Any] {
        let name = params["name"] as? String ?? ""
        let args = params["arguments"] as? [String: Any] ?? [:]
        guard let spec = ControlSpec.command(name), !spec.cliOnly else {
            return ["content": [["type": "text", "text": "Unknown tool \(name)."]], "isError": true]
        }
        do {
            let result = try ControlClient.call(spec.name, args)
            var content: [[String: Any]] = [["type": "text", "text": ControlClient.json(result)]]
            if spec.name == "snapshot", let path = (result as? [String: Any])?["path"] as? String,
               let png = FileManager.default.contents(atPath: path) {
                content.append(["type": "image", "data": png.base64EncodedString(), "mimeType": "image/png"])
            }
            return ["content": content, "isError": false]
        } catch {
            return ["content": [["type": "text", "text": "\(error)"]], "isError": true]
        }
    }

    static func reply(_ id: Any?, _ result: [String: Any]) {
        send(["jsonrpc": "2.0", "id": id ?? NSNull(), "result": result])
    }

    static func send(_ message: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: message, options: [.withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8) else { return }
        print(text)
    }
}
