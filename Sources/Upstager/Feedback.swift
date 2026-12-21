import AppKit

struct FeedbackDraft {
    static let issues = URL(string: "https://github.com/jhammond045/upstager/issues/new")!
    var subject = ""
    var message = ""

    var fields: [String: String]? {
        let title = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !body.isEmpty, !title.contains(where: \.isNewline) else { return nil }
        return ["subject": title, "message": body]
    }

    var issueURL: URL? {
        guard let fields, let title = fields["subject"], let body = fields["message"] else { return nil }
        // Encode literal plus signs too, since GitHub decodes them as spaces.
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        guard let encodedTitle = title.addingPercentEncoding(withAllowedCharacters: safe),
              let encodedBody = body.addingPercentEncoding(withAllowedCharacters: safe) else { return nil }
        return URL(string: "\(Self.issues.absoluteString)?title=\(encodedTitle)&body=\(encodedBody)")
    }
}

// The recipient and notification settings live only in Formspree.
struct FeedbackEndpoint {
    let url: URL

    init?(_ id: String) {
        let id = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id.range(of: "^[a-z0-9]{8}$", options: .regularExpression) != nil,
              let url = URL(string: "https://formspree.io/f/" + id) else { return nil }
        self.url = url
    }

    static let bundled: FeedbackEndpoint? = {
        guard let file = Bundle.main.url(forResource: "feedback-id", withExtension: "txt"),
              let id = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        return FeedbackEndpoint(id)
    }()

    func send(_ fields: [String: String]) async throws -> Int {
        var request = URLRequest(url: url, timeoutInterval: 25)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(fields)
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (_, response) = try await session.data(for: request, delegate: NoRedirect())
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return http.statusCode
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
}

@MainActor
final class FeedbackWindow: NSWindow, NSTextFieldDelegate, NSTextViewDelegate {
    private var sending = false
    private let endpoint = FeedbackEndpoint.bundled
    private let destination = NSSegmentedControl(labels: ["Local draft", "Public GitHub issue"],
                                                 trackingMode: .selectOne, target: nil, action: nil)
    private let note = NSTextField(wrappingLabelWithString: "")
    private let subject = NSTextField()
    private let message = NSTextView.scrollableTextView()
    private var editor: NSTextView { message.documentView as! NSTextView }
    private let review = NSButton(title: "", target: nil, action: nil)
    private var publicIssue: Bool { destination.selectedSegment == 1 }
    private var draft: FeedbackDraft { FeedbackDraft(subject: subject.stringValue, message: editor.string) }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 490, height: 390),
                   styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        title = "Upstager Feedback"
        sharingType = .none
        isReleasedWhenClosed = false
        if endpoint != nil { destination.setLabel("Private feedback", forSegment: 0) }
        destination.selectedSegment = 0
        destination.target = self
        destination.action = #selector(updateDestination)
        note.textColor = .secondaryLabelColor
        subject.placeholderString = "Subject"
        subject.setAccessibilityLabel("Subject")
        subject.delegate = self
        editor.setAccessibilityLabel("Message")
        editor.isRichText = false
        editor.font = .systemFont(ofSize: NSFont.systemFontSize)
        editor.textContainerInset = NSSize(width: 5, height: 5)
        editor.delegate = self
        message.borderType = .bezelBorder
        review.target = self
        review.action = #selector(openDraft)
        let copy = NSButton(title: "Copy Feedback", target: self, action: #selector(copyFeedback))
        let buttons = NSStackView(views: [copy, NSView(), review])
        let stack = NSStackView(views: [destination, note, subject, NSTextField(labelWithString: "Message"), message, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = contentView!
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -22)
        ])
        for view in [note, subject, message, buttons] as [NSView] {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        initialFirstResponder = subject
        updateDestination()
        center()
    }

    @objc private func updateDestination() {
        if publicIssue {
            note.stringValue = "Anyone can read a published issue. Remove private information before opening GitHub."
        } else if endpoint != nil {
            note.stringValue = "Send your subject and message privately to Upstager via Formspree. No logs or screenshots are attached."
        } else {
            note.stringValue = "Private delivery is unavailable. Copy your draft before closing."
        }
        review.title = publicIssue ? "Review on GitHub…" : "Send Privately"
        review.isHidden = !publicIssue && endpoint == nil
        updateReview()
    }

    func controlTextDidChange(_ notification: Notification) { updateDestination() }
    func textDidChange(_ notification: Notification) { updateDestination() }
    private func updateReview() {
        review.isEnabled = !sending && draft.fields != nil && (publicIssue || endpoint != nil)
    }

    @objc private func openDraft() {
        guard !sending, let fields = draft.fields else { return }
        if publicIssue {
            guard let url = draft.issueURL, NSWorkspace.shared.open(url) else {
                note.stringValue = "Couldn’t open GitHub. Copy your feedback before closing."
                return
            }
            return
        }
        guard let endpoint else { return }
        setSending(true)
        note.stringValue = "Sending privately…"
        Task {
            let status = (try? await endpoint.send(fields)) ?? 0
            setSending(false)
            switch status {
            case 200..<300:
                subject.stringValue = ""
                editor.string = ""
                updateReview()
                note.stringValue = "Thank you. Formspree accepted your feedback."
            case 429:
                note.stringValue = "Too many submissions. Wait a minute before trying again."
            default:
                note.stringValue = "Couldn’t confirm delivery. Your draft is still here. Try again or copy it."
            }
        }
    }

    private func setSending(_ active: Bool) {
        sending = active
        destination.isEnabled = !active
        subject.isEditable = !active
        editor.isEditable = !active
        standardWindowButton(.closeButton)?.isEnabled = !active
        updateReview()
    }

    @objc private func copyFeedback() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(draft.subject + "\n\n" + draft.message, forType: .string)
    }
}

extension AppDelegate {
    @objc func openFeedback() {
        if feedbackWindow?.isVisible != true { feedbackWindow = FeedbackWindow() }
        NSApp.activate(ignoringOtherApps: true)
        feedbackWindow?.makeKeyAndOrderFront(nil)
    }

    @objc func reportIssue() {
        NSWorkspace.shared.open(FeedbackDraft.issues)
    }
}
