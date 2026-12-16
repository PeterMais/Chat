import SwiftUI
import UIKit

// MARK: - Modelle

struct Attachment: Identifiable, Equatable {
    enum Kind: Equatable {
        case image(imageData: Data, mediaType: String)
        case text(content: String)
        case binary(mimeType: String)
    }

    let id: String
    let name: String
    let size: Int
    let kind: Kind

    init(id: String = UUID().uuidString, name: String, data: Data) {
        self.id = id
        self.name = name
        self.size = data.count
        self.kind = Attachment.classify(name: name, data: data)
    }

    private static let textExtensions: Set<String> = [
        "txt", "md", "markdown", "csv", "tsv", "json", "yaml", "yml", "xml", "html",
        "css", "js", "ts", "jsx", "tsx", "swift", "py", "rb", "go", "rs", "java",
        "kt", "c", "h", "cpp", "hpp", "cs", "php", "sh", "bash", "zsh", "sql",
        "toml", "ini", "cfg", "conf", "log", "plist", "svg", "vue", "svelte"
    ]

    private static let imageExtensions: [String: String] = [
        "png": "image/png",
        "jpg": "image/jpeg",
        "jpeg": "image/jpeg",
        "gif": "image/gif",
        "webp": "image/webp",
        "heic": "image/heic",
        "heif": "image/heif",
        "bmp": "image/bmp"
    ]

    private static func classify(name: String, data: Data) -> Kind {
        let ext = (name as NSString).pathExtension.lowercased()

        if let mediaType = imageExtensions[ext] {
            return .image(imageData: data, mediaType: mediaType)
        }

        if textExtensions.contains(ext), let text = String(data: data, encoding: .utf8) {
            return .text(content: text)
        }

        if let text = String(data: data, encoding: .utf8), text.contains(where: { !$0.isPrintableFallback }) {
            return .text(content: text)
        }

        return .binary(mimeType: mime(for: ext))
    }

    private static func mime(for ext: String) -> String {
        switch ext {
        case "pdf": return "application/pdf"
        case "zip": return "application/zip"
        case "mp3": return "audio/mpeg"
        case "mp4", "mov": return "video/mp4"
        case "doc", "docx": return "application/msword"
        case "xls", "xlsx": return "application/vnd.ms-excel"
        case "ppt", "pptx": return "application/vnd.ms-powerpoint"
        default: return "application/octet-stream"
        }
    }

    var isImage: Bool {
        if case .image = kind { return true }
        return false
    }

    var displayKind: String {
        switch kind {
        case .image: return "Bild"
        case .text: return "Text"
        case .binary(let mime): return mime
        }
    }
}

extension Character {
    var isPrintableFallback: Bool {
        isASCII && !isLetter && !isNumber && !isPunctuation && !isWhitespace && self != "\n" && self != "\t"
    }
}

struct ChatMessage: Identifiable, Equatable {
    enum Role: String, Equatable {
        case user
        case assistant
        case system
    }

    let id: String
    var role: Role
    var text: String
    var attachments: [Attachment]

    init(id: String = UUID().uuidString, role: Role, text: String, attachments: [Attachment] = []) {
        self.id = id
        self.role = role
        self.text = text
        self.attachments = attachments
    }
}

// MARK: - API-Service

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

// MARK: - Dateipicker

struct DocumentPickerView: UIViewControllerRepresentable {
    var onPick: ([URL]) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(documentTypes: ["public.item"], in: .import)
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void

        init(onPick: @escaping ([URL]) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }
    }
}

extension URL {
    func readAttachmentData() -> Data? {
        let secure = startAccessingSecurityScopedResource()
        defer { if secure { stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: self)
    }
}

// MARK: - App

@main
struct AIChatApp: App {
    var body: some Scene {
        WindowGroup {
            ChatView()
        }
    }
}

// MARK: - Chat-View

struct ChatView: View {
    @State private var messages: [ChatMessage] = []
    @State private var draft: String = ""
    @State private var pendingAttachments: [Attachment] = []
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var showSettings = false
    @State private var showFilePicker = false

    @AppStorage("api.baseURL") private var baseURLString = "https://api.mistral.ai/v1"
    @AppStorage("api.key") private var apiKey = ""
    @AppStorage("api.model") private var model = "mistral-large-latest"
    @AppStorage("api.systemPrompt") private var systemPrompt = "Du bist ein hilfreicher Assistent. Antworte auf Deutsch, es sei denn, der Nutzer schreibt in einer anderen Sprache."

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                messageList

                if let error = errorMessage {
                    errorBanner(error)
                }

                inputBar
            }
            .navigationTitle("AI Chat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        messages.removeAll()
                        errorMessage = nil
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .disabled(messages.isEmpty || isSending)

                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .sheet(isPresented: $showFilePicker) {
                DocumentPickerView { urls in
                    handlePickedFiles(urls)
                }
            }
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    if messages.isEmpty {
                        emptyState
                    }

                    ForEach(messages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                    }

                    if isSending {
                        HStack {
                            ProgressView()
                                .padding(.leading, 20)
                            Text("denkt nach …")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .id("thinking")
                    }
                }
                .padding()
            }
            .onChange(of: messages.count) { _, _ in
                scrollToBottom(proxy)
            }
            .onChange(of: isSending) { _, _ in
                scrollToBottom(proxy)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
            Text("Schreib dem KI-Modell los.")
                .font(.headline)
            Text("Tippe auf das 📎-Symbol, um Dateien anzuhängen.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    private func errorBanner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text(text)
                .font(.footnote)
            Spacer()
            Button {
                errorMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
            }
        }
        .padding(10)
        .background(Color.red.opacity(0.12))
    }

    private var inputBar: some View {
        VStack(spacing: 8) {
            if !pendingAttachments.isEmpty {
                pendingAttachmentChips
            }

            HStack(alignment: .bottom, spacing: 8) {
                Button {
                    showFilePicker = true
                } label: {
                    Image(systemName: "paperclip")
                        .font(.title3)
                }
                .disabled(isSending)

                TextField("Nachricht …", text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .padding(10)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                Button {
                    Task { await send() }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                }
                .disabled(isSending || (draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pendingAttachments.isEmpty))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(.bar)
    }

    private var pendingAttachmentChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(pendingAttachments) { attachment in
                    AttachmentChip(attachment: attachment) {
                        pendingAttachments.removeAll { $0.id == attachment.id }
                    }
                }
            }
            .padding(.horizontal, 12)
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        guard let last = messages.last else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            proxy.scrollTo(last.id, anchor: .bottom)
        }
    }

    private func handlePickedFiles(_ urls: [URL]) {
        for url in urls {
            guard let data = url.readAttachmentData() else {
                errorMessage = "Datei konnte nicht gelesen werden: \(url.lastPathComponent)"
                continue
            }
            pendingAttachments.append(Attachment(name: url.lastPathComponent, data: data))
        }
    }

    private func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let attachments = pendingAttachments
        guard !text.isEmpty || !attachments.isEmpty else { return }

        draft = ""
        pendingAttachments = []
        errorMessage = nil
        messages.append(ChatMessage(role: .user, text: text, attachments: attachments))
        isSending = true

        do {
            let service = APIService(
                baseURL: baseURLString,
                apiKey: apiKey,
                model: model,
                systemPrompt: systemPrompt
            )
            let reply = try await service.send(messages: messages)
            messages.append(ChatMessage(role: .assistant, text: reply))
        } catch {
            errorMessage = error.localizedDescription
            if let last = messages.last, last.role == .user {
                draft = last.text
                pendingAttachments = last.attachments
                messages.removeLast()
            }
        }

        isSending = false
    }
}

struct AttachmentChip: View {
    let attachment: Attachment
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(attachment.name)
                .lineLimit(1)
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
            }
        }
        .font(.footnote)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemBackground))
        .clipShape(Capsule())
    }

    private var icon: String {
        switch attachment.kind {
        case .image: return "photo"
        case .text: return "doc.text"
        case .binary: return "doc"
        }
    }
}

// MARK: - Nachrichtendarstellung

struct MessageBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack(alignment: .top) {
            if message.role == .assistant { Spacer(minLength: 0) }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 6) {
                if !message.attachments.isEmpty {
                    attachmentViews
                }

                if !message.text.isEmpty {
                    Text(message.text)
                        .textSelection(.enabled)
                        .padding(12)
                        .background(bubbleColor)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }

            if message.role == .user { Spacer(minLength: 0) }
        }
        .padding(.horizontal, 4)
    }

    private var bubbleColor: Color {
        message.role == .user ? Color.accentColor.opacity(0.85) : Color(.secondarySystemBackground)
    }

    @ViewBuilder
    private var attachmentViews: some View {
        let images = message.attachments.filter { $0.isImage }
        let others = message.attachments.filter { !$0.isImage }

        if !images.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(images) { attachment in
                        AttachmentImage(attachment: attachment)
                    }
                }
            }
        }

        ForEach(others) { attachment in
            HStack(spacing: 6) {
                Image(systemName: "doc.fill")
                    .font(.footnote)
                VStack(alignment: .leading, spacing: 2) {
                    Text(attachment.name)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                    Text("\(attachment.displayKind) · \(ByteCountFormatter.string(fromByteCount: Int64(attachment.size), countStyle: .file))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(8)
            .background(Color(.tertiarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}

struct AttachmentImage: View {
    let attachment: Attachment

    var body: some View {
        Group {
            if case .image(let data, _) = attachment.kind,
               let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 140, height: 140)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.tertiarySystemBackground))
                    .frame(width: 140, height: 140)
                    .overlay {
                        Image(systemName: "photo")
                            .foregroundStyle(.secondary)
                    }
            }
        }
    }
}

// MARK: - Einstellungen

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @AppStorage("api.baseURL") private var baseURL = "https://api.mistral.ai/v1"
    @AppStorage("api.key") private var apiKey = ""
    @AppStorage("api.model") private var model = "mistral-large-latest"
    @AppStorage("api.systemPrompt") private var systemPrompt = "Du bist ein hilfreicher Assistent. Antworte auf Deutsch, es sei denn, der Nutzer schreibt in einer anderen Sprache."

    var body: some View {
        NavigationStack {
            Form {
                Section("Anbieter") {
                    Menu {
                        Button("Mistral") { apply(baseURL: "https://api.mistral.ai/v1", model: "mistral-large-latest") }
                        Button("OpenAI") { apply(baseURL: "https://api.openai.com/v1", model: "gpt-4o-mini") }
                    } label: {
                        Label("Voreinstellung laden", systemImage: "square.and.arrow.down")
                    }
                }

                Section("API") {
                    TextField("Base-URL", text: $baseURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    SecureField("API-Key", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Modell (z. B. mistral-large-latest)", text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("System-Prompt") {
                    TextField("Text", text: $systemPrompt, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section {
                    Text("Der API-Key wird in den App-Einstellungen des Geräts gespeichert. Nutze in Swift Playgrounds nur Test-Keys und widerrufe sie, wenn du die App nicht mehr brauchst.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }

    private func apply(baseURL newBaseURL: String, model newModel: String) {
        baseURL = newBaseURL
        model = newModel
    }
}
