import Foundation

/// Transforms transcribed text so that file references are prefixed with `@`,
/// matching the convention used by AI IDEs (Cursor) and terminal agents.
///
/// Example:
///   "Use user.js to get the user and register it in user_module.js file"
///   → "Use @user.js to get the user and register it in @user_module.js"
struct FileTaggingService {

    // MARK: - Supported extensions

    private static let knownExtensions: [String] = [
        // Web / JS ecosystem
        "js", "ts", "tsx", "jsx", "mjs", "cjs", "vue", "svelte",
        // Apple
        "swift", "m", "mm", "h",
        // JVM
        "kt", "java", "scala", "groovy",
        // Systems / scripting
        "py", "rb", "go", "rs", "cs", "cpp", "cc", "c",
        "sh", "bash", "zsh", "fish", "ps1",
        // Web markup / styles
        "html", "htm", "css", "scss", "sass", "less",
        // Data / config
        "json", "jsonc", "yaml", "yml", "toml", "env",
        "xml", "plist", "csv",
        // Docs / query / schema
        "md", "mdx", "sql", "prisma", "graphql", "proto", "txt",
        // Build / lock
        "gradle", "lock", "config", "conf",
    ]

    // MARK: - Compiled regex

    /// Matches a filename token that:
    ///   - starts with a word character (no leading `@` — lookbehind prevents double-tagging)
    ///   - contains at least one dot
    ///   - ends with a known extension
    ///   - optionally is followed by the word "file" or "files" (which is consumed/removed)
    private static let regex: NSRegularExpression? = {
        let extList = knownExtensions.joined(separator: "|")
        // (?<!@)         – don't re-tag already-tagged references
        // \b             – word boundary before the filename
        // (\w[\w.\-]*)   – filename stem (capture group 1)
        // \.             – literal dot
        // (ext|…)        – known extension (capture group 2, case-insensitive)
        // \b             – word boundary after extension
        // (?:\s+files?)? – optional trailing " file" / " files" (consumed, not captured)
        let pattern = #"(?<!@)\b(\w[\w.\-]*\.(?:"# + extList + #"))\b(?:\s+files?)?"#
        return try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }()

    // MARK: - Public API

    /// Returns `text` with every untagged file reference prefixed by `@`.
    /// Already-tagged references (e.g. `@user.js`) are left untouched.
    static func apply(_ text: String) -> String {
        guard let regex else { return text }

        let range = NSRange(text.startIndex..., in: text)
        let matches = regex.matches(in: text, range: range)
        guard !matches.isEmpty else { return text }

        // Walk backwards so index offsets remain valid after each substitution.
        var result = text
        for match in matches.reversed() {
            guard
                let filenameRange = Range(match.range(at: 1), in: result),
                let fullRange     = Range(match.range,           in: result)
            else { continue }

            let filename = String(result[filenameRange])
            result.replaceSubrange(fullRange, with: "@\(filename)")
        }
        return result
    }
}
