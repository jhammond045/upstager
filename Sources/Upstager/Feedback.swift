import AppKit

struct FeedbackDraft {
    static let issues = URL(string: "https://github.com/jhammond045/upstager/issues/new")!
    var subject = ""
    var message = ""

    func url(publicIssue: Bool) -> URL? {
        let title = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !body.isEmpty, !title.contains(where: \.isNewline) else { return nil }
        guard publicIssue else { return nil }
        // Encode literal plus signs too, since GitHub decodes them as spaces.
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        guard let encodedTitle = title.addingPercentEncoding(withAllowedCharacters: safe),
              let encodedBody = body.addingPercentEncoding(withAllowedCharacters: safe) else { return nil }
        return URL(string: "\(Self.issues.absoluteString)?title=\(encodedTitle)&body=\(encodedBody)")
    }
}

@MainActor
final class FeedbackWindow: NSWindow, NSTextFieldDelegate, NSTextViewDelegate {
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
        note.stringValue = publicIssue
            ? "Anyone can read a published issue. Remove private information before opening GitHub."
            : "This draft stays on this Mac. Copy it before closing. Private delivery is unavailable."
        review.title = "Review on GitHub…"
        review.isHidden = !publicIssue
        updateReview()
    }

    func controlTextDidChange(_ notification: Notification) { updateReview() }
    func textDidChange(_ notification: Notification) { updateReview() }
    private func updateReview() { review.isEnabled = draft.url(publicIssue: publicIssue) != nil }

    @objc private func openDraft() {
        guard let url = draft.url(publicIssue: publicIssue) else { return }
        if !NSWorkspace.shared.open(url) {
            note.stringValue = "Couldn’t open GitHub. Copy your feedback before closing."
        }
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
