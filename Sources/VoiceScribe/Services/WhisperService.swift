import Foundation

/// Sends a recorded .wav file to OpenAI's Whisper API and returns the raw transcript.
class WhisperService {

    private let apiKey: String
    private let language: String

    init(apiKey: String, language: String = "en") {
        self.apiKey = apiKey
        self.language = language
    }

    // MARK: - Transcribe

    func transcribe(fileURL: URL) async throws -> String {
        guard !apiKey.isEmpty else {
            throw WhisperError.missingAPIKey
        }

        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw WhisperError.fileNotFound
        }

        let audioData = try Data(contentsOf: fileURL)
        guard !audioData.isEmpty else {
            throw WhisperError.emptyAudio
        }

        // Build multipart/form-data request
        let boundary = "VoiceScribe-\(UUID().uuidString)"
        let url = URL(string: "https://api.openai.com/v1/audio/transcriptions")!

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = buildMultipartBody(
            audioData: audioData,
            boundary: boundary
        )

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw WhisperError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            if let errorBody = try? JSONDecoder().decode(OpenAIError.self, from: data) {
                throw WhisperError.apiError(errorBody.error.message)
            }
            throw WhisperError.httpError(httpResponse.statusCode)
        }

        // Response is plain text (response_format: "text")
        guard let transcript = String(data: data, encoding: .utf8) else {
            throw WhisperError.decodingFailed
        }

        // Clean up the temp file
        try? FileManager.default.removeItem(at: fileURL)

        return transcript.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Multipart Body

    private func buildMultipartBody(audioData: Data, boundary: String) -> Data {
        var body = Data()
        let crlf = "\r\n"

        func append(_ string: String) {
            body.append(Data(string.utf8))
        }

        // model field
        append("--\(boundary)\(crlf)")
        append("Content-Disposition: form-data; name=\"model\"\(crlf)\(crlf)")
        append("whisper-1\(crlf)")

        // language field
        append("--\(boundary)\(crlf)")
        append("Content-Disposition: form-data; name=\"language\"\(crlf)\(crlf)")
        append("\(language)\(crlf)")

        // response_format field — "text" returns plain string, not JSON
        append("--\(boundary)\(crlf)")
        append("Content-Disposition: form-data; name=\"response_format\"\(crlf)\(crlf)")
        append("text\(crlf)")

        // prompt field — biases Whisper away from common training-set
        // hallucinations ("Thank you", "Subscribe", random YouTube subtitle
        // text). Sets up the audio context as casual dictation.
        append("--\(boundary)\(crlf)")
        append("Content-Disposition: form-data; name=\"prompt\"\(crlf)\(crlf)")
        append("The following is a clean dictation of casual or technical English speech. The speaker may pause, restart, or trail off mid-sentence.\(crlf)")

        // temperature field — 0 makes Whisper greedier and less prone to
        // creative hallucinations on ambiguous audio.
        append("--\(boundary)\(crlf)")
        append("Content-Disposition: form-data; name=\"temperature\"\(crlf)\(crlf)")
        append("0\(crlf)")

        // audio file field — filename must have recognised extension
        append("--\(boundary)\(crlf)")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"recording.wav\"\(crlf)")
        append("Content-Type: audio/wav\(crlf)\(crlf)")
        body.append(audioData)
        append("\(crlf)")

        // closing boundary
        append("--\(boundary)--\(crlf)")

        return body
    }
}

// MARK: - Error Models

private struct OpenAIError: Decodable {
    let error: ErrorDetail

    struct ErrorDetail: Decodable {
        let message: String
    }
}

// MARK: - Errors

enum WhisperError: LocalizedError {
    case missingAPIKey
    case fileNotFound
    case emptyAudio
    case invalidResponse
    case httpError(Int)
    case apiError(String)
    case decodingFailed

    var errorDescription: String? {
        switch self {
        case .missingAPIKey: return "No OpenAI API key set. Add it in Settings."
        case .fileNotFound: return "Audio file not found."
        case .emptyAudio: return "Recording was empty — nothing to transcribe."
        case .invalidResponse: return "Invalid response from Whisper API."
        case .httpError(let code): return "Whisper API returned HTTP \(code)."
        case .apiError(let msg): return "Whisper API error: \(msg)"
        case .decodingFailed: return "Could not decode Whisper response."
        }
    }
}
