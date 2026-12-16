import SwiftUI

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
            .onChange(of: messages.count) { _ in
                scrollToBottom(proxy)
            }
            .onChange(of: isSending) { _ in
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
