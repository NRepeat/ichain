// ichain — envchain over the iCloud (synchronizable, data protection) keychain.
//
//   ichain --set NS KEY [KEY...]   read each value (no echo on a tty; piped: one KEY, all of stdin)
//   ichain --get NS KEY            print one value to stdout
//   ichain --unset NS KEY [KEY...]
//   ichain --list [NS|FOLDER]      tree of namespaces; a folder's tree with keys; a namespace's keys
//   ichain --mv NS NEW             rename a namespace (e.g. into a folder)
//   ichain NS[,NS2] CMD [ARGS...]  exec CMD with the namespaces' keys in its environment
//
// A "/" in a namespace makes folders: miomio/meta and miomio/google list under miomio/.
//
// Items: generic passwords, service "ichain-<NS>", account <KEY>, synchronizable,
// kSecAttrAccessibleAfterFirstUnlock (readable while the screen is locked, so cron and
// launchd jobs work; WhenUnlocked would also sync, ThisDeviceOnly classes would not).
// Items are pinned to the app's own keychain access group, read from its entitlements.
// Needs the app's application-identifier entitlement, so the binary must run from
// inside ichain.app with its embedded provisioning profile.
import Foundation
import Security

let prefix = "ichain-"

/// The first keychain-access-groups entry this binary was signed with (TEAM.bundle-id).
let accessGroup: String = {
    guard let task = SecTaskCreateFromSelf(nil),
          let groups = SecTaskCopyValueForEntitlement(task, "keychain-access-groups" as CFString, nil) as? [String],
          let first = groups.first, !first.hasSuffix("*")
    else { die("no concrete keychain-access-groups entitlement; run ichain from inside ichain.app") }
    return first
}()

/// Key names become environment variables in the exec'd command and sync to every Mac,
/// so only plain identifiers, and none that steer the loader or command lookup.
func validKey(_ key: String) -> Bool {
    guard key.range(of: "^[A-Za-z_][A-Za-z0-9_]*$", options: .regularExpression) != nil else { return false }
    let u = key.uppercased()
    return !["PATH", "IFS", "SHELL", "HOME", "ENV", "BASH_ENV"].contains(u)
        && !u.hasPrefix("DYLD_") && !u.hasPrefix("LD_")
}

/// Path segments of letters, digits, "._-", joined by "/" (no "," : it separates namespaces).
func validNamespace(_ ns: String) -> Bool {
    ns.range(of: "^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*$", options: .regularExpression) != nil
}

/// Folders end with "/", keys (when given) sit under their namespace.
func printTree(_ all: [(String, String)], under folder: String, withKeys: Bool) {
    let byNs = Dictionary(grouping: all, by: \.0)
    let paths = byNs.keys.map { $0.dropFirst(folder.count).split(separator: "/").map(String.init) }
        .sorted { $0.lexicographicallyPrecedes($1) }
    var prev: [String] = []
    for p in paths {
        var i = 0
        while i < min(prev.count, p.count) - 1 && prev[i] == p[i] { i += 1 }
        for d in i..<(p.count - 1) { print(String(repeating: "  ", count: d) + p[d] + "/") }
        print(String(repeating: "  ", count: p.count - 1) + p.last!)
        if withKeys {
            for (_, key) in byNs[folder + p.joined(separator: "/")]! {
                print(String(repeating: "  ", count: p.count) + key)
            }
        }
        prev = p
    }
}

func die(_ msg: String, _ code: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data("ichain: \(msg)\n".utf8))
    exit(code)
}

func check(_ status: OSStatus, _ what: String) {
    guard status != errSecSuccess else { return }
    let text = SecCopyErrorMessageString(status, nil) as String? ?? "unknown"
    die("\(what): \(text) (\(status))")
}

func base(_ ns: String, _ key: String? = nil) -> [CFString: Any] {
    var q: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecUseDataProtectionKeychain: true,
        kSecAttrSynchronizable: true,
        kSecAttrAccessGroup: accessGroup,
        kSecAttrService: prefix + ns,
    ]
    if let key { q[kSecAttrAccount] = key }
    return q
}

func readValue(_ key: String) -> String {
    if isatty(STDIN_FILENO) != 0 {
        // readpassphrase, not getpass: getpass truncates at 128 bytes on macOS.
        var buf = [CChar](repeating: 0, count: 16384)
        guard let p = readpassphrase("\(key): ", &buf, buf.count, RPP_REQUIRE_TTY) else { die("no input") }
        let s = String(cString: p)
        if s.utf8.count >= buf.count - 1 { die("\(key): value too long for a tty, pipe it instead") }
        return s
    }
    // Piped: the whole of stdin is one value (multi-line JSON survives), minus one trailing newline.
    var s = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
    if s.hasSuffix("\n") { s.removeLast() }
    return s
}

func set(_ ns: String, _ key: String, _ value: String) {
    let data = Data(value.utf8)
    let q = base(ns, key)
    let st = SecItemUpdate(q as CFDictionary, [kSecValueData: data] as CFDictionary)
    if st == errSecItemNotFound {
        var add = q
        add[kSecValueData] = data
        add[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
        add[kSecAttrLabel] = prefix + ns
        check(SecItemAdd(add as CFDictionary, nil), "add \(ns)/\(key)")
    } else {
        check(st, "update \(ns)/\(key)")
    }
}

func get(_ ns: String, _ key: String) -> String? {
    var q = base(ns, key)
    q[kSecReturnData] = true
    var out: CFTypeRef?
    let st = SecItemCopyMatching(q as CFDictionary, &out)
    if st == errSecItemNotFound { return nil }
    check(st, "get \(ns)/\(key)")
    return String(decoding: out as! Data, as: UTF8.self)
}

/// (namespace, key) of every ichain item, optionally limited to one namespace.
func items(_ ns: String?) -> [(String, String)] {
    var q: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecUseDataProtectionKeychain: true,
        kSecAttrSynchronizable: true,
        kSecAttrAccessGroup: accessGroup,
        kSecReturnAttributes: true,
        kSecMatchLimit: kSecMatchLimitAll,
    ]
    if let ns { q[kSecAttrService] = prefix + ns }
    var out: CFTypeRef?
    let st = SecItemCopyMatching(q as CFDictionary, &out)
    if st == errSecItemNotFound { return [] }
    check(st, "list")
    return (out as! [[CFString: Any]]).compactMap { a in
        guard let svc = a[kSecAttrService] as? String, svc.hasPrefix(prefix),
              let acct = a[kSecAttrAccount] as? String else { return nil }
        return (String(svc.dropFirst(prefix.count)), acct)
    }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }
}

var args = Array(CommandLine.arguments.dropFirst())
guard let cmd = args.first else {
    die("usage: ichain --set|--get|--unset|--list|--mv ... | ichain NS[,NS] CMD [ARGS...]", 2)
}
args.removeFirst()

switch cmd {
case "--set":
    guard args.count >= 2 else { die("usage: ichain --set NS KEY [KEY...]", 2) }
    if isatty(STDIN_FILENO) == 0 && args.count > 2 { die("piped --set takes one KEY", 2) }
    guard validNamespace(args[0]) else { die("refusing namespace \(args[0])", 2) }
    for key in args.dropFirst() where !validKey(key) { die("refusing key name \(key)", 2) }
    for key in args.dropFirst() { set(args[0], key, readValue(key)) }
case "--get":
    guard args.count == 2 else { die("usage: ichain --get NS KEY", 2) }
    guard let v = get(args[0], args[1]) else { die("\(args[0])/\(args[1]) not found") }
    print(v)
case "--unset":
    guard args.count >= 2 else { die("usage: ichain --unset NS KEY [KEY...]", 2) }
    for key in args.dropFirst() {
        let st = SecItemDelete(base(args[0], key) as CFDictionary)
        if st != errSecItemNotFound { check(st, "delete \(args[0])/\(key)") }
    }
case "--list":
    guard let arg = args.first else { printTree(items(nil), under: "", withKeys: false); break }
    let keys = items(arg)
    for (_, key) in keys { print(key) }
    let folder = arg.hasSuffix("/") ? arg : arg + "/"
    let inside = items(nil).filter { $0.0.hasPrefix(folder) }
    if keys.isEmpty && inside.isEmpty { die("\(arg): no such namespace or folder") }
    printTree(inside, under: folder, withKeys: true)
case "--mv":
    guard args.count == 2 else { die("usage: ichain --mv NS NEW", 2) }
    let (from, to) = (args[0], args[1])
    guard validNamespace(to) else { die("refusing namespace \(to)", 2) }
    if items(from).isEmpty { die("namespace \(from) is empty or missing") }
    if !items(to).isEmpty { die("namespace \(to) already exists") }
    check(SecItemUpdate(base(from) as CFDictionary,
                        [kSecAttrService: prefix + to, kSecAttrLabel: prefix + to] as CFDictionary), "mv \(from)")
default:
    guard !args.isEmpty else { die("usage: ichain NS[,NS] CMD [ARGS...]", 2) }
    for ns in cmd.split(separator: ",").map(String.init) {
        let keys = items(ns)
        if keys.isEmpty { die("namespace \(ns) is empty or missing") }
        for (_, key) in keys {
            // An item synced from another Mac may not have passed --set's check.
            guard validKey(key) else { die("\(ns) holds a refused key name \(key); --unset it") }
            guard let v = get(ns, key) else { continue }
            if setenv(key, v, 1) != 0 { die("setenv \(key): \(String(cString: strerror(errno)))") }
        }
    }
    let argv = args.map { strdup($0) } + [nil]
    execvp(args[0], argv)
    die("exec \(args[0]): \(String(cString: strerror(errno)))", 127)
}
