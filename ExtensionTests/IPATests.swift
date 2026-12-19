import Foundation
import Testing
@testable import Extension

/// Ứng dụng IPA: reading packages (metadata, broken and unsafe ones), the library's search, order set by hand and lock on actions,
/// the return to the library after an app opened full screen, the host's profile and the renewal Shortcut. The
/// runtime itself (install, sign, open) needs a device: see tools/runtime/README.md.
@MainActor
struct IPATests {
    // MARK: packages

    @Test func readsAValidPackage() throws {
        let url = try Fixture.ipa(files: Fixture.app(version: "1.2", build: "34", compressPlist: true))
        let package = try IPAPackage.inspect(url, systemVersion: "27.1")
        #expect(package.bundleID == "vn.id.thinhnd.counter")
        #expect(package.name == "Bộ đếm")
        #expect(package.version == "1.2")
        #expect(package.build == "34")
        #expect(package.versionText == "1.2 (34)")
        #expect(package.architectures == ["arm64"])
        #expect(package.entryCount == 2)
    }

    @Test func turnsAwayUnsafeAndBrokenPackages() throws {
        func error(_ files: [Fixture.File], system: String = "27.1") throws -> IPAPackageError? {
            let url = try Fixture.ipa(files: files)
            do {
                _ = try IPAPackage.inspect(url, systemVersion: system)
                return nil
            } catch let error as IPAPackageError {
                return error
            }
        }
        let good = Fixture.app()
        #expect(try error(good + [Fixture.File(name: "Payload/../../evil", data: Data())]) == .unsafePath("Payload/../../evil"))
        #expect(try error(good + [Fixture.File(name: "Payload/C.app/link", data: Data("/etc".utf8), symlink: true)]) == .link("Payload/C.app/link"))
        #expect(try error([Fixture.File(name: "readme.txt", data: Data("hi".utf8))]) == .noApp)
        #expect(try error(Fixture.app(encrypted: true)) == .encryptedApp)
        #expect(try error(Fixture.app(minimumOS: "99.0")) == .needsNewerIOS("99.0"))
        #expect(try error(Fixture.app(executable: Data("not a program".utf8))) == .notMachO)
        #expect(try error([good[0]]) == .noExecutable("Counter"))
        #expect(try error(good + Fixture.app(folder: "Other.app")) == .manyApps)
    }

    @Test func notAZip() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).ipa")
        try Data(repeating: 7, count: 100).write(to: url)
        #expect(throws: IPAPackageError.notZip) { try IPAPackage.inspect(url) }
    }

    @Test func comparesVersions() {
        #expect(IPAPackage.compareVersions("1.10", "1.9") == .orderedDescending)
        #expect(IPAPackage.compareVersions("2.0", "2") == .orderedSame)
        #expect(IPAPackage.compareVersions("1.2.3", "1.2.4") == .orderedAscending)
    }

    // MARK: library

    @Test func searchesWithoutMarksAndKeepsTheOrderSetByHand() {
        let library = IPALibrary()
        let a = IPAInstalledApp(id: "a.app", name: "Đường đi", bundleID: "vn.test.duong", version: "1")
        let b = IPAInstalledApp(id: "b.app", name: "Bản đồ", bundleID: "vn.test.map", version: "1")
        let c = IPAInstalledApp(id: "c.app", name: "Ảnh", bundleID: "vn.test.photo", version: "1")
        library.load(apps: [a, b, c], signStates: ["b.app": .needsSigning])
        library.sort = .name

        library.query = "duong"
        #expect(library.visibleApps.map(\.id) == ["a.app"])
        library.query = "VN.TEST.MAP"
        #expect(library.visibleApps.map(\.id) == ["b.app"])
        library.query = ""

        #expect(library.visibleApps.map(\.id) == ["c.app", "b.app", "a.app"])
        // "Ảnh" dragged to the end: the list follows, sorted by hand from now on
        library.move(from: [0], to: 3)
        #expect(library.sort == .custom)
        #expect(library.visibleApps.map(\.id) == ["b.app", "a.app", "c.app"])

        library.onlyNeedsAction = true
        #expect(library.visibleApps.map(\.id) == ["b.app"])
        #expect(library.status(of: b) == String(localized: "Cần ký lại"))
        library.onlyNeedsAction = false
        for key in [IPALibrary.prefsKey, IPALibrary.orderKey, IPALibrary.sortKey] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    @Test func oneActionAtATime() async {
        let library = IPALibrary()
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        let first = Task { @MainActor in
            await library.exclusive("install") { () async -> Int in
                for await _ in stream { break }
                return 1
            }
        }
        for _ in 0..<100 where library.busy == nil { await Task.yield() }
        #expect(library.busy == "install")
        let second = await library.exclusive("open") { () async -> Int in 2 }
        #expect(second == nil)
        continuation.yield()
        continuation.finish()
        #expect(await first.value == 1)
        #expect(await library.exclusive("open") { () async -> Int in 3 } == 3)
    }

    @Test func returnStateIsUsedOnce() {
        let library = IPALibrary()
        library.query = "map"
        IPAReturnState.save(library: library, scrollTo: "b.app")
        #expect(IPAReturnState.isPending)
        let state = IPAReturnState.take()
        #expect(state?.query == "map")
        #expect(state?.scrollTo == "b.app")
        #expect(IPAReturnState.take() == nil)
    }

    @Test func withoutTheRuntimeNothingChanges() async {
        let runtime = IPARuntime()
        #expect(!runtime.isAvailable)
        #expect(runtime.installedApps().isEmpty)
        let result = await runtime.install(ipa: URL(fileURLWithPath: "/tmp/x.ipa"), bundleID: "x", replacing: nil) { _ in }
        #expect(result.app == nil)
        #expect(result.error == IPARuntime.missing)
        #expect(await runtime.open("x") == IPARuntime.missing)
    }

    // MARK: signing and renewal

    @Test func readsTheProfile() {
        let expires = Date(timeIntervalSince1970: 1_900_000_000)
        let plist: [String: Any] = [
            "Name": "Zeus profile", "ExpirationDate": expires, "CreationDate": Date(timeIntervalSince1970: 1_899_000_000),
            "TeamName": "Team", "TeamIdentifier": ["ABCDE12345"],
            "Entitlements": ["com.apple.security.application-groups": ["group.vn.id.thinhnd.extension"],
                             "keychain-access-groups": ["a", "b"], "get-task-allow": true],
            "DeveloperCertificates": [Fixture.certificate(notAfter: "301231235959Z")],
        ]
        var data = Data([0x30, 0x82, 0x01, 0x00])
        data.append(try! PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0))
        data.append(Data([0xA0, 0x00]))
        let signing = IPAHostSigning.parse(profile: data)
        #expect(signing.hasProfile)
        #expect(signing.expires == expires)
        #expect(signing.teamID == "ABCDE12345")
        #expect(signing.appGroups == ["group.vn.id.thinhnd.extension"])
        #expect(signing.keychainGroupCount == 2)
        let calendar = Calendar(identifier: .gregorian)
        #expect(signing.certificateExpires.map { calendar.dateComponents(in: TimeZone(identifier: "UTC")!, from: $0).year } == 2030)
    }

    @Test func noProfileMeansUnknown() {
        let signing = IPAHostSigning.parse(profile: Data("garbage".utf8))
        #expect(!signing.hasProfile)
        #expect(signing.expires == nil)
    }

    @Test func shortcutLink() throws {
        let renewal = IPARenewal()
        renewal.shortcutName = "Gia hạn Zeus"
        let url = try #require(renewal.shortcutURL())
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(url.scheme == "shortcuts")
        #expect(items.first { $0.name == "name" }?.value == "Gia hạn Zeus")
        #expect(items.first { $0.name == "x-cancel" }?.value == "vtkext://ipa-renew?result=cancel")
        renewal.shortcutName = "   "
        #expect(renewal.shortcutURL() == nil)
    }

    @Test func cancelledShortcutIsReported() async {
        let renewal = IPARenewal()
        IPARenewal.Pending(startedAt: .now, expires: nil, created: nil, answered: false).save()
        await renewal.handleCallback(URL(string: "vtkext://ipa-renew?result=cancel")!)
        #expect(renewal.outcome == .cancelled)
        #expect(IPARenewal.Pending.load() == nil)
    }

    @Test func unchangedProfileIsNotCalledRenewed() async {
        let renewal = IPARenewal()
        IPARenewal.Pending(startedAt: .now, expires: nil, created: nil, answered: false).save()
        await renewal.handleCallback(URL(string: "vtkext://ipa-renew?result=success")!)
        #expect(renewal.outcome == .unconfirmed)
        #expect(IPARenewal.Pending.load() == nil)
    }
}

/// Builds small IPAs (ZIP files) in the temporary folder: an app "Bộ đếm" (vn.id.thinhnd.counter) with an arm64
/// Mach-O header as its executable.
enum Fixture {
    struct File {
        var name: String
        var data: Data
        var symlink = false
        var deflate = false
    }

    static func app(version: String = "1.0", build: String = "1", minimumOS: String = "17.0", encrypted: Bool = false,
                    executable: Data? = nil, folder: String = "C.app", compressPlist: Bool = false) -> [File] {
        let plist: [String: Any] = [
            "CFBundleIdentifier": "vn.id.thinhnd.counter", "CFBundleExecutable": "Counter", "CFBundleDisplayName": "Bộ đếm",
            "CFBundleShortVersionString": version, "CFBundleVersion": build, "MinimumOSVersion": minimumOS,
        ]
        let plistData = try! PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        return [
            File(name: "Payload/\(folder)/Info.plist", data: plistData, deflate: compressPlist),
            File(name: "Payload/\(folder)/Counter", data: executable ?? machO(encrypted: encrypted)),
        ]
    }

    /// A thin arm64 Mach-O header with one LC_ENCRYPTION_INFO_64.
    static func machO(encrypted: Bool) -> Data {
        var d = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        u32(0xFEED_FACF); u32(0x0100_000C); u32(0); u32(2); u32(1); u32(24); u32(0); u32(0)
        u32(0x2C); u32(24); u32(0x4000); u32(0x1000); u32(encrypted ? 1 : 0); u32(0)
        d.append(Data(repeating: 0, count: 64))
        return d
    }

    /// A ZIP of `files` (stored, or raw DEFLATE when asked).
    static func ipa(files: [File]) throws -> URL {
        var body = Data(), directory = Data()
        func u16(_ v: UInt16, _ d: inout Data) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u32(_ v: UInt32, _ d: inout Data) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        for file in files {
            let name = Data(file.name.utf8)
            let stored: Data = try file.deflate ? (file.data as NSData).compressed(using: .zlib) as Data : file.data
            let method: UInt16 = file.deflate ? 8 : 0
            let offset = UInt32(body.count)
            u32(0x0403_4b50, &body); u16(20, &body); u16(0, &body); u16(method, &body); u16(0, &body); u16(0, &body)
            u32(0, &body); u32(UInt32(stored.count), &body); u32(UInt32(file.data.count), &body)
            u16(UInt16(name.count), &body); u16(0, &body)
            body.append(name); body.append(stored)

            u32(0x0201_4b50, &directory); u16(file.symlink ? 0x0314 : 20, &directory); u16(20, &directory)
            u16(0, &directory); u16(method, &directory); u16(0, &directory); u16(0, &directory)
            u32(0, &directory); u32(UInt32(stored.count), &directory); u32(UInt32(file.data.count), &directory)
            u16(UInt16(name.count), &directory); u16(0, &directory); u16(0, &directory); u16(0, &directory); u16(0, &directory)
            u32(file.symlink ? UInt32(0o120777) << 16 : 0, &directory); u32(offset, &directory)
            directory.append(name)
        }
        var end = Data()
        u32(0x0605_4b50, &end); u16(0, &end); u16(0, &end); u16(UInt16(files.count), &end); u16(UInt16(files.count), &end)
        u32(UInt32(directory.count), &end); u32(UInt32(body.count), &end); u16(0, &end)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).ipa")
        try (body + directory + end).write(to: url)
        return url
    }

    /// A DER certificate shell with just a validity (enough for `DER.notAfter`).
    static func certificate(notAfter: String) -> Data {
        func tlv(_ tag: UInt8, _ content: [UInt8]) -> [UInt8] {
            precondition(content.count < 128)
            return [tag, UInt8(content.count)] + content
        }
        let validity = tlv(0x30, tlv(0x17, Array("200101000000Z".utf8)) + tlv(0x17, Array(notAfter.utf8)))
        let tbs = tlv(0x30, tlv(0xA0, tlv(0x02, [2])) + tlv(0x02, [1]) + tlv(0x30, []) + tlv(0x30, []) + validity)
        return Data(tlv(0x30, tbs))
    }
}
