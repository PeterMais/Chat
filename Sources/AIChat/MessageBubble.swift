import SwiftUI
import UIKit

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
