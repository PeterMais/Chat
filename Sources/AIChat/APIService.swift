import Foundation

enum APIError: LocalizedError {
    case missingAPIKey
    case invalidURL
    case http(status: Int, body: String)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Kein API-Key gesetzt. Tippe oben rechts auf das Zahnrad und trage deinen Key ein."
        case .invalidURL:
            return "Die API-URL ist ungültig."
        case .http(let status, let body):
            return "API-Fehler (\(status)): \(body.prefix(500))"
        case .emptyResponse:
            return "Die API hat eine leere Antwort zurückgegeben."
        }
    }
}

struct APIService {
    var baseURL: String
    var apiKey: String
    var model: String
    var systemPrompt: String
    var historyLimit: Int

    init(
        baseURL: String = "https://api.mistral.ai/v1",
        apiKey: String = "",
        model: String = "mistral-large-latest",
        systemPrompt: String = "Du bist ein hilfreicher Assistent. Antworte auf Deutsch, es sei denn, der Nutzer schreibt in einer anderen Sprache.",
        historyLimit: Int = 20
    ) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.model = model
        self.systemPrompt = systemPrompt
        self.historyLimit = historyLimit
    }

    func send(messages: [ChatMessage]) async throws -> String {
        guard !apiKey.isEmpty else { throw APIError.missingAPIKey }

        guard let url = URL(string: baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .appendingPathComponent("chat/completions")) else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 120

        let body: [String: Any] = [
            "model": model,
            "messages": payloadMessages(from: messages),
            "stream": false
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidURL
        }

        guard (200..<300).contains(http.statusCode) else {
            let errorBody = String(data: data, encoding: .utf8) ?? ""
            throw APIError.http(status: http.statusCode, body: errorBody)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw APIError.emptyResponse
        }

        return content
    }

    private func payloadMessages(from messages: [ChatMessage]) -> [[String: Any]] {
        var payload: [[String: Any]] = []

        if !systemPrompt.isEmpty {
            payload.append(["role": "system", "content": systemPrompt])
        }

        let recent = messages.filter { $0.role != .system }.suffix(historyLimit)

        for message in recent {
            if message.attachments.isEmpty {
                payload.append(["role": message.role.rawValue, "content": message.text])
                continue
            }

            var parts: [[String: Any]] = []

            if !message.text.isEmpty {
                parts.append(["type": "text", "text": message.text])
            }

            for attachment in message.attachments {
                switch attachment.kind {
                case .image(let imageData, let mediaType):
                    let dataURL = "data:\(mediaType);base64,\(imageData.base64EncodedString())"
                    parts.append([
                        "type": "image_url",
                        "image_url": ["url": dataURL]
                    ])
                case .text(let content):
                    var textPart = "Dateianhang: \(attachment.name)\n\n"
                    textPart += content
                    parts.append(["type": "text", "text": textPart])
                case .binary(let mimeType):
                    let info = """
                    Dateianhang: \(attachment.name)
                    Typ: \(mimeType), Größe: \(ByteCountFormatter.string(fromByteCount: Int64(attachment.size), countStyle: .file))
                    Der Inhalt dieser Datei kann als Text nicht übermittelt werden.
                    """
                    parts.append(["type": "text", "text": info])
                }
            }

            payload.append(["role": message.role.rawValue, "content": parts])
        }

        return payload
    }
}
