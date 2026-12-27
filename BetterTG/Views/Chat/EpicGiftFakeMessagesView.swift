// EpicGiftFakeMessagesView.swift

import TDLibKit
import UIKit

// MARK: - EpicGiftFakeMessagesView

/// WinAyuMorph's fake withdrawal overlay for the @epic_gift_bot chat: three incoming bot bubbles with the gift
/// avatar-less Telegram style, each under its "Открыть приложение" button. It sits over the bottom of the history
/// and lets every touch but the buttons pass through to the chat.
@MainActor final class EpicGiftFakeMessagesView: UIView {
    private let stack = UIStackView()
    private let onOpenApp: () -> Void

    init(onOpenApp: @escaping () -> Void) {
        self.onOpenApp = onOpenApp
        super.init(frame: .zero)
        backgroundColor = .clear
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable) required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(messages: [EpicGiftFakeMessage], language: EpicGiftMessageLanguage) {
        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for message in messages {
            let row = EpicGiftFakeMessageRowView(message: message, language: language, onOpenApp: onOpenApp)
            row.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.8).isActive = true
        }
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let hit = super.hitTest(point, with: event) else { return nil }
        var current: UIView? = hit
        while let view = current, view !== self {
            if view is UIControl { return hit }
            current = view.superview
        }
        return nil
    }
}

// MARK: - EpicGiftFakeMessageRowView

@MainActor private final class EpicGiftFakeMessageRowView: UIView {
    private let column = UIStackView()
    private let bubbleView = UIView()
    private let bubbleBackground = MessageBubbleBackgroundView()
    private let keyboard = MessageInlineKeyboardView()
    private let onOpenApp: () -> Void

    init(message: EpicGiftFakeMessage, language: EpicGiftMessageLanguage, onOpenApp: @escaping () -> Void) {
        self.onOpenApp = onOpenApp
        super.init(frame: .zero)
        bubbleView.translatesAutoresizingMaskIntoConstraints = false
        bubbleView.backgroundColor = .clear
        bubbleBackground.fillColor = .secondarySystemBackground
        bubbleBackground.configure(outgoing: false, merge: MessageBubbleMerge(), tail: true)
        bubbleBackground.translatesAutoresizingMaskIntoConstraints = false
        bubbleView.insertSubview(bubbleBackground, at: 0)

        let textLabel = UILabel()
        textLabel.text = "🎉 \(message.gift) #\(message.number) \(language.withdrawn)\n\n\(language.profileNote)"
        textLabel.font = .systemFont(ofSize: 17)
        textLabel.textColor = .label
        textLabel.numberOfLines = 0
        textLabel.lineBreakMode = .byWordWrapping
        textLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let timeLabel = UILabel()
        timeLabel.text = message.time
        timeLabel.font = .preferredFont(forTextStyle: .caption2)
        timeLabel.textColor = .secondaryLabel
        timeLabel.textAlignment = .right

        let content = UIStackView(arrangedSubviews: [textLabel, timeLabel])
        content.axis = .vertical
        content.alignment = .fill
        content.spacing = 4
        content.translatesAutoresizingMaskIntoConstraints = false
        bubbleView.addSubview(content)
        NSLayoutConstraint.activate([
            bubbleBackground.topAnchor.constraint(equalTo: bubbleView.topAnchor),
            bubbleBackground.leadingAnchor.constraint(equalTo: bubbleView.leadingAnchor),
            bubbleBackground.trailingAnchor.constraint(equalTo: bubbleView.trailingAnchor),
            bubbleBackground.bottomAnchor.constraint(equalTo: bubbleView.bottomAnchor),
            content.topAnchor.constraint(equalTo: bubbleView.topAnchor, constant: 8),
            content.leadingAnchor.constraint(equalTo: bubbleView.leadingAnchor, constant: 10),
            content.trailingAnchor.constraint(equalTo: bubbleView.trailingAnchor, constant: -10),
            content.bottomAnchor.constraint(equalTo: bubbleView.bottomAnchor, constant: -8),
        ])

        let button = InlineKeyboardButton(
            text: language.openAppButton,
            iconCustomEmojiId: 0,
            style: .buttonStyleDefault,
            type: .inlineKeyboardButtonTypeWebApp(TDNativeInlineKeyboardButtonTypeWebApp(
                url: "https://t.me/epic_gift_bot/app",
            )),
        )
        keyboard.translatesAutoresizingMaskIntoConstraints = false
        keyboard.configure(rows: [[button]], isInteractive: true) { [weak self] _, _ in
            self?.onOpenApp()
        }

        column.axis = .vertical
        column.alignment = .fill
        column.spacing = 4
        column.translatesAutoresizingMaskIntoConstraints = false
        column.addArrangedSubview(bubbleView)
        column.addArrangedSubview(keyboard)
        addSubview(column)
        NSLayoutConstraint.activate([
            column.topAnchor.constraint(equalTo: topAnchor),
            column.leadingAnchor.constraint(equalTo: leadingAnchor),
            column.trailingAnchor.constraint(equalTo: trailingAnchor),
            column.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable) required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
