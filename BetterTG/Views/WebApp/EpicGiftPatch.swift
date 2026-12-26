// EpicGiftPatch.swift

import Foundation

// MARK: - EpicGiftStatus

/// The rolled VIP Diamond values stored between launches: turnover in GRAM, balance in TON/GRAM and PLAYBONUS.
struct EpicGiftStatus: Codable, Equatable {
    var turnover: Double
    var balance: Double
    var playBonus: Double
}

// MARK: - EpicGiftPatch

/// WinAyuMorph's menu item 5 for the Epic Gift mini app: a document-start script that patches the page's `/vip/me`
/// and `/user/info` JSON answers to VIP Diamond (level 5, next Obsidian at 1 000 000) with a random turnover
/// (250 100...900 000 GRAM), balance (0.05...25) and PLAYBONUS (0.05...3), as WinAyuMorph's `change_epic("diamond")`
/// and its XHR/fetch interceptor do. Values are rolled once and kept until the option is turned off and on again; a
/// page that is already open picks them up the next time it is opened.
@MainActor enum EpicGiftPatch {
    private static let statusKey = "BetterTG.epicGiftDiamond.status"
    private static let turnoverRange = 250_100.0...900_000.0
    private static let balanceRange = 0.05...25.0
    private static let playBonusRange = 0.05...3.0

    static var isEnabled: Bool {
        BetterTGSettings.shared.epicGiftDiamond
    }

    static var currentStatus: EpicGiftStatus? {
        guard let data = UserDefaults.standard.data(forKey: statusKey) else { return nil }
        return try? JSONDecoder().decode(EpicGiftStatus.self, from: data)
    }

    /// Turns the option on with fresh random values or off, as running WinAyuMorph's item 5 again does.
    static func setEnabled(_ enabled: Bool) {
        if enabled, !isEnabled || currentStatus == nil {
            reroll()
        }
        BetterTGSettings.shared.epicGiftDiamond = enabled
    }

    /// Rolls a fresh Diamond status.
    static func reroll() {
        let previous = currentStatus?.turnover
        var turnover = random(turnoverRange, decimals: 1)
        for _ in 0..<3 {
            if let previous, abs(turnover - previous) <= 1.0 {
                turnover = random(turnoverRange, decimals: 1)
            } else {
                break
            }
        }
        let status = EpicGiftStatus(
            turnover: turnover,
            balance: random(balanceRange, decimals: 3),
            playBonus: random(playBonusRange, decimals: 2),
        )
        guard let data = try? JSONEncoder().encode(status) else { return }
        UserDefaults.standard.set(data, forKey: statusKey)
    }

    /// Whether the page belongs to Epic Gift: WinAyuMorph's CDP watcher attaches to any `epicgift` target, and the
    /// bot's username covers a launch whose URL sits on another host.
    static func applies(to url: URL, botUsername: String?) -> Bool {
        if url.host?.lowercased().contains("epicgift") == true {
            return true
        }
        return botUsername?.lowercased() == "epic_gift_bot"
    }

    /// The script for an Epic Gift Web App while the option is on.
    static func userScript(for launch: WebAppLaunch) -> String? {
        guard isEnabled, applies(to: launch.url, botUsername: launch.botUsername) else { return nil }
        if currentStatus == nil {
            reroll()
        }
        guard let status = currentStatus else { return nil }
        return script(for: status)
    }

    /// WinAyuMorph's `EPIC_PATCH_JS` with `change_epic("diamond")`'s values: no extra gifts and no Durov removal.
    static func script(for status: EpicGiftStatus) -> String {
        let turnover = number(status.turnover, decimals: 1)
        let balance = number(status.balance, decimals: 3)
        let playBonus = number(status.playBonus, decimals: 2)
        return #"""
            (() => {
              if (window.__epicMorphPatchInstalled) return;
              window.__epicMorphPatchInstalled = true;

              const HAS_VIP = true;
              const TARGET_LEVEL = 5;
              const TARGET_KEY = 'diamond';
              const NEXT_KEY = 'obsidian';
              const NEXT_THRESHOLD = 1000000.0;
              const TARGET_TURNOVER = \#(turnover);
              const TARGET_BALANCE = \#(balance);
              const TARGET_PLAY_BONUS = \#(playBonus);
              const EXTRA_GIFTS = [];
              const DUROV_REMOVE = 0;

              const isVipMe = (url) => /\/vip\/me(?:\?|$)/.test(url);
              const isGiftUser = (url) => /\/gift\/user(?:-crash)?(?:\?|$)/.test(url);
              const isUserInfo = (url) =>
                !isGiftUser(url) && /\/user(?:\/info)?(?:\?|$)/.test(url);
              const hasGiftPatch = EXTRA_GIFTS.length > 0 || DUROV_REMOVE > 0;
              const needsPatch = (url) =>
                (HAS_VIP && (isVipMe(url) || isUserInfo(url))) ||
                (hasGiftPatch && isGiftUser(url));

              function patchVip(data) {
                if (!data || typeof data !== 'object') return data;
                const levels = Array.isArray(data.levels) ? data.levels : [];
                const found = levels.findIndex((l) => l && l.key === TARGET_KEY);
                const idx = found >= 0 ? found : TARGET_LEVEL;
                if (Number(data.level) > idx) return data;

                const next = (idx + 1 < levels.length)
                  ? levels[idx + 1]
                  : (NEXT_KEY ? { key: NEXT_KEY, thresholdTon: NEXT_THRESHOLD } : null);
                data.enabled = true;
                data.level = idx;
                data.levelKey = TARGET_KEY;
                data.turnoverTon = TARGET_TURNOVER;
                data.nextLevel = next && next.key ? { key: next.key, thresholdTon: next.thresholdTon } : null;

                if (data.playBonus && typeof data.playBonus === 'object') {
                  data.playBonus.claimUnlocked = true;
                  data.playBonus.pendingTon = TARGET_PLAY_BONUS;
                }

                data.levels = levels.map((lv, i) => {
                  if (!lv || typeof lv !== 'object') return lv;
                  if (i <= idx) {
                    const prev = lv.reward && typeof lv.reward === 'object' ? lv.reward : {};
                    return {
                      ...lv,
                      reached: true,
                      reward: {
                        status: 'claimed',
                        rewardType: prev.rewardType || lv.rewardType || null,
                        amountTon: typeof prev.amountTon === 'number' ? prev.amountTon : (Number(lv.rewardAmountTon) || 0),
                        giftId: prev.giftId !== undefined ? prev.giftId : null,
                      },
                    };
                  }
                  return { ...lv, reached: false, reward: null };
                });
                return data;
              }

              function patchUserInfo(data) {
                if (!data || !data.user || typeof data.user !== 'object') return data;
                const current = Number(data.user.vipLevel);
                data.user.vipLevel = Number.isFinite(current) && current > TARGET_LEVEL ? current : TARGET_LEVEL;
                data.user.balance = TARGET_BALANCE;
                return data;
              }

              function patchJson(url, data) {
                try {
                  if (isGiftUser(url)) return data;
                  if (HAS_VIP && isVipMe(url)) return patchVip(data);
                  if (HAS_VIP && isUserInfo(url)) return patchUserInfo(data);
                } catch (e) {
                  console.warn('[epic_morph] patch failed', url, e);
                }
                return data;
              }

              function patchText(url, text) {
                try {
                  return JSON.stringify(patchJson(url, JSON.parse(text)));
                } catch (e) {
                  return text;
                }
              }

              const proto = XMLHttpRequest.prototype;
              const origOpen = proto.open;
              const origSend = proto.send;
              const textDesc = Object.getOwnPropertyDescriptor(proto, 'responseText');
              const respDesc = Object.getOwnPropertyDescriptor(proto, 'response');

              proto.open = function (method, url) {
                try { this.__epicMorphUrl = String(url == null ? '' : url); } catch (e) {}
                return origOpen.apply(this, arguments);
              };

              proto.send = function () {
                const url = this.__epicMorphUrl || '';
                if (needsPatch(url) && textDesc && respDesc && textDesc.get && respDesc.get) {
                  const xhr = this;
                  Object.defineProperty(xhr, 'responseText', {
                    configurable: true,
                    get() {
                      const rt = xhr.responseType || '';
                      if (rt !== '' && rt !== 'text') return textDesc.get.call(xhr);
                      const raw = textDesc.get.call(xhr);
                      try {
                        return xhr.readyState === 4 && xhr.status >= 200 && xhr.status < 300 ? patchText(url, raw) : raw;
                      } catch (e) { return raw; }
                    },
                  });
                  Object.defineProperty(xhr, 'response', {
                    configurable: true,
                    get() {
                      const rt = xhr.responseType || '';
                      const raw = respDesc.get.call(xhr);
                      try {
                        if (xhr.readyState !== 4 || xhr.status < 200 || xhr.status >= 300) return raw;
                        if (rt === 'json' && raw && typeof raw === 'object') return patchJson(url, raw);
                        if (rt === '' || rt === 'text') return typeof raw === 'string' ? patchText(url, raw) : raw;
                      } catch (e) {}
                      return raw;
                    },
                  });
                }
                return origSend.apply(this, arguments);
              };

              const origFetch = window.fetch;
              if (typeof origFetch === 'function') {
                window.fetch = async function (...args) {
                  const res = await origFetch.apply(this, args);
                  try {
                    const input = args[0];
                    const url = typeof input === 'string' ? input : (input && input.url) || '';
                    if (needsPatch(url) && res && res.ok) {
                      const text = await res.clone().text();
                      const patched = patchText(url, text);
                      const headers = new Headers(res.headers);
                      headers.delete('content-length');
                      headers.delete('content-encoding');
                      return new Response(patched, { status: res.status, statusText: res.statusText, headers });
                    }
                  } catch (e) {
                    console.warn('[epic_morph] fetch patch failed:', e);
                  }
                  return res;
                };
              }

              console.log('[epic_morph] patch installed (vip=' + HAS_VIP + ')');
            })();
            """#
    }

    private static func random(_ range: ClosedRange<Double>, decimals: Int) -> Double {
        let factor = pow(10.0, Double(decimals))
        return (Double.random(in: range) * factor).rounded() / factor
    }

    private static func number(_ value: Double, decimals: Int) -> String {
        String(format: "%.\(decimals)f", locale: Locale(identifier: "en_US_POSIX"), arguments: [value])
    }
}
