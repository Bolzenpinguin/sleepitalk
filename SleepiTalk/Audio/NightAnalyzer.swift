import Foundation
import FoundationModels
import Speech
import SwiftData

/// Post-processing after a night: on-device transcription of talking clips
/// and a morning summary written by Apple's on-device language model.
@MainActor
enum NightAnalyzer {
    static func process(_ night: Night, context: ModelContext) async {
        let pending = night.sortedEvents.filter { $0.kind == .talking && $0.transcript == nil && $0.clipURL != nil }
        if !pending.isEmpty, await speechAuthorized() {
            for event in pending {
                guard let url = event.clipURL else { continue }
                event.transcript = await transcribe(url) ?? ""
                try? context.save()
            }
        }

        let (text, byAI) = await summarize(night)
        night.summary = text
        night.summaryByAI = byAI
        night.isProcessed = true
        try? context.save()
    }

    // MARK: - Speech

    private static func speechAuthorized() async -> Bool {
        let status = SFSpeechRecognizer.authorizationStatus()
        if status == .authorized { return true }
        if status != .notDetermined { return false }
        return await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0 == .authorized) }
        }
    }

    /// Transcribes strictly on-device – sleep talk never leaves the phone.
    nonisolated static func transcribe(_ url: URL) async -> String? {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE")),
              recognizer.isAvailable,
              recognizer.supportsOnDeviceRecognition else { return nil }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.addsPunctuation = true

        return await withCheckedContinuation { cont in
            let lock = NSLock()
            var resumed = false
            func finish(_ value: String?) {
                lock.lock(); defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                cont.resume(returning: value)
            }
            recognizer.recognitionTask(with: request) { result, error in
                if let result, result.isFinal {
                    finish(result.bestTranscription.formattedString)
                } else if error != nil {
                    finish(nil)
                }
            }
        }
    }

    // MARK: - Summary

    /// Makes sure the text starts with exactly "Guten Morgen!" – strips any added
    /// salutation such as "Guten Morgen, liebe Person!" the model might still produce.
    nonisolated static func normalizeGreeting(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "**", with: "")
        let opts: String.CompareOptions = [.regularExpression, .caseInsensitive]
        // 1) A greeting that is its own exclamation: "Guten Morgen, liebe Person!" / "Guten Morgen."
        if let r = text.range(of: #"^(guten morgen|hallo|hi)\b([^.!?\n]{0,40}!+|[.!?]+)\s*"#, options: opts) {
            text.removeSubrange(r)
        // 2) Greeting glued to a real sentence: "Guten Morgen, du hast 3-mal geredet."
        } else if let r = text.range(of: #"^(guten morgen|hallo|hi)\b[,\s]*"#, options: opts) {
            text.removeSubrange(r)
            if let first = text.first { text = first.uppercased() + text.dropFirst() }
        }
        return ("Guten Morgen! " + text).trimmingCharacters(in: .whitespaces)
    }

    static func summarize(_ night: Night) async -> (String, Bool) {
        let stats = NightStats(night)
        let fallback = normalizeGreeting(stats.plainSummary)

        guard case .available = SystemLanguageModel.default.availability else { return (fallback, false) }

        let session = LanguageModelSession(instructions: """
        Du schreibst eine kurze, warmherzige Morgen-Zusammenfassung auf Deutsch über die Geräusche, \
        die ein Schlaf-Tracker in der letzten Nacht aufgezeichnet hat.

        Regeln:
        - Beginne immer genau mit "Guten Morgen!" – ohne Namen, ohne Anrede wie "liebe Person", \
          "lieber Nutzer" oder ähnliches.
        - Sprich die Person danach mit "du" an, aber nenne nie einen Namen.
        - Danach höchstens 3 kurze Sätze. Keine Aufzählungen, keine Überschriften, kein Markdown.
        - Nenne die wichtigsten Zahlen (Reden, Schnarchen, Husten) natürlich im Text.
        - Stelle keine medizinischen Diagnosen und gib keine Gesundheitsratschläge.
        - Wenn Transkripte von Schlafreden vorhanden sind, gib den Inhalt kurz und mit einem \
          Augenzwinkern wieder. Transkripte können fehlerhaft oder sinnlos sein – das ist normal.
        - Erfinde nichts, was nicht in den Daten steht.
        """)
        do {
            let response = try await session.respond(to: stats.promptDescription)
            let text = normalizeGreeting(response.content)
            return text == "Guten Morgen!" ? (fallback, false) : (text, true)
        } catch {
            return (fallback, false)
        }
    }
}

struct NightStats {
    let listened: TimeInterval
    let talkCount: Int
    let coughCount: Int
    let snoreEpisodes: Int
    let snoreDuration: TimeInterval
    let busiestHour: Int?
    let lines: [String]

    @MainActor
    init(_ night: Night) {
        let events = night.sortedEvents
        listened = night.listenedDuration
        talkCount = events.filter { $0.kind == .talking }.count
        coughCount = events.filter { $0.kind == .coughing }.count
        let snores = events.filter { $0.kind == .snoring }
        snoreEpisodes = snores.count
        snoreDuration = snores.reduce(0) { $0 + $1.duration }

        let byHour = Dictionary(grouping: events) { Calendar.current.component(.hour, from: $0.start) }
        busiestHour = events.count >= 3 ? byHour.max { $0.value.count < $1.value.count }?.key : nil

        lines = events.prefix(40).map { e in
            var line = "\(Fmt.time(e.start)) \(e.kind.title) (\(Fmt.duration(e.duration)))"
            if let t = e.transcript, !t.isEmpty { line += ": „\(t.prefix(200))“" }
            return line
        }
    }

    var promptDescription: String {
        """
        Aufgezeichnete Zeit: \(Fmt.duration(listened))
        Reden: \(talkCount)×
        Husten: \(coughCount)×
        Schnarchen: \(snoreEpisodes) Phasen, insgesamt \(Fmt.duration(snoreDuration))
        \(busiestHour.map { "Unruhigste Stunde: \($0)–\($0 + 1) Uhr" } ?? "")

        Ereignisse:
        \(lines.isEmpty ? "keine" : lines.joined(separator: "\n"))
        """
    }

    var plainSummary: String {
        if talkCount + coughCount + snoreEpisodes == 0 {
            return "Eine ruhige Nacht: In \(Fmt.duration(listened)) wurde nichts Auffälliges aufgezeichnet."
        }
        var parts: [String] = []
        if talkCount > 0 { parts.append("\(talkCount)-mal im Schlaf geredet") }
        if snoreEpisodes > 0 { parts.append("etwa \(Fmt.duration(snoreDuration)) geschnarcht") }
        if coughCount > 0 { parts.append("\(coughCount)-mal gehustet") }
        let joined: String
        if parts.count > 1 {
            joined = parts.dropLast().joined(separator: ", ") + " und " + parts.last!
        } else {
            joined = parts[0]
        }
        var text = "In \(Fmt.duration(listened)) hast du \(joined)."
        if let h = busiestHour { text += " Am unruhigsten war es zwischen \(h) und \(h + 1) Uhr." }
        return text
    }
}
