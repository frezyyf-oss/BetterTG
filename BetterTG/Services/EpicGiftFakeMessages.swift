// EpicGiftFakeMessages.swift

import Foundation
import TDLibKit

// MARK: - EpicGiftFakeMessage

/// One synthetic withdrawal in the Epic Gift bot chat, as WinAyuMorph's chat overlay rolls them.
struct EpicGiftFakeMessage: Codable, Equatable {
    var gift: String
    var number: String
    var time: String
}

// MARK: - EpicGiftFakeMessages

/// WinAyuMorph's menu item 7 for the @epic_gift_bot chat: real withdrawal notifications get a random gift and
/// number from its catalog (keeping their length, so the text's entities stay valid), and three fake withdrawals are
/// shown under them. Values stay until the option is turned off and on again, which rolls both anew.
final class EpicGiftFakeMessages: @unchecked Sendable {
    static let shared = EpicGiftFakeMessages()

    private static let settingKey = "BetterTG.settings.epicGiftFakeMessages"
    private static let messagesKey = "BetterTG.epicGiftFakeMessages.messages"
    private static let mappingKey = "BetterTG.epicGiftFakeMessages.withdrawals"
    private static let withdrawalPattern = try! NSRegularExpression(
        pattern: "^🎉 (.+?) #(\\d+) (?:успешно выведен|has been withdrawn)",
    )
    private static let overlayGiftNames = [
        "Neko Helmet", "Crystal Ball", "Victory Medal", "Pretty Posy", "Love Candle",
        "Cupid Charm", "Diamond Ring", "Light Sword", "Jolly Chimp", "Stellar Rocket",
        "Spring Basket", "Signet Ring", "Bonded Ring", "Snoop Dogg", "Money Pot",
        "Desk Calendar", "Witch Hat",
    ]
    private static let giftCatalog = [
        "Neko Helmet", "Crystal Ball", "Victory Medal", "Pretty Posy", "Love Candle",
        "Cupid Charm", "Diamond Ring", "Light Sword", "Jolly Chimp", "Stellar Rocket",
        "Spring Basket", "Signet Ring", "Bonded Ring", "Snoop Dogg", "Money Pot",
        "Desk Calendar", "Witch Hat", "Swiss Watch", "Loot Bag", "Gem Signet",
        "Mini Oscar", "Hoarse Horse", "Jingle Bells", "Sakura Flower", "Eternal Candle",
        "Jack-in-the-Box", "Toy Bear", "Mood Pack", "Swag Bag", "Whip Cupcake",
        "Ginger Cookie", "Lunar Snake", "Heart Box", "Magic Wand", "Golden Cup",
        "Treasure Chest", "Silver Ring", "Golden Ring", "Platinum Ring", "Crown Jewels",
        "Love Letter", "Snow Globe", "Snowflake", "Fireworks", "Champagne",
        "Teddy Bear", "Snow Bunny", "Red Rose", "Gift Box", "Star Dust",
        "Moon Stone", "Sun Flower", "Fire Heart", "Ruby Crown", "Pearl Ring",
        "Gold Watch", "Lucky Coin", "Wish Lamp", "Little Star", "Candy Cane",
        "Liberty Figure", "Mirage Lamp", "Trapped Heart", "Tama Gadget", "UFC Strike",
        "Golden Treasure", "Silver Pendant", "Crystal Kingdom", "Royal Scepter",
        "Golden Phoenix", "Diamond Tiara", "Cosmic Rocket", "Lucky Charm", "Angel Wings",
        "Secret Garden", "Mystic Crystal", "Star Necklace", "Moon Rabbit", "Fire Dragon",
        "Blue Whale", "Pink Dolphin", "White Tiger", "Black Panther", "Golden Eagle",
        "Silver Fox", "Red Panda", "Snow Leopard", "Sea Turtle", "Polar Bear",
        "Koala Bear", "Panda Bear", "Honey Bear", "Lucky Cat", "Rainbow Unicorn",
        "Baby Dragon", "Heart Beat", "Star Light", "Moon Light", "Sun Rise",
    ]

    private let lock = NSLock()
    private let defaults = UserDefaults.standard

    private init() {}

    var isEnabled: Bool {
        locked { isEnabledLocked }
    }

    /// Turns the option on with fresh withdrawal values or off.
    func setEnabled(_ enabled: Bool) {
        locked {
            let wasEnabled = isEnabledLocked
            defaults.set(enabled, forKey: Self.settingKey)
            if enabled, !wasEnabled {
                saveMessagesLocked(Self.makeMessages())
                saveMappingLocked([:])
            }
        }
    }

    /// The three fake withdrawals shown in the Epic Gift chat, rolled on first use.
    func fakeMessages() -> [EpicGiftFakeMessage] {
        locked {
            if let data = defaults.data(forKey: Self.messagesKey),
               let messages = try? JSONDecoder().decode([EpicGiftFakeMessage].self, from: data),
               messages.count == 3
            {
                return messages
            }
            let messages = Self.makeMessages()
            saveMessagesLocked(messages)
            return messages
        }
    }

    /// Patches a real Epic Gift withdrawal notification: the gift and number after "🎉 " become a random pair from
    /// the catalog, of the same length as the original.
    func patchedText(_ text: FormattedText) -> FormattedText {
        let raw = text.text
        guard raw.hasPrefix("🎉 "),
              raw.contains("успешно выведен") || raw.contains("has been withdrawn")
        else { return text }
        return locked {
            guard isEnabledLocked else { return text }
            let source = raw as NSString
            guard let match = Self.withdrawalPattern.firstMatch(
                in: raw,
                range: NSRange(location: 0, length: source.length),
            ) else { return text }
            let giftRange = match.range(at: 1)
            let numberRange = match.range(at: 2)
            let originalGift = source.substring(with: giftRange)
            let originalNumber = source.substring(with: numberRange)
            let key = "\(originalGift) #\(originalNumber)"
            var mapping = loadMappingLocked()
            let replacement: String
            if let existing = mapping[key] {
                replacement = existing
            } else {
                guard let rolled = Self.makeReplacement(
                    gift: originalGift,
                    number: originalNumber,
                    used: Set(mapping.values),
                ) else { return text }
                mapping[key] = rolled
                saveMappingLocked(mapping)
                replacement = rolled
            }
            let range = NSRange(location: giftRange.location, length: NSMaxRange(numberRange) - giftRange.location)
            guard (replacement as NSString).length == range.length else { return text }
            let replaced = NSMutableString(string: raw)
            replaced.replaceCharacters(in: range, with: replacement)
            return FormattedText(entities: text.entities, text: String(replaced))
        }
    }

    private var isEnabledLocked: Bool {
        defaults.object(forKey: Self.settingKey) as? Bool ?? true
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private func loadMappingLocked() -> [String: String] {
        guard let data = defaults.data(forKey: Self.mappingKey),
              let mapping = try? JSONDecoder().decode([String: String].self, from: data)
        else { return [:] }
        return mapping
    }

    private func saveMappingLocked(_ mapping: [String: String]) {
        guard let data = try? JSONEncoder().encode(mapping) else { return }
        defaults.set(data, forKey: Self.mappingKey)
    }

    private func saveMessagesLocked(_ messages: [EpicGiftFakeMessage]) {
        guard let data = try? JSONEncoder().encode(messages) else { return }
        defaults.set(data, forKey: Self.messagesKey)
    }

    private static func makeMessages() -> [EpicGiftFakeMessage] {
        var rng = SystemRandomNumberGenerator()
        let gifts = overlayGiftNames.shuffled(using: &rng)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        let now = Date()
        var ago = Int.random(in: 24...48, using: &rng)
        var messages = [EpicGiftFakeMessage]()
        for index in 0..<3 {
            let date = now.addingTimeInterval(TimeInterval(-ago * 60))
            messages.append(EpicGiftFakeMessage(
                gift: gifts[index % gifts.count],
                number: String(Int.random(in: 1000...9999, using: &rng)),
                time: formatter.string(from: date),
            ))
            ago = max(1, ago - Int.random(in: 5...9, using: &rng))
        }
        return messages
    }

    private static func makeReplacement(gift: String, number: String, used: Set<String>) -> String? {
        let original = "\(gift) #\(number)"
        let candidates = giftCatalog.filter { $0 != gift && $0.utf16.count == gift.utf16.count }
        for _ in 0..<40 {
            let newGift = candidates.isEmpty ? gift : candidates.randomElement()!
            let candidate = "\(newGift) #\(randomNumber(digits: number.count))"
            if candidate != original, !used.contains(candidate) {
                return candidate
            }
        }
        for _ in 0..<40 {
            let candidate = "\(gift) #\(randomNumber(digits: number.count))"
            if candidate != original, !used.contains(candidate) {
                return candidate
            }
        }
        return nil
    }

    /// A random number with as many digits as the original, as WinAyuMorph's memory patch keeps its width.
    private static func randomNumber(digits: Int) -> String {
        guard digits > 0 else { return "" }
        var result = ""
        result.reserveCapacity(digits)
        for index in 0..<digits {
            let low = index == 0 && digits > 1 ? 1 : 0
            result.append(String(Int.random(in: low...9)))
        }
        return result
    }
}

extension CustomChat {
    /// The private chat with @epic_gift_bot, whose name covers a chat whose user isn't loaded yet.
    var isEpicGiftBot: Bool {
        if user?.usernames?.activeUsernames.contains(where: { $0.lowercased() == "epic_gift_bot" }) == true {
            return true
        }
        return chat.title == "Epic Gift"
    }
}
