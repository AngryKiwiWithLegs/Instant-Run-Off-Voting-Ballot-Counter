//
//  Localization.swift
//  Instant Run-Off Ballot Counter
//
//  The app shows Chinese when the device's first preferred language is
//  Chinese, and English otherwise. Each piece of text keeps both versions
//  side by side: tr("中文", "English").
//

import Foundation

enum AppLanguage {
    static var isChinese: Bool = isChinese(Locale.preferredLanguages.first)

    static func isChinese(_ identifier: String?) -> Bool {
        identifier?.lowercased().hasPrefix("zh") ?? false
    }
}

func tr(_ chinese: String, _ english: String) -> String {
    AppLanguage.isChinese ? chinese : english
}

/// Joins names into a readable list: "A, B and C" / "A、B 和 C".
func joinedNames(_ names: [String]) -> String {
    switch names.count {
    case 0: return ""
    case 1: return names[0]
    default:
        let head = names.dropLast()
        return AppLanguage.isChinese
            ? head.joined(separator: "、") + " 和 " + names.last!
            : head.joined(separator: ", ") + " and " + names.last!
    }
}

/// "1 ballot" / "3 ballots" / "3 张选票"
func ballotCountText(_ n: Int) -> String {
    tr("\(n) 张选票", n == 1 ? "1 ballot" : "\(n) ballots")
}

/// "1 vote" / "3 votes" / "3 票"
func voteCountText(_ n: Int) -> String {
    tr("\(n) 票", n == 1 ? "1 vote" : "\(n) votes")
}
