import Foundation

public enum MeetingSpeaker: String, Sendable {
    case me = "Me"
    case them = "Them"
}

/// One transcribed segment of a meeting.
public struct MeetingLine: Equatable, Sendable {
    /// Seconds from the start of the meeting.
    public var start: TimeInterval
    public var end: TimeInterval
    public var speaker: MeetingSpeaker
    public var text: String

    public init(start: TimeInterval, end: TimeInterval, speaker: MeetingSpeaker, text: String) {
        self.start = start
        self.end = end
        self.speaker = speaker
        self.text = text
    }

    /// `[00:01:23] **Me:** text`
    public var markdown: String {
        "[\(MeetingTranscript.timestamp(start))] **\(speaker.rawValue):** \(text)"
    }
}

/// Builds the final, readable transcript from segments that finished in any order.
public enum MeetingTranscript {
    /// Lines from the same speaker closer than this are joined into one paragraph.
    static let mergeGap: TimeInterval = 2
    /// …unless the paragraph would get longer than this (keeps timestamps useful).
    static let maxParagraph: TimeInterval = 60

    /// Drops mic echo of the other side, sorts by time, and joins back-to-back lines.
    public static func clean(_ lines: [MeetingLine]) -> [MeetingLine] {
        let them = lines.filter { $0.speaker == .them }
        let kept = lines.filter { $0.speaker == .them || !isBleed($0, in: them) }
        let sorted = kept.sorted { ($0.start, $0.speaker == .me ? 0 : 1) < ($1.start, $1.speaker == .me ? 0 : 1) }

        var merged: [MeetingLine] = []
        for line in sorted {
            if var last = merged.last, last.speaker == line.speaker,
                line.start - last.end < mergeGap, line.end - last.start <= maxParagraph
            {
                last.text += " " + line.text
                last.end = max(last.end, line.end)
                merged[merged.count - 1] = last
            } else {
                merged.append(line)
            }
        }
        return merged
    }

    /// True when a "Me" line is really the mic hearing the other side through speakers:
    /// it overlaps their speech in time and most of its words are in what they said.
    public static func isBleed(_ me: MeetingLine, in them: [MeetingLine]) -> Bool {
        guard me.speaker == .me else { return false }
        let meWords = words(me.text)
        guard meWords.count >= 3 else { return false }

        let overlapping = them.filter { $0.start < me.end + 1 && $0.end > me.start - 1 }
        guard !overlapping.isEmpty else { return false }
        let theirWords = Set(overlapping.flatMap { words($0.text) })
        let shared = meWords.filter { theirWords.contains($0) }.count
        return Double(shared) / Double(meWords.count) >= 0.6
    }

    /// The whole transcript as Markdown.
    public static func markdown(title: String, duration: TimeInterval, lines: [MeetingLine]) -> String {
        var out = "# \(title)\n\nDuration: \(timestamp(duration))\n\n"
        out += lines.map(\.markdown).joined(separator: "\n\n")
        return out + "\n"
    }

    /// `HH:MM:SS`
    public static func timestamp(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }

    static func words(_ text: String) -> [String] {
        text.lowercased()
            .split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "'") })
            .map(String.init)
    }
}
