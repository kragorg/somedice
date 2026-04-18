import Foundation

public enum OutputMode: String, CaseIterable {
    case normal
    case atLeast = "at-least"
    case atMost = "at-most"
    case transposed
    case summary
}

public enum OutputFormat {
    case table
    case csv
}

public struct OutputEntry {
    public let label: String
    public let distribution: Distribution

    public init(label: String, distribution: Distribution) {
        self.label = label
        self.distribution = distribution
    }
}

public struct Formatter {
    public let mode: OutputMode
    public let format: OutputFormat

    public init(mode: OutputMode = .normal, format: OutputFormat = .table) {
        self.mode = mode
        self.format = format
    }

    public func format(outputs: [(Distribution, String)]) -> String {
        let entries = outputs.map { OutputEntry(label: $1, distribution: $0) }
        switch format {
        case .csv: return formatCSV(entries)
        case .table: return formatTable(entries)
        }
    }

    // MARK: - CSV Export

    private func formatCSV(_ entries: [OutputEntry]) -> String {
        switch mode {
        case .normal:
            return formatCSVNormal(entries)
        case .atLeast:
            return formatCSVCumulative(entries, atLeast: true)
        case .atMost:
            return formatCSVCumulative(entries, atLeast: false)
        case .transposed:
            return formatCSVTransposed(entries)
        case .summary:
            return formatCSVSummary(entries)
        }
    }

    private func formatCSVNormal(_ entries: [OutputEntry]) -> String {
        var buf = ""
        for entry in entries {
            let d = entry.distribution
            buf += "\"\(entry.label)\""
            if !d.isEmpty {
                buf += ",\(d.mean),\(d.standardDeviation)"
                buf += ",\(d.minValue),\(d.maxValue)"
            }
            buf += "\n#,%\n"
            for (v, p) in d.sortedOutcomes {
                let pct = p * 100.0
                buf += "\(v),\(pct)\n"
            }
            buf += "\n"
        }
        return buf
    }

    private func formatCSVCumulative(_ entries: [OutputEntry], atLeast: Bool) -> String {
        var buf = ""
        for entry in entries {
            let d = entry.distribution
            buf += "\"\(entry.label)\""
            if !d.isEmpty {
                buf += ",\(d.mean),\(d.standardDeviation)"
                buf += ",\(d.minValue),\(d.maxValue)"
            }
            buf += "\n#,%\n"
            let sorted = d.sortedOutcomes
            if atLeast {
                var cumulative = 100.0
                for (v, p) in sorted {
                    buf += "\(v),\(cumulative)\n"
                    cumulative -= p * 100.0
                }
            } else {
                var cumulative = 0.0
                for (v, p) in sorted {
                    cumulative += p * 100.0
                    buf += "\(v),\(cumulative)\n"
                }
            }
            buf += "\n"
        }
        return buf
    }

    private func formatCSVTransposed(_ entries: [OutputEntry]) -> String {
        guard !entries.isEmpty else { return "" }
        // Find all unique values across all distributions
        var allValues = Set<Int>()
        for entry in entries {
            for v in entry.distribution.outcomes.keys {
                allValues.insert(v)
            }
        }
        let sortedValues = allValues.sorted()

        var buf = ""
        for value in sortedValues {
            buf += "\"\(value)\"\n\"output\",%\n"
            for (i, entry) in entries.enumerated() {
                let pct = (entry.distribution.outcomes[value] ?? 0) * 100.0
                if pct > 0 {
                    buf += "\"\(entry.label)\",\(pct)\n"
                }
            }
            buf += "\n"
        }
        return buf
    }

    private func formatCSVSummary(_ entries: [OutputEntry]) -> String {
        var buf = "\"mean\"\n\"output\",#\n"
        for entry in entries {
            buf += "\"\(entry.label)\",\(entry.distribution.mean)\n"
        }
        buf += "\n\"deviation\"\n\"output\",#\n"
        for entry in entries {
            buf += "\"\(entry.label)\",\(entry.distribution.standardDeviation)\n"
        }
        buf += "\n\"maximum\"\n\"output\",#\n"
        for entry in entries {
            buf += "\"\(entry.label)\",\(entry.distribution.maxValue)\n"
        }
        buf += "\n\"minimum\"\n\"output\",#\n"
        for entry in entries {
            buf += "\"\(entry.label)\",\(entry.distribution.minValue)\n"
        }
        buf += "\n"
        return buf
    }

    // MARK: - Text Table

    private func formatTable(_ entries: [OutputEntry]) -> String {
        switch mode {
        case .normal:
            return formatTableNormal(entries)
        case .atLeast:
            return formatTableCumulative(entries, atLeast: true)
        case .atMost:
            return formatTableCumulative(entries, atLeast: false)
        case .transposed:
            return formatTableTransposed(entries)
        case .summary:
            return formatTableSummary(entries)
        }
    }

    private func formatTableNormal(_ entries: [OutputEntry]) -> String {
        var buf = ""
        for entry in entries {
            let d = entry.distribution
            buf += "\(entry.label)"
            if !d.isEmpty {
                buf += " (\(String(format: "%.2f", d.mean)) / \(String(format: "%.2f", d.standardDeviation)))"
            }
            buf += "\n"
            buf += formatTableRows(d.sortedOutcomes.map { ($0.0, $0.1 * 100.0) })
            buf += "\n"
        }
        return buf
    }

    private func formatTableCumulative(_ entries: [OutputEntry], atLeast: Bool) -> String {
        var buf = ""
        for entry in entries {
            let d = entry.distribution
            buf += "\(entry.label)"
            if !d.isEmpty {
                buf += " (\(String(format: "%.2f", d.mean)) / \(String(format: "%.2f", d.standardDeviation)))"
            }
            buf += "\n"

            let sorted = d.sortedOutcomes
            var rows: [(Int, Double)] = []
            if atLeast {
                var cumulative = 100.0
                for (v, p) in sorted {
                    rows.append((v, cumulative))
                    cumulative -= p * 100.0
                }
            } else {
                var cumulative = 0.0
                for (v, p) in sorted {
                    cumulative += p * 100.0
                    rows.append((v, cumulative))
                }
            }
            buf += formatTableRows(rows)
            buf += "\n"
        }
        return buf
    }

    private func formatTableTransposed(_ entries: [OutputEntry]) -> String {
        guard !entries.isEmpty else { return "" }
        var allValues = Set<Int>()
        for entry in entries {
            for v in entry.distribution.outcomes.keys { allValues.insert(v) }
        }
        let sortedValues = allValues.sorted()

        var buf = ""
        for value in sortedValues {
            buf += "\(value)\n"
            for entry in entries {
                let pct = (entry.distribution.outcomes[value] ?? 0) * 100.0
                if pct > 0 {
                    buf += "  \(entry.label): \(String(format: "%.2f", pct))\n"
                }
            }
            buf += "\n"
        }
        return buf
    }

    private func formatTableSummary(_ entries: [OutputEntry]) -> String {
        var buf = ""
        let headers = ["mean", "deviation", "maximum", "minimum"]
        let extractors: [(Distribution) -> String] = [
            { String(format: "%.2f", $0.mean) },
            { String(format: "%.2f", $0.standardDeviation) },
            { "\($0.maxValue)" },
            { "\($0.minValue)" },
        ]
        for (header, extractor) in zip(headers, extractors) {
            buf += "\(header)\n"
            for entry in entries {
                buf += "  \(entry.label): \(extractor(entry.distribution))\n"
            }
            buf += "\n"
        }
        return buf
    }

    /// Format rows as aligned text table with bar chart.
    private func formatTableRows(_ rows: [(Int, Double)]) -> String {
        guard !rows.isEmpty else { return "" }
        let maxLabel = rows.map { "\($0.0)".count }.max() ?? 1
        let maxPct = rows.map { $0.1 }.max() ?? 100.0
        let barWidth = 40

        var buf = ""
        for (value, pct) in rows {
            let label = String(repeating: " ", count: maxLabel - "\(value)".count) + "\(value)"
            let pctStr = String(format: "%6.2f", pct)
            let filled = maxPct > 0 ? Int((pct / max(maxPct, 100.0)) * Double(barWidth)) : 0
            let bar = String(repeating: "█", count: filled)
            buf += "  \(label)  \(pctStr)%  \(bar)\n"
        }
        return buf
    }
}
