import Foundation

/// The API's JSON: dates as ISO 8601 with milliseconds (read with or without them).
nonisolated enum JSON {
    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let text = try c.decode(String.self)
            if let date = parseDate(text) { return date }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Not an ISO 8601 date: \(text)")
        }
        return d
    }

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(date.formatted(withMilliseconds))
        }
        return e
    }

    private static let withMilliseconds = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let withoutMilliseconds = Date.ISO8601FormatStyle()

    /// "2026-12-05T01:02:03.456Z" (the API) or without the milliseconds.
    static func parseDate(_ text: String) -> Date? {
        if let d = try? Date(text, strategy: withMilliseconds) { return d }
        return try? Date(text, strategy: withoutMilliseconds)
    }
}
