// App Store Connect helper for FloatDraft releases. Text metadata comes from docs/APP_STORE.md and the version and
// build number from project.yml, so App Store Connect always matches the repository.
//
//   swift scripts/asc.swift check          # offline: validates the metadata for the version in project.yml
//   swift scripts/asc.swift status         # App Store versions and recent builds
//   swift scripts/asc.swift preflight      # before uploading: the build number is new and a version can be prepared
//   swift scripts/asc.swift prepare        # waits for the uploaded build to finish processing, creates (or reuses) the
//                                          # App Store version, sets description / keywords / promotional text /
//                                          # release notes / review notes for ja and en, and selects the build
//   swift scripts/asc.swift screenshots    # replaces the Mac screenshots with build/screenshots/{ja,en}/*.png (asks first)
//   swift scripts/asc.swift submit         # submits the prepared version for App Review (asks first)
//
// Everything except `check` talks to App Store Connect with an API key (role: App Manager):
// ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH (default ~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8),
// from the environment or ~/.config/floatdraft/release.env. See docs/RELEASING.md.
import CryptoKit
import Foundation

let bundleID = "jp.efukan.FloatDraft"
let platform = "MAC_OS"
let screenshotDisplayType = "APP_DESKTOP"
let environment = ProcessInfo.processInfo.environment
setvbuf(stdout, nil, _IOLBF, 0) // keep stdout and stderr in order when piped to a log

// MARK: - Output

func info(_ message: String) { print(message) }
func warn(_ message: String) { FileHandle.standardError.write(Data("⚠️  \(message)\n".utf8)) }
func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("✘ \(message)\n".utf8))
    exit(1)
}
func confirm(_ question: String) -> Bool {
    print("\(question) [y/N] ", terminator: "")
    return readLine()?.trimmingCharacters(in: .whitespaces).lowercased() == "y"
}

// MARK: - Repository metadata

struct Localized {
    var ja: String
    var en: String
    func text(for locale: String) -> String? {
        if locale.hasPrefix("ja") { return ja }
        if locale.hasPrefix("en") { return en }
        return nil
    }
}

struct Metadata {
    var version: String
    var build: String
    var description: Localized
    var keywords: Localized
    var promotionalText: Localized
    var whatsNew: Localized
    var reviewNotes: String
}

func readFile(_ path: String) -> String {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { fail("cannot read \(path)") }
    return text
}

/// The single `KEY: value` line in project.yml.
func projectSetting(_ key: String, in yml: String) -> String {
    let values = yml.split(separator: "\n").compactMap { line -> String? in
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("\(key):") else { return nil }
        return trimmed.dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
    }
    guard values.count == 1, let value = values.first, !value.isEmpty else {
        fail("expected exactly one \(key) in project.yml, found \(values.count)")
    }
    return value
}

/// Reads docs/APP_STORE.md. Sections are found by their headings; the texts are the ``` blocks inside them.
struct AppStoreDoc {
    let lines: [String]

    init(_ text: String) { lines = text.components(separatedBy: "\n") }

    /// The lines under the first heading that starts with `heading`, up to the next heading of the same or a higher level.
    func section(_ heading: String) -> ArraySlice<String> {
        let level = heading.prefix(while: { $0 == "#" }).count
        guard let start = lines.firstIndex(where: { $0.hasPrefix(heading) }) else { fail("APP_STORE.md: no \"\(heading)\" section") }
        var end = lines.endIndex
        var inFence = false
        for index in (start + 1)..<lines.endIndex {
            let line = lines[index]
            if line.hasPrefix("```") { inFence.toggle() }
            guard !inFence else { continue }
            let hashes = line.prefix(while: { $0 == "#" }).count
            if hashes > 0, hashes <= level, line.dropFirst(hashes).hasPrefix(" ") {
                end = index
                break
            }
        }
        return lines[(start + 1)..<end]
    }

    static func fences(_ lines: ArraySlice<String>) -> [String] {
        var blocks: [String] = []
        var current: [String]?
        for line in lines {
            if line.hasPrefix("```") {
                if let block = current {
                    blocks.append(block.joined(separator: "\n"))
                    current = nil
                } else {
                    current = []
                }
            } else {
                current?.append(line)
            }
        }
        return blocks
    }

    /// `- ja: `…`` style lines.
    static func inlineValue(_ lang: String, in lines: ArraySlice<String>, section: String) -> String {
        let prefix = "- \(lang): `"
        guard let line = lines.first(where: { $0.hasPrefix(prefix) && $0.hasSuffix("`") }) else {
            fail("APP_STORE.md: no \"- \(lang): `…`\" line in \(section)")
        }
        return String(line.dropFirst(prefix.count).dropLast())
    }

    func metadata(version: String, build: String) -> Metadata {
        func first(_ heading: String) -> String {
            guard let text = Self.fences(section(heading)).first else { fail("APP_STORE.md: no ``` block in \"\(heading)\"") }
            return text
        }
        func inline(_ heading: String) -> Localized {
            let lines = section(heading)
            return Localized(ja: Self.inlineValue("ja", in: lines, section: heading),
                             en: Self.inlineValue("en", in: lines, section: heading))
        }
        let notesHeading = "### リリースノート"
        let notes = section(notesHeading)
        guard let marker = notes.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "\(version):" }) else {
            fail("APP_STORE.md: no release notes for \(version) (a \"\(version):\" line followed by ja and en ``` blocks under \"\(notesHeading)\")")
        }
        let blocks = Self.fences(notes[marker...])
        guard blocks.count >= 2 else { fail("APP_STORE.md: the release notes for \(version) need a ja and an en ``` block") }
        return Metadata(
            version: version,
            build: build,
            description: Localized(ja: first("### 日本語"), en: first("### English")),
            keywords: inline("### キーワード"),
            promotionalText: inline("### プロモーションテキスト"),
            whatsNew: Localized(ja: blocks[0], en: blocks[1]),
            reviewNotes: first("## 5.")
        )
    }
}

func loadMetadata() -> Metadata {
    let yml = readFile("project.yml")
    let version = projectSetting("MARKETING_VERSION", in: yml)
    let build = projectSetting("CURRENT_PROJECT_VERSION", in: yml)
    return AppStoreDoc(readFile("docs/APP_STORE.md")).metadata(version: version, build: build)
}

/// Names of other companies' products must stay out of the metadata (Guideline 2.3 / 5.2.1). Matched as whole words, case-sensitively.
let forbiddenNames = ["Slack", "Teams", "LINE", "ChatGPT", "Claude", "Discord", "WhatsApp", "Messenger", "Gemini", "Copilot"]

/// Returns the problems found; an empty list means the metadata can be sent.
func validate(_ meta: Metadata) -> [String] {
    var problems: [String] = []
    func check(_ name: String, _ text: String, limit: Int) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { problems.append("\(name) is empty") }
        if trimmed.contains("TODO") { problems.append("\(name) still contains TODO") }
        if text.count > limit { problems.append("\(name) is \(text.count) characters (limit \(limit))") }
        for word in forbiddenNames where text.range(of: "\\b\(word)\\b", options: .regularExpression) != nil {
            problems.append("\(name) mentions \"\(word)\" (other companies' names are not allowed)")
        }
    }
    for (lang, pick) in [("ja", \Localized.ja), ("en", \Localized.en)] {
        check("description (\(lang))", meta.description[keyPath: pick], limit: 4000)
        check("keywords (\(lang))", meta.keywords[keyPath: pick], limit: 100)
        check("promotional text (\(lang))", meta.promotionalText[keyPath: pick], limit: 170)
        check("release notes \(meta.version) (\(lang))", meta.whatsNew[keyPath: pick], limit: 4000)
    }
    check("review notes", meta.reviewNotes, limit: 4000)
    if meta.version.range(of: #"^\d+\.\d+(\.\d+)?$"#, options: .regularExpression) == nil {
        problems.append("MARKETING_VERSION \(meta.version) is not like 1.2.0")
    }
    if Int(meta.build) == nil { problems.append("CURRENT_PROJECT_VERSION \(meta.build) is not a whole number") }
    return problems
}

func validatedMetadata() -> Metadata {
    let meta = loadMetadata()
    let problems = validate(meta)
    guard problems.isEmpty else { fail("docs/APP_STORE.md is not ready:\n  - " + problems.joined(separator: "\n  - ")) }
    return meta
}

// MARK: - Credentials

func expandTilde(_ path: String) -> String { (path as NSString).expandingTildeInPath }

/// KEY=VALUE lines from the release config. The environment wins over the file.
func releaseConfig() -> [String: String] {
    var values: [String: String] = [:]
    let path = expandTilde(environment["FLOATDRAFT_RELEASE_ENV"] ?? "~/.config/floatdraft/release.env")
    if let text = try? String(contentsOfFile: path, encoding: .utf8) {
        for raw in text.split(separator: "\n") {
            var line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            if line.hasPrefix("export ") { line = String(line.dropFirst(7)) }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            var value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            if value.count >= 2, let q = value.first, q == "\"" || q == "'", value.last == q {
                value = String(value.dropFirst().dropLast())
            }
            values[key] = value
        }
    }
    for key in ["ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_PATH"] {
        if let value = environment[key], !value.isEmpty { values[key] = value }
    }
    return values
}

struct Credentials {
    var keyID: String
    var issuerID: String
    var key: P256.Signing.PrivateKey

    static func load() -> Credentials {
        let config = releaseConfig()
        guard let keyID = config["ASC_KEY_ID"], !keyID.isEmpty, let issuerID = config["ASC_ISSUER_ID"], !issuerID.isEmpty else {
            fail("set ASC_KEY_ID and ASC_ISSUER_ID in ~/.config/floatdraft/release.env (see docs/RELEASING.md)")
        }
        let path = expandTilde(config["ASC_KEY_PATH"] ?? "~/.appstoreconnect/private_keys/AuthKey_\(keyID).p8")
        guard let pem = try? String(contentsOfFile: path, encoding: .utf8) else { fail("cannot read the API key at \(path)") }
        guard let key = try? P256.Signing.PrivateKey(pemRepresentation: pem) else { fail("\(path) is not an App Store Connect API key (.p8)") }
        return Credentials(keyID: keyID, issuerID: issuerID, key: key)
    }
}

// MARK: - App Store Connect API

typealias JSON = [String: Any]

struct APIError: Error, CustomStringConvertible {
    var method: String
    var path: String
    var status: Int
    var body: JSON
    var description: String {
        let errors = (body["errors"] as? [JSON] ?? []).map { error in
            [error["title"] as? String, error["detail"] as? String].compactMap { $0 }.joined(separator: ": ")
        }
        return "\(method) \(path) → HTTP \(status)" + (errors.isEmpty ? "" : "\n  " + errors.joined(separator: "\n  "))
    }
}

func base64URL(_ data: Data) -> String {
    data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

final class Client {
    let credentials: Credentials
    private var token = ""
    private var tokenDate = Date.distantPast

    init(_ credentials: Credentials) { self.credentials = credentials }

    /// A JWT that lives 20 minutes; a new one is made after 10, so long waits keep working.
    private func bearer() throws -> String {
        if Date().timeIntervalSince(tokenDate) < 600 { return token }
        let now = Int(Date().timeIntervalSince1970)
        let header = try JSONSerialization.data(withJSONObject: ["alg": "ES256", "kid": credentials.keyID, "typ": "JWT"])
        let payload = try JSONSerialization.data(withJSONObject: [
            "iss": credentials.issuerID, "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1",
        ] as JSON)
        let input = base64URL(header) + "." + base64URL(payload)
        let signature = try credentials.key.signature(for: Data(input.utf8)).rawRepresentation
        token = input + "." + base64URL(signature)
        tokenDate = Date()
        return token
    }

    @discardableResult
    func call(_ method: String, _ path: String, query: [(String, String)] = [], body: JSON? = nil) async throws -> JSON {
        var components = URLComponents(string: "https://api.appstoreconnect.apple.com" + path)!
        if !query.isEmpty { components.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) } }
        var attempt = 0
        while true {
            attempt += 1
            var request = URLRequest(url: components.url!)
            request.httpMethod = method
            request.setValue("Bearer \(try bearer())", forHTTPHeaderField: "Authorization")
            if let body {
                request.httpBody = try JSONSerialization.data(withJSONObject: body)
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await URLSession.shared.data(for: request)
            } catch where attempt < 4 {
                warn("\(method) \(path): \(error.localizedDescription) — retrying")
                try await Task.sleep(nanoseconds: UInt64(attempt) * 5_000_000_000)
                continue
            }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let json = data.isEmpty ? [:] : ((try? JSONSerialization.jsonObject(with: data)) as? JSON ?? [:])
            if (status == 429 || status >= 500) && attempt < 4 {
                warn("\(method) \(path) → HTTP \(status) — retrying")
                try await Task.sleep(nanoseconds: UInt64(attempt) * 10_000_000_000)
                continue
            }
            guard (200..<300).contains(status) else { throw APIError(method: method, path: path, status: status, body: json) }
            return json
        }
    }
}

func items(_ json: JSON) -> [JSON] { json["data"] as? [JSON] ?? [] }
func object(_ json: JSON) -> JSON? { json["data"] as? JSON }
func attributes(_ item: JSON) -> JSON { item["attributes"] as? JSON ?? [:] }
func identifier(_ item: JSON) -> String { item["id"] as? String ?? "" }
func ref(_ type: String, _ id: String) -> JSON { ["data": ["type": type, "id": id]] }

/// App Store version states in which the metadata and the build can still be changed.
let editableStates: Set<String> = ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"]

func state(of version: JSON) -> String {
    let attrs = attributes(version)
    return attrs["appVersionState"] as? String ?? attrs["appStoreState"] as? String ?? "?"
}

struct Session {
    let client: Client
    let appID: String

    static func open() async throws -> Session {
        let client = Client(Credentials.load())
        let apps = items(try await client.call("GET", "/v1/apps", query: [("filter[bundleId]", bundleID)]))
        guard let app = apps.first else { fail("no app with bundle ID \(bundleID) on App Store Connect (is the key for the right team?)") }
        return Session(client: client, appID: identifier(app))
    }

    var webURL: String { "https://appstoreconnect.apple.com/apps/\(appID)" }

    func versions() async throws -> [JSON] {
        items(try await client.call("GET", "/v1/apps/\(appID)/appStoreVersions",
                                    query: [("filter[platform]", platform), ("limit", "20")]))
    }

    func build(_ meta: Metadata) async throws -> JSON? {
        items(try await client.call("GET", "/v1/builds", query: [
            ("filter[app]", appID), ("filter[version]", meta.build),
            ("filter[preReleaseVersion.version]", meta.version), ("filter[preReleaseVersion.platform]", platform),
            ("limit", "1"),
        ])).first
    }

    /// Builds with this build number under any version (App Store Connect refuses a second upload of the same number).
    func builds(number: String) async throws -> [JSON] {
        items(try await client.call("GET", "/v1/builds", query: [
            ("filter[app]", appID), ("filter[version]", number), ("filter[preReleaseVersion.platform]", platform),
        ]))
    }

    /// The editable App Store version for `meta.version`, or nil when there is none yet.
    func editableVersion(_ meta: Metadata, in versions: [JSON]) -> JSON? {
        guard let match = versions.first(where: { attributes($0)["versionString"] as? String == meta.version }) else { return nil }
        let current = state(of: match)
        guard editableStates.contains(current) else { fail("version \(meta.version) is \(current) on App Store Connect and can no longer be changed") }
        return match
    }

    func localizations(of versionID: String) async throws -> [JSON] {
        items(try await client.call("GET", "/v1/appStoreVersions/\(versionID)/appStoreVersionLocalizations"))
    }
}

// MARK: - Commands

func commandCheck() {
    let meta = loadMetadata()
    info("FloatDraft \(meta.version) (\(meta.build))")
    for (lang, pick) in [("ja", \Localized.ja), ("en", \Localized.en)] {
        info("  \(lang): description \(meta.description[keyPath: pick].count), keywords \(meta.keywords[keyPath: pick].count), "
            + "promotional text \(meta.promotionalText[keyPath: pick].count), release notes \(meta.whatsNew[keyPath: pick].count) characters")
    }
    info("  review notes \(meta.reviewNotes.count) characters")
    let problems = validate(meta)
    guard problems.isEmpty else { fail("docs/APP_STORE.md is not ready:\n  - " + problems.joined(separator: "\n  - ")) }
    info("\nRelease notes (ja):\n\(meta.whatsNew.ja)\n\nRelease notes (en):\n\(meta.whatsNew.en)\n")
    info("✔ metadata for \(meta.version) is ready")
}

func commandStatus() async throws {
    let session = try await Session.open()
    info("FloatDraft on App Store Connect: \(session.webURL)\n\nApp Store versions:")
    for version in try await session.versions() {
        let attrs = attributes(version)
        info("  \(attrs["versionString"] as? String ?? "?")  \(state(of: version))  release: \(attrs["releaseType"] as? String ?? "?")")
    }
    let response = try await session.client.call("GET", "/v1/builds", query: [
        ("filter[app]", session.appID), ("filter[preReleaseVersion.platform]", platform),
        ("sort", "-uploadedDate"), ("limit", "8"), ("include", "preReleaseVersion"),
    ])
    var versionNames: [String: String] = [:]
    for included in response["included"] as? [JSON] ?? [] {
        versionNames[identifier(included)] = attributes(included)["version"] as? String
    }
    info("\nRecent builds:")
    for build in items(response) {
        let attrs = attributes(build)
        let relationships = build["relationships"] as? JSON
        let prerelease = ((relationships?["preReleaseVersion"] as? JSON)?["data"] as? JSON).map(identifier)
        let name = prerelease.flatMap { versionNames[$0] } ?? "?"
        info("  \(name) (\(attrs["version"] as? String ?? "?"))  \(attrs["processingState"] as? String ?? "?")  uploaded \(attrs["uploadedDate"] as? String ?? "?")")
    }
}

func commandPreflight() async throws {
    let meta = validatedMetadata()
    let session = try await Session.open()
    let existing = try await session.builds(number: meta.build)
    guard existing.isEmpty else {
        fail("build \(meta.build) is already on App Store Connect. Raise it with scripts/bump-version.sh --build, "
            + "or, if this is the upload you meant, continue with scripts/release.sh --after-upload")
    }
    let versions = try await session.versions()
    if session.editableVersion(meta, in: versions) == nil {
        let busy = versions.filter { ["WAITING_FOR_REVIEW", "IN_REVIEW", "PENDING_DEVELOPER_RELEASE", "READY_FOR_REVIEW"].contains(state(of: $0)) }
        if let blocking = busy.first {
            fail("version \(attributes(blocking)["versionString"] as? String ?? "?") is \(state(of: blocking)); "
                + "a new version can be added only after it is released or removed from review")
        }
    }
    info("✔ App Store Connect is ready for \(meta.version) (\(meta.build))")
}

func waitForBuild(_ session: Session, _ meta: Metadata) async throws -> String {
    let minutes = Int(environment["ASC_WAIT_MINUTES"] ?? "") ?? 90
    let deadline = Date().addingTimeInterval(TimeInterval(minutes * 60))
    var lastState = ""
    while true {
        if let build = try await session.build(meta) {
            let current = attributes(build)["processingState"] as? String ?? "?"
            switch current {
            case "VALID":
                info("✔ build \(meta.version) (\(meta.build)) is processed")
                return identifier(build)
            case "FAILED", "INVALID":
                fail("build \(meta.version) (\(meta.build)) is \(current). Check the email from App Store Connect, fix it and upload a new build number")
            default:
                if current != lastState { info("  build \(meta.version) (\(meta.build)): \(current) — waiting (usually 5–30 minutes)") }
                lastState = current
            }
        } else if lastState != "missing" {
            info("  build \(meta.version) (\(meta.build)) is not on App Store Connect yet — waiting (it shows up a few minutes after the upload)")
            lastState = "missing"
        }
        guard Date() < deadline else { fail("gave up after \(minutes) minutes. Run `swift scripts/asc.swift prepare` again later") }
        try await Task.sleep(nanoseconds: 30_000_000_000)
    }
}

func commandPrepare() async throws {
    let meta = validatedMetadata()
    let session = try await Session.open()
    let client = session.client
    let buildID = try await waitForBuild(session, meta)

    // The App Store version: reuse an editable one for this version, rename a fresh draft, or create it.
    let versions = try await session.versions()
    let versionID: String
    if let existing = session.editableVersion(meta, in: versions) {
        versionID = identifier(existing)
        info("✔ using App Store version \(meta.version) (\(state(of: existing)))")
    } else if let draft = versions.first(where: { state(of: $0) == "PREPARE_FOR_SUBMISSION" }) {
        versionID = identifier(draft)
        let old = attributes(draft)["versionString"] as? String ?? "?"
        try await client.call("PATCH", "/v1/appStoreVersions/\(versionID)", body: [
            "data": ["type": "appStoreVersions", "id": versionID, "attributes": ["versionString": meta.version]],
        ])
        info("✔ renamed the unsubmitted App Store version \(old) to \(meta.version)")
    } else {
        let created = try await client.call("POST", "/v1/appStoreVersions", body: [
            "data": [
                "type": "appStoreVersions",
                "attributes": ["platform": platform, "versionString": meta.version],
                "relationships": ["app": ref("apps", session.appID)],
            ] as JSON,
        ])
        guard let version = object(created) else { fail("App Store Connect did not return the new version") }
        versionID = identifier(version)
        info("✔ created App Store version \(meta.version)")
    }

    // Texts for each language. Languages other than ja and en are left alone.
    var updated: [String] = []
    for localization in try await session.localizations(of: versionID) {
        let locale = attributes(localization)["locale"] as? String ?? "?"
        guard let description = meta.description.text(for: locale), let keywords = meta.keywords.text(for: locale),
              let promotionalText = meta.promotionalText.text(for: locale), let whatsNew = meta.whatsNew.text(for: locale)
        else {
            warn("left the \(locale) texts as they are (APP_STORE.md has ja and en only)")
            continue
        }
        let id = identifier(localization)
        try await client.call("PATCH", "/v1/appStoreVersionLocalizations/\(id)", body: [
            "data": [
                "type": "appStoreVersionLocalizations", "id": id,
                "attributes": ["description": description, "keywords": keywords,
                               "promotionalText": promotionalText, "whatsNew": whatsNew],
            ] as JSON,
        ])
        updated.append(locale)
    }
    if !updated.contains(where: { $0.hasPrefix("ja") }) || !updated.contains(where: { $0.hasPrefix("en") }) {
        warn("expected ja and en localizations, updated: \(updated.joined(separator: ", "))")
    }
    info("✔ description, keywords, promotional text and release notes: \(updated.joined(separator: ", "))")

    // Review notes. A new version normally carries over the contact details from the previous one.
    var reviewDetail: JSON?
    do {
        reviewDetail = object(try await client.call("GET", "/v1/appStoreVersions/\(versionID)/appStoreReviewDetail"))
    } catch let error as APIError where error.status == 404 {
        reviewDetail = nil
    }
    if let detail = reviewDetail {
        let id = identifier(detail)
        try await client.call("PATCH", "/v1/appStoreReviewDetails/\(id)", body: [
            "data": ["type": "appStoreReviewDetails", "id": id, "attributes": ["notes": meta.reviewNotes]] as JSON,
        ])
        info("✔ review notes")
    } else {
        warn("this version has no App Review information yet. Enter the contact details and paste the notes "
            + "from docs/APP_STORE.md §5 in App Store Connect")
    }

    try await client.call("PATCH", "/v1/appStoreVersions/\(versionID)/relationships/build", body: ref("builds", buildID))
    info("✔ selected build \(meta.build)")

    let current = object(try await client.call("GET", "/v1/appStoreVersions/\(versionID)")) ?? [:]
    let releaseType = attributes(current)["releaseType"] as? String ?? "?"
    info("""

    \(meta.version) (\(meta.build)) is ready to submit. Release after approval: \(releaseType) (MANUAL = you press Release yourself).
    Check it in App Store Connect: \(session.webURL)
      Screenshots: swift scripts/asc.swift screenshots   (only if the look changed)
      Submit:      swift scripts/asc.swift submit
    """)
}

func commandScreenshots() async throws {
    let meta = validatedMetadata()
    let session = try await Session.open()
    let client = session.client
    guard let version = session.editableVersion(meta, in: try await session.versions()) else {
        fail("no App Store version \(meta.version) yet. Run `swift scripts/asc.swift prepare` first")
    }
    let fm = FileManager.default
    var plan: [(localizationID: String, locale: String, files: [URL])] = []
    for localization in try await session.localizations(of: identifier(version)) {
        let locale = attributes(localization)["locale"] as? String ?? "?"
        let folder = locale.hasPrefix("ja") ? "ja" : locale.hasPrefix("en") ? "en" : nil
        guard let folder else { warn("left the \(locale) screenshots as they are"); continue }
        let dir = URL(fileURLWithPath: "build/screenshots/\(folder)")
        let files = ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "png" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !files.isEmpty else { fail("no PNGs in \(dir.path). Make them with `swift scripts/make-screenshots.swift`") }
        plan.append((identifier(localization), locale, files))
    }
    for entry in plan {
        info("  \(entry.locale): " + entry.files.map(\.lastPathComponent).joined(separator: ", "))
    }
    guard confirm("Replace the Mac screenshots of \(meta.version) with these files?") else { fail("cancelled") }

    for entry in plan {
        let sets = items(try await client.call("GET", "/v1/appStoreVersionLocalizations/\(entry.localizationID)/appScreenshotSets"))
        let setID: String
        if let existing = sets.first(where: { attributes($0)["screenshotDisplayType"] as? String == screenshotDisplayType }) {
            setID = identifier(existing)
            for old in items(try await client.call("GET", "/v1/appScreenshotSets/\(setID)/appScreenshots")) {
                try await client.call("DELETE", "/v1/appScreenshots/\(identifier(old))")
            }
        } else {
            let created = try await client.call("POST", "/v1/appScreenshotSets", body: [
                "data": [
                    "type": "appScreenshotSets", "attributes": ["screenshotDisplayType": screenshotDisplayType],
                    "relationships": ["appStoreVersionLocalization": ref("appStoreVersionLocalizations", entry.localizationID)],
                ] as JSON,
            ])
            guard let set = object(created) else { fail("App Store Connect did not return the screenshot set") }
            setID = identifier(set)
        }
        for file in entry.files {
            let data = try Data(contentsOf: file)
            let reserved = try await client.call("POST", "/v1/appScreenshots", body: [
                "data": [
                    "type": "appScreenshots", "attributes": ["fileName": file.lastPathComponent, "fileSize": data.count],
                    "relationships": ["appScreenshotSet": ref("appScreenshotSets", setID)],
                ] as JSON,
            ])
            guard let screenshot = object(reserved) else { fail("App Store Connect did not reserve \(file.lastPathComponent)") }
            for operation in attributes(screenshot)["uploadOperations"] as? [JSON] ?? [] {
                guard let urlString = operation["url"] as? String, let url = URL(string: urlString),
                      let offset = operation["offset"] as? Int, let length = operation["length"] as? Int else {
                    fail("unexpected upload operation for \(file.lastPathComponent)")
                }
                var request = URLRequest(url: url)
                request.httpMethod = operation["method"] as? String ?? "PUT"
                for header in operation["requestHeaders"] as? [JSON] ?? [] {
                    if let name = header["name"] as? String, let value = header["value"] as? String {
                        request.setValue(value, forHTTPHeaderField: name)
                    }
                }
                let (_, response) = try await URLSession.shared.upload(for: request, from: data.subdata(in: offset..<(offset + length)))
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard (200..<300).contains(status) else { fail("uploading \(file.lastPathComponent) failed (HTTP \(status))") }
            }
            let checksum = Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let id = identifier(screenshot)
            try await client.call("PATCH", "/v1/appScreenshots/\(id)", body: [
                "data": ["type": "appScreenshots", "id": id, "attributes": ["uploaded": true, "sourceFileChecksum": checksum]] as JSON,
            ])
        }
        info("✔ \(entry.locale): \(entry.files.count) screenshots")
    }
    info("App Store Connect checks the images for a few minutes; see \(session.webURL)")
}

func commandSubmit() async throws {
    let meta = validatedMetadata()
    let session = try await Session.open()
    let client = session.client
    guard let version = session.editableVersion(meta, in: try await session.versions()) else {
        fail("no App Store version \(meta.version) yet. Run `swift scripts/asc.swift prepare` first")
    }
    let versionID = identifier(version)
    let build = object(try await client.call("GET", "/v1/appStoreVersions/\(versionID)/build"))
    guard let build, attributes(build)["version"] as? String == meta.build else {
        fail("build \(meta.build) is not selected for \(meta.version). Run `swift scripts/asc.swift prepare` first")
    }
    info("FloatDraft \(meta.version) (\(meta.build)) — \(state(of: version))\nRelease notes (ja):\n\(meta.whatsNew.ja)\n")
    guard confirm("Submit FloatDraft \(meta.version) (\(meta.build)) for App Review?") else { fail("cancelled") }

    let open = items(try await client.call("GET", "/v1/reviewSubmissions", query: [
        ("filter[app]", session.appID), ("filter[platform]", platform), ("filter[state]", "READY_FOR_REVIEW"),
    ]))
    let submissionID: String
    if let existing = open.first {
        submissionID = identifier(existing)
    } else {
        let created = try await client.call("POST", "/v1/reviewSubmissions", body: [
            "data": [
                "type": "reviewSubmissions", "attributes": ["platform": platform],
                "relationships": ["app": ref("apps", session.appID)],
            ] as JSON,
        ])
        guard let submission = object(created) else { fail("App Store Connect did not return the review submission") }
        submissionID = identifier(submission)
    }
    do {
        try await client.call("POST", "/v1/reviewSubmissionItems", body: [
            "data": [
                "type": "reviewSubmissionItems",
                "relationships": ["reviewSubmission": ref("reviewSubmissions", submissionID),
                                  "appStoreVersion": ref("appStoreVersions", versionID)],
            ] as JSON,
        ])
    } catch let error as APIError where error.status == 409 {
        warn("the version is probably already in this submission:\n\(error)")
    }
    let submitted = try await client.call("PATCH", "/v1/reviewSubmissions/\(submissionID)", body: [
        "data": ["type": "reviewSubmissions", "id": submissionID, "attributes": ["submitted": true]] as JSON,
    ])
    let newState = object(submitted).map { attributes($0)["state"] as? String ?? "?" } ?? "?"
    info("✔ submitted for review (\(newState)). App Store Connect emails you when the review status changes: \(session.webURL)")
}

// MARK: - Main

let usage = "usage: swift scripts/asc.swift check | status | preflight | prepare | screenshots | submit"
let command = CommandLine.arguments.dropFirst().first ?? ""
do {
    switch command {
    case "check": commandCheck()
    case "status": try await commandStatus()
    case "preflight": try await commandPreflight()
    case "prepare": try await commandPrepare()
    case "screenshots": try await commandScreenshots()
    case "submit": try await commandSubmit()
    default: fail(usage)
    }
} catch {
    fail("\(error)")
}
