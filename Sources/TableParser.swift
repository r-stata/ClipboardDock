import Foundation

/// 把从网页 / PDF / Excel 复制的表格文本解析成二维数组。
enum TableParser {
    static func parse(_ text: String) -> ParsedTable? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.localizedCaseInsensitiveContains("<tr") || trimmed.localizedCaseInsensitiveContains("<table") {
            let rows = parseHTML(trimmed)
            if !rows.isEmpty { return ParsedTable(rows: rows, source: "HTML 表格") }
        }

        let lines = trimmed.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard lines.count >= 1 else { return nil }

        if lines.first?.hasPrefix("|") == true {
            let rows = parseMarkdown(lines)
            if rows.count >= 1 { return ParsedTable(rows: rows, source: "Markdown 表格") }
        }

        if lines.first?.contains("\t") == true {
            let rows = lines
                .map { $0.components(separatedBy: "\t").map { $0.trimmingCharacters(in: .whitespaces) } }
                .filter { $0.contains { !$0.isEmpty } }
            if !rows.isEmpty { return ParsedTable(rows: rows, source: "制表符分隔") }
        }

        if lines.count >= 2, matchesRegex(lines.first!, pattern: "\\S\\s{2,}\\S") {
            let rows = lines.map { line -> [String] in
                splitRegex(line, pattern: "\\s{2,}")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
            }.filter { $0.count >= 2 }
            if !rows.isEmpty { return ParsedTable(rows: rows, source: "空白对齐") }
        }

        return nil
    }

    // MARK: - CSV / 代码生成

    static func csv(_ table: ParsedTable) -> String {
        table.rows.map { row in
            row.map(csvCell).joined(separator: ",")
        }.joined(separator: "\n")
    }

    static func pythonCode(_ table: ParsedTable) -> String {
        let rowsLiteral = table.rows.map { row in
            "[" + row.map { "\"\(escape($0))\"" }.joined(separator: ", ") + "]"
        }.joined(separator: ",\n    ")
        return "import pandas as pd\n\ndf = pd.DataFrame([\n    \(rowsLiteral)\n])"
    }

    static func rCode(_ table: ParsedTable) -> String {
        let header = table.rows.first ?? []
        let body = Array(table.rows.dropFirst())
        var lines = ["df <- data.frame("]
        for (i, col) in header.enumerated() {
            let name = col.isEmpty ? "V\(i + 1)" : col
            let vals = body.map { row in
                row.indices.contains(i) ? "\"\(escape(row[i]))\"" : "NA"
            }.joined(separator: ", ")
            lines.append("  `\(name)` = c(\(vals)),")
        }
        if lines.count > 1 { lines[lines.count - 1].removeLast() }
        lines.append(")")
        return lines.joined(separator: "\n")
    }

    // MARK: - 私有

    private static func parseMarkdown(_ lines: [String]) -> [[String]] {
        var rows: [[String]] = []
        for line in lines {
            let t = line.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("|"), t.hasSuffix("|") else { continue }
            let inner = String(t.dropFirst().dropLast())
            let cells = inner.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            if cells.allSatisfy({ matchesRegex($0, pattern: "^:?-+:?$") }) { continue }
            rows.append(cells)
        }
        return rows
    }

    private static func parseHTML(_ s: String) -> [[String]] {
        var rows: [[String]] = []
        guard let rowRE = try? NSRegularExpression(pattern: "<tr[^>]*>(.*?)</tr>",
                                                   options: [.caseInsensitive, .dotMatchesLineSeparators]),
              let cellRE = try? NSRegularExpression(pattern: "<t[dh][^>]*>(.*?)</t[dh]>",
                                                    options: [.caseInsensitive, .dotMatchesLineSeparators]),
              let tagRE = try? NSRegularExpression(pattern: "<[^>]+>", options: []) else { return [] }

        let ns = s as NSString
        rowRE.enumerateMatches(in: s, range: NSRange(location: 0, length: ns.length)) { match, _, _ in
            guard let match else { return }
            let rowHTML = ns.substring(with: match.range(at: 1))
            let rowNS = rowHTML as NSString
            var cells: [String] = []
            cellRE.enumerateMatches(in: rowHTML,
                                    range: NSRange(location: 0, length: rowNS.length)) { cm, _, _ in
                guard let cm else { return }
                var cell = rowNS.substring(with: cm.range(at: 1))
                cell = tagRE.stringByReplacingMatches(
                    in: cell,
                    range: NSRange(location: 0, length: (cell as NSString).length),
                    withTemplate: ""
                )
                cells.append(decodeEntities(cell).trimmingCharacters(in: .whitespacesAndNewlines))
            }
            if !cells.isEmpty { rows.append(cells) }
        }
        return rows
    }

    private static func decodeEntities(_ s: String) -> String {
        var r = s
        for (a, b) in [("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"),
                       ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'")] {
            r = r.replacingOccurrences(of: a, with: b)
        }
        if let re = try? NSRegularExpression(pattern: "&#(\\d+);", options: []) {
            let ns = r as NSString
            var result = ""
            var last = 0
            for m in re.matches(in: r, range: NSRange(location: 0, length: ns.length)) {
                result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                if let code = Int(ns.substring(with: m.range(at: 1))), let scalar = UnicodeScalar(code) {
                    result.append(Character(scalar))
                }
                last = m.range.location + m.range.length
            }
            result += ns.substring(from: last)
            r = result
        }
        return r
    }

    private static func matchesRegex(_ s: String, pattern: String) -> Bool {
        guard let re = try? NSRegularExpression(pattern: pattern, options: []) else { return false }
        return re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil
    }

    private static func splitRegex(_ s: String, pattern: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: []) else { return [s] }
        let replaced = re.stringByReplacingMatches(in: s,
                                                   range: NSRange(location: 0, length: (s as NSString).length),
                                                   withTemplate: "\u{1F}")
        return replaced.components(separatedBy: "\u{1F}")
    }

    private static func csvCell(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }
}
