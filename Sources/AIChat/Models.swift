import Foundation

struct Attachment: Identifiable, Equatable {
    enum Kind: Equatable {
        case image(imageData: Data, mediaType: String)
        case text(content: String)
        case binary(mimeType: String)
    }

    let id: UUID
    let name: String
    let size: Int
    let kind: Kind

    init(id: UUID = UUID(), name: String, data: Data) {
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

    let id: UUID
    var role: Role
    var text: String
    var attachments: [Attachment]

    init(id: UUID = UUID(), role: Role, text: String, attachments: [Attachment] = []) {
        self.id = id
        self.role = role
        self.text = text
        self.attachments = attachments
    }
}
