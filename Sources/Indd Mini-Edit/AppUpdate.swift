//
//  AppUpdate.swift
//  Indd Mini-Edit
//
//  「アップデートを確認…」。GitHub の最新リリースとアプリのバージョンを比べ、古ければ
//  リポジトリのページを案内する（手動の確認だけ。自動ダウンロード・起動時の確認はしない）。
//  全アプリ共通の仕様と注意点＝App-共有資料/アップデートを確認_GitHubの最新リリースと照合.md
//

import AppKit

/// 「2.10.0」のようなバージョン番号。数字の区切りごとに比べる
/// （文字列で比べると 2.10.0 が 2.9.0 より古くなる）。
nonisolated struct AppVersion: Comparable {
    let text: String
    private let numbers: [Int]

    /// 数字と「.」だけでできていないものは nil。
    init?(_ text: String) {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { part in
            part.allSatisfy { ("0"..."9").contains($0) } ? Int(part) : nil
        }
        guard numbers.count == parts.count else { return nil }
        self.text = text
        self.numbers = numbers
    }

    private static func compare(_ a: AppVersion, _ b: AppVersion) -> Int {
        for i in 0..<max(a.numbers.count, b.numbers.count) {
            let x = i < a.numbers.count ? a.numbers[i] : 0
            let y = i < b.numbers.count ? b.numbers[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }
    static func < (a: AppVersion, b: AppVersion) -> Bool { compare(a, b) < 0 }
    static func == (a: AppVersion, b: AppVersion) -> Bool { compare(a, b) == 0 }
}

/// GitHub の最新リリース。下書きとプレリリースは含まれない。
nonisolated enum AppUpdate {
    static let repository = "monokano/Indd-Mini-Edit"
    /// README にダウンロードのリンクがあるので、リリースのページではなくメインのページを開く。
    static var pageURL: URL { URL(string: "https://github.com/\(repository)")! }

    static func latestVersion() async throws -> AppVersion {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!,
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try version(fromRelease: data)
    }

    static func version(fromRelease data: Data) throws -> AppVersion {
        struct Release: Decodable { let tag_name: String }
        guard let version = AppVersion(try JSONDecoder().decode(Release.self, from: data).tag_name) else {
            throw URLError(.cannotParseResponse)
        }
        return version
    }
}

/// 確認の実行と、結果のアラート。
@MainActor
enum UpdateChecker {
    /// 確認中にもう一度選ばれても、アラートは1回だけにする。
    private static var isChecking = false

    /// `inputPanel` はアラートを閉じたあとにキーへ戻す入力バー。
    static func check(inputPanel: InputPanelController) {
        guard !isChecking else { return }
        isChecking = true
        Task { [weak inputPanel] in
            let latest = try? await AppUpdate.latestVersion()
            // Task の中で runModal すると、閉じるまでメインキューが止まる。
            // メニューが開いていれば、閉じてから出す。
            RunLoop.main.perform(inModes: [.default]) {
                MainActor.assumeIsolated {
                    show(latest, inputPanel: inputPanel)
                    isChecking = false
                }
            }
        }
    }

    private static func show(_ latest: AppVersion?, inputPanel: InputPanelController?) {
        // ふつうは InDesign が最前面のまま、入力バーだけがキーになっている。アラートを前に出すために
        // 自アプリをアクティブにし、閉じたらその状態へ戻す。
        let previous = NSWorkspace.shared.frontmostApplication
        let wasKey = inputPanel?.panel.isKeyWindow ?? false
        NSApp.activate(ignoringOtherApps: true)

        if runAlert(latest) {
            // ブラウザを隠さないよう、元のアプリへは戻さない。
            NSWorkspace.shared.open(AppUpdate.pageURL)
            return
        }
        if let previous, previous != NSRunningApplication.current { previous.activate(options: []) }
        guard wasKey else { return }
        // 元のアプリがアクティブになってからキーにし直す（AppDelegate.returnFrontmostToPreviousApp と同じ）。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak inputPanel] in
            inputPanel?.focus()
        }
    }

    /// 結果をアラートで出す。「ダウンロードページを開く」が押されたら true。
    private static func runAlert(_ latest: AppVersion?) -> Bool {
        let text = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        guard let latest, let current = AppVersion(text) else {
            _ = AppAlert.run(title: String(localized: "Couldn’t check for updates."),
                             message: String(localized: "Check your internet connection, or try again later."),
                             buttons: [String(localized: "OK")], style: .warning)
            return false
        }
        let installed = String(localized: "You have version \(current.text).")
        guard current < latest else {
            _ = AppAlert.run(title: String(localized: "You have the latest version."),
                             message: installed, buttons: [String(localized: "OK")], style: .info)
            return false
        }
        // Esc は末尾のボタン＝「あとで」。
        return AppAlert.run(title: String(localized: "Version \(latest.text) is available."),
                            message: installed,
                            buttons: [String(localized: "Open Download Page"), String(localized: "Later")],
                            style: .info) == 0
    }
}
