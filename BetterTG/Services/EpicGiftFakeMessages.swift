// EpicGiftFakeMessages.swift

import Foundation
import TDLibKit

// MARK: - EpicGiftMessageLanguage

/// The language of the fake @epic_gift_bot withdrawal notifications.
enum EpicGiftMessageLanguage: String, CaseIterable {
    case ru
    case en

    var title: String {
        switch self {
        case .ru: "Русский"
        case .en: "English"
        }
    }

    var withdrawn: String {
        switch self {
        case .ru: "успешно выведен."
        case .en: "has been withdrawn."
        }
    }

    var profileNote: String {
        switch self {
        case .ru: "Теперь подарок доступен в твоём профиле. ✨"
        case .en: "Now the gift is available in your profile. ✨"
        }
    }

    var openAppButton: String {
        switch self {
        case .ru: "🚀 Открыть приложение"
        case .en: "🚀 Open App"
        }
    }
}

// MARK: - EpicGiftFakeMessage

/// One synthetic withdrawal in the Epic Gift bot chat, as WinAyuMorph's chat overlay rolls them.
struct EpicGiftFakeMessage: Codable, Equatable {
    var gift: String
    var number: String
    var time: String
}

// MARK: - EpicGiftFakeMessages

/// WinAyuMorph's menu item 7 for the @epic_gift_bot chat: real withdrawal notifications get a random gift from Epic
/// Gift's real collection catalog, and three fake withdrawals are shown under them. The message language is picked
/// in settings; values stay until the option is turned off and on again, which rolls them anew.
final class EpicGiftFakeMessages: @unchecked Sendable {
    static let shared = EpicGiftFakeMessages()

    private static let settingKey = "BetterTG.settings.epicGiftFakeMessages"
    private static let languageKey = "BetterTG.settings.epicGiftFakeMessagesLanguage"
    private static let messagesKey = "BetterTG.epicGiftFakeMessages.messages.v2"
    private static let mappingKey = "BetterTG.epicGiftFakeMessages.withdrawals.v2"
    private static let withdrawalPattern = try! NSRegularExpression(
        pattern: "^🎉 (.+?) #(\\d+) (?:успешно выведен|has been withdrawn)\\.?",
    )
    /// Real Epic Gift collections from WinAyuMorph's `/api/gift/deposit-prices` catalog.
    private static let giftCatalog = [
        "Plush Pepe", "Heart Locket", "Resistance Dog", "Precious Peach", "Scared Cat",
        "Heroic Helmet", "Durov’s Glasses", "Loot Bag", "Westside Sign", "Nail Bracelet",
        "Astral Shard", "Mighty Arm", "Hoarse Horse", "Low Rider", "Perfume Bottle",
        "Ion Gem", "Mini Oscar", "Artisan Brick", "Swiss Watch", "Gem Signet",
        "Magic Potion", "Voodoo Doll", "Kissed Frog", "Sharp Tongue", "Vintage Cigar",
        "Bonded Ring", "Neko Helmet", "Diamond Ring", "Genie Lamp", "Signet Ring",
        "Toy Bear", "Electric Skull", "Eternal Rose", "Rare Bird", "Khabib’s Papakha",
        "Sky Stilettos", "Bling Binky", "Cupid Charm", "UFC Strike", "Trapped Heart",
        "Sleigh Bell", "Love Potion", "Snoop Cigar", "Ionic Dryer", "Valentine Box",
        "Crystal Ball", "Record Player", "Skull Flower", "Flying Broom", "Love Candle",
        "Mad Pumpkin", "Lucky Locket", "Top Hat", "Sakura Flower", "Hanging Star",
        "Berry Box", "Bunny Muffin", "Jelly Bunny", "Joyful Bundle", "Myth Mask",
        "Evil Eye", "Jingle Bells", "Snow Globe", "Fine Pen", "Jolly Chimp",
        "Santa Hat", "Snow Mittens", "Light Sword", "Eternal Candle", "Moon Pendant",
        "Lush Bouquet", "Spy Agaric", "Input Key", "Surge Board", "Holiday Drink",
        "Snoop Dogg", "Bow Tie", "Faith Amulet", "Ginger Cookie", "Liberty Figure",
        "Spring Basket", "Swag Bag", "Witch Hat", "Restless Jar", "Cookie Heart",
        "Winter Wreath", "Pretty Posy", "Party Sparkler", "Hex Pot", "Clover Pin",
        "Mousse Cake", "Desk Calendar", "Timeless Book", "Stellar Rocket", "Star Notepad",
        "Homemade Cake", "Spiced Wine", "Money Pot", "Pet Snake", "Victory Medal",
        "Fresh Socks", "Tama Gadget", "Candy Cane", "Mood Pack", "Happy Brownie",
        "Jack-in-the-Box", "B-Day Candle", "Xmas Stocking", "Hypno Lollipop", "Ice Cream",
        "Whip Cupcake", "Pool Float", "Big Year", "Mirage Lamp", "Vice Cream",
        "Instant Ramen", "Chill Flame", "Easter Egg", "Lol Pop", "Snake Box",
        "Lunar Snake", "Jester Hat",
    ]

    private let lock = NSLock()
    private let defaults = UserDefaults.standard

    private init() {}

    var isEnabled: Bool {
        locked { isEnabledLocked }
    }

    var language: EpicGiftMessageLanguage {
        locked { languageLocked }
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

    /// Changes the notification language and rolls fresh values in it.
    func setLanguage(_ language: EpicGiftMessageLanguage) {
        locked {
            defaults.set(language.rawValue, forKey: Self.languageKey)
            defaults.removeObject(forKey: Self.messagesKey)
            saveMappingLocked([:])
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
    /// the real catalog, and the wording follows the selected language.
    func patchedText(_ text: FormattedText) -> FormattedText {
        let raw = text.text
        guard raw.hasPrefix("🎉 ") else { return text }
        return locked {
            guard isEnabledLocked else { return text }
            let source = raw as NSString
            guard let match = Self.withdrawalPattern.firstMatch(
                in: raw,
                range: NSRange(location: 0, length: source.length),
            ) else { return text }
            let originalGift = source.substring(with: match.range(at: 1))
            let originalNumber = source.substring(with: match.range(at: 2))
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
            let language = languageLocked
            let patched = "🎉 \(replacement) \(language.withdrawn)\n\n\(language.profileNote)"
            return FormattedText(entities: [], text: patched)
        }
    }

    private var isEnabledLocked: Bool {
        defaults.object(forKey: Self.settingKey) as? Bool ?? true
    }

    private var languageLocked: EpicGiftMessageLanguage {
        defaults.string(forKey: Self.languageKey).flatMap(EpicGiftMessageLanguage.init(rawValue:)) ?? .ru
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
        let gifts = giftCatalog.shuffled(using: &rng)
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
        let candidates = giftCatalog.filter { $0 != gift }
        for _ in 0..<40 {
            let newGift = candidates.randomElement() ?? gift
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
