import Foundation

/// Everything needed to start the user's shell in a pseudo terminal.
public struct ShellLaunch: Equatable, Sendable {
    public var executable: String
    /// A leading dash makes it a login shell, which is what loads `PATH` in an app opened from the Finder.
    public var execName: String
    public var environment: [String: String]
    /// Whether the shell reports folders, commands and when it is ready.
    public var hasIntegration: Bool

    /// Proves that a report comes from this shell.
    public var token: String? { environment["KIROSHI_TOKEN"] }
    /// Proves that a request to be brought back comes from a program of this terminal.
    public var programToken: String? { environment["OSC7577_TOKEN"] }
    /// Nil when the shell cannot bring programs back.
    public var programFile: ProgramFile? { environment["KIROSHI_PROGRAM_FILE"].map { ProgramFile(file: URL(filePath: $0)) } }

    public init(executable: String, execName: String, environment: [String: String], hasIntegration: Bool) {
        self.executable = executable
        self.execName = execName
        self.environment = environment
        self.hasIntegration = hasIntegration
    }
}

/// - Parameter integration: nil turns the shell integration off.
public func shellLaunch(paneID: UUID, environment: [String: String], integration: SupportDirectory?) -> ShellLaunch {
    let executable = environment["SHELL"] ?? "/bin/zsh"
    let name = (executable as NSString).lastPathComponent
    var childEnvironment = environment.filter { !isLeftoverFromAnotherTerminal($0.key) }
    childEnvironment["TERM"] = "xterm-256color"
    childEnvironment["COLORTERM"] = "truecolor"
    childEnvironment["TERM_PROGRAM"] = "Kiroshi"
    if childEnvironment["LANG"] == nil {
        childEnvironment["LANG"] = shellLanguage(systemLocale: Locale.current.identifier)
    }

    let support = name == "zsh" ? integration : nil
    if let support {
        childEnvironment["KIROSHI_USER_ZDOTDIR"] = environment["ZDOTDIR"]
        childEnvironment["ZDOTDIR"] = support.shell.path
        childEnvironment["KIROSHI_TOKEN"] = UUID().uuidString
        childEnvironment["KIROSHI_CLAUDE_SETTINGS"] = support.claudeSettings.path
        childEnvironment["KIROSHI_CONVERSATION_FILE"] = support.conversationFile(for: paneID).path
        childEnvironment["KIROSHI_PROGRAM_FILE"] = support.programFile(for: paneID).path
        childEnvironment["OSC7577_TOKEN"] = UUID().uuidString
    }
    return ShellLaunch(
        executable: executable,
        execName: "-" + name,
        environment: childEnvironment,
        hasIntegration: support != nil
    )
}

private func isLeftoverFromAnotherTerminal(_ variable: String) -> Bool {
    ["CLAUDECODE", "TERM_SESSION_ID", "TERM_PROGRAM_VERSION", "OSC7577_TOKEN", "KIROSHI_PROGRAM_FILE"].contains(variable)
        || variable.hasPrefix("CLAUDE_CODE_") || variable.hasPrefix("TMUX")
}

/// Apps opened from the Finder have no `LANG`, and the system may use a language and region pair that no locale covers.
func shellLanguage(systemLocale: String) -> String {
    let candidate = systemLocale + ".UTF-8"
    guard let locale = newlocale(LC_CTYPE_MASK, candidate, nil) else { return "en_US.UTF-8" }
    freelocale(locale)
    return candidate
}
