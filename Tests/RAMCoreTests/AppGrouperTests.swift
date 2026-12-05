import Testing
@testable import RAMCore

private let mib: UInt64 = 1 << 20

private func sample(_ pid: Int32, _ name: String, _ path: String?, _ megabytes: UInt64) -> ProcessSample {
    ProcessSample(pid: pid, name: name, executablePath: path, footprintBytes: megabytes * mib)
}

private let chromeHelpers =
    "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Versions/131.0.6778.86/Helpers"

@Suite("AppGrouper")
struct AppGrouperTests {
    let grouper = AppGrouper()

    @Test func chromeMainAndHelpersCollapseIntoOneBundleGroup() throws {
        let groups = grouper.group([
            sample(100, "Google Chrome",
                   "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", 100),
            sample(200, "Google Chrome Helper (Renderer)",
                   "\(chromeHelpers)/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)", 200),
            sample(201, "Google Chrome Helper (Renderer)",
                   "\(chromeHelpers)/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)", 300),
            sample(202, "Google Chrome Helper (GPU)",
                   "\(chromeHelpers)/Google Chrome Helper (GPU).app/Contents/MacOS/Google Chrome Helper (GPU)", 50),
        ])
        #expect(groups.count == 1)
        let chrome = try #require(groups.first)
        #expect(chrome.id == "/Applications/Google Chrome.app")
        #expect(chrome.displayName == "Google Chrome")
        #expect(chrome.kind == .bundle(path: "/Applications/Google Chrome.app"))
        #expect(chrome.footprintBytes == 650 * mib)
        #expect(chrome.processCount == 4)
    }

    @Test func slackRendererHelperAndDiscordHelperFoldIntoTheirApps() throws {
        let groups = grouper.group([
            sample(202, "Slack Helper (Renderer)",
                   "/Applications/Slack.app/Contents/Frameworks/Slack Helper (Renderer).app/Contents/MacOS/Slack Helper (Renderer)", 520),
            sample(410, "Discord", "/Applications/Discord.app/Contents/MacOS/Discord", 150),
            sample(411, "Discord Helper (Renderer)",
                   "/Applications/Discord.app/Contents/Frameworks/Discord Helper (Renderer).app/Contents/MacOS/Discord Helper (Renderer)", 300),
        ])
        #expect(groups.count == 2)

        let slack = try #require(groups.first(where: { $0.displayName == "Slack" }))
        #expect(slack.id == "/Applications/Slack.app")
        #expect(slack.kind == .bundle(path: "/Applications/Slack.app"))
        #expect(slack.footprintBytes == 520 * mib)
        #expect(slack.processCount == 1)

        let discord = try #require(groups.first(where: { $0.displayName == "Discord" }))
        #expect(discord.id == "/Applications/Discord.app")
        #expect(discord.kind == .bundle(path: "/Applications/Discord.app"))
        #expect(discord.footprintBytes == 450 * mib)
        #expect(discord.processCount == 2)
    }

    @Test func vsCodeMainAndPluginHelperShareOneGroup() throws {
        let groups = grouper.group([
            sample(301, "Electron", "/Applications/Visual Studio Code.app/Contents/MacOS/Electron", 210),
            sample(302, "Code Helper (Plugin)",
                   "/Applications/Visual Studio Code.app/Contents/Frameworks/Code Helper (Plugin).app/Contents/MacOS/Code Helper (Plugin)", 640),
        ])
        #expect(groups.count == 1)
        let code = try #require(groups.first)
        #expect(code.id == "/Applications/Visual Studio Code.app")
        #expect(code.displayName == "Visual Studio Code")
        #expect(code.footprintBytes == 850 * mib)
        #expect(code.processCount == 2)
    }

    @Test func outermostAppBundleWinsOverNestedLoginItem() throws {
        let nested = "/Applications/Outer.app/Contents/Library/LoginItems/Inner.app/Contents/MacOS/Inner"
        let found = try #require(AppGrouper.outermostAppBundle(in: nested))
        #expect(found.path == "/Applications/Outer.app")
        #expect(found.name == "Outer")

        let groups = grouper.group([
            sample(500, "Inner", nested, 40),
            sample(501, "Outer", "/Applications/Outer.app/Contents/MacOS/Outer", 60),
        ])
        #expect(groups.count == 1)
        let outer = try #require(groups.first)
        #expect(outer.id == "/Applications/Outer.app")
        #expect(outer.displayName == "Outer")
        #expect(outer.processCount == 2)
        #expect(outer.footprintBytes == 100 * mib)
    }

    @Test func bundleLookalikesAreNotBundles() throws {
        // No .app component at all.
        #expect(AppGrouper.outermostAppBundle(in: "/usr/bin/node") == nil)
        // The final component is the executable, even when it ends in ".app".
        #expect(AppGrouper.outermostAppBundle(in: "/opt/tools/Foo.app") == nil)
        // ".app" must be a suffix of a directory name, not a substring.
        #expect(AppGrouper.outermostAppBundle(in: "/Applications/Foo.app.backup/Contents/MacOS/Foo") == nil)

        // The lookalike executable therefore groups by its own name, not as a bundle.
        let identity = grouper.identify(sample(600, "Foo.app", "/opt/tools/Foo.app", 10))
        #expect(identity.kind == .process)
        #expect(identity.displayName == "Foo.app")
    }

    @Test func xpcServiceInsideAppFoldsIntoAppAndStandaloneXPCIsItsOwnGroup() throws {
        let groups = grouper.group([
            sample(700, "com.tinyspeck.slackmacgap",
                   "/Applications/Slack.app/Contents/XPCServices/com.tinyspeck.slackmacgap.xpc/Contents/MacOS/com.tinyspeck.slackmacgap", 90),
            sample(701, "com.apple.Foo",
                   "/System/Library/PrivateFrameworks/Foo.framework/XPCServices/com.apple.Foo.xpc/Contents/MacOS/com.apple.Foo", 25),
        ])
        #expect(groups.count == 2)

        let slack = try #require(groups.first(where: { $0.displayName == "Slack" }))
        #expect(slack.kind == .bundle(path: "/Applications/Slack.app"))
        #expect(slack.processCount == 1)

        let foo = try #require(groups.first(where: { $0.displayName == "com.apple.Foo" }))
        #expect(foo.kind == .process)
        #expect(foo.id == "name:com.apple.foo")
        #expect(foo.footprintBytes == 25 * mib)
    }

    @Test func webKitServicesShareOneWebKitGroup() throws {
        let groups = grouper.group([
            sample(800, "com.apple.WebKit.WebContent",
                   "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent", 300),
            sample(801, "com.apple.WebKit.Networking",
                   "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.Networking.xpc/Contents/MacOS/com.apple.WebKit.Networking", 40),
        ])
        #expect(groups.count == 1)
        let webKit = try #require(groups.first)
        #expect(webKit.displayName == "WebKit")
        #expect(webKit.kind == .process)
        #expect(webKit.processCount == 2)
        #expect(webKit.footprintBytes == 340 * mib)
    }

    @Test func cliToolsGroupByExecutableNameWithOrWithoutPath() throws {
        let groups = grouper.group([
            sample(900, "node", "/opt/homebrew/bin/node", 200),
            sample(901, "node", "/opt/homebrew/bin/node", 100),
            // No path readable: the process name is the fallback and still lands in the same group.
            sample(902, "node", nil, 50),
        ])
        #expect(groups.count == 1)
        let node = try #require(groups.first)
        #expect(node.id == "name:node")
        #expect(node.displayName == "node")
        #expect(node.kind == .process)
        #expect(node.processCount == 3)
        #expect(node.footprintBytes == 350 * mib)
    }

    @Test func kernelTaskGetsItsOwnSystemGroup() throws {
        let groups = grouper.group([
            ProcessSample(pid: 0, name: "kernel_task", executablePath: nil, footprintBytes: 2_000 * mib),
        ])
        let kernel = try #require(groups.first)
        #expect(groups.count == 1)
        #expect(kernel.id == "system:kernel_task")
        #expect(kernel.displayName == "kernel_task")
        #expect(kernel.kind == .system)
    }

    @Test func nameOnlyHelperMergesIntoBundleGroupWithSameName() throws {
        let groups = grouper.group([
            sample(1000, "Slack", "/Applications/Slack.app/Contents/MacOS/Slack", 180),
            // The OS would not reveal this helper's path, so only its name identifies it.
            sample(1001, "Slack Helper (Renderer)", nil, 520),
            sample(1002, "Slack Helper (GPU)", nil, 100),
        ])
        #expect(groups.count == 1)
        let slack = try #require(groups.first)
        #expect(slack.id == "/Applications/Slack.app")
        #expect(slack.kind == .bundle(path: "/Applications/Slack.app"))
        #expect(slack.footprintBytes == 800 * mib)
        #expect(slack.processCount == 3)
    }

    @Test func codePluginHelperWithoutBundleUsesVSCodeAlias() throws {
        #expect(grouper.friendlyName(forExecutable: "Code") == "Visual Studio Code")

        let groups = grouper.group([
            sample(1100, "Code Helper (Plugin)", nil, 300),
        ])
        #expect(groups.count == 1)
        let code = try #require(groups.first)
        #expect(code.displayName == "Visual Studio Code")
        #expect(code.kind == .process)
    }

    @Test func emptyNameWithNoPathIsUnknown() throws {
        let groups = grouper.group([
            ProcessSample(pid: 1200, name: "", executablePath: nil, footprintBytes: 5 * mib),
        ])
        #expect(groups.count == 1)
        let unknown = try #require(groups.first)
        #expect(unknown.displayName == "Unknown")
        #expect(unknown.footprintBytes == 5 * mib)
    }

    @Test func outputIsSortedByFootprintThenNameAndIgnoresInputOrder() throws {
        let processes = [
            sample(1300, "Zed", "/Applications/Zed.app/Contents/MacOS/Zed", 500),
            sample(1301, "Beta", "/Applications/Beta.app/Contents/MacOS/Beta", 900),
            sample(1302, "tool", "/usr/local/bin/tool", 500),
            sample(1303, "Alpha", "/Applications/Alpha.app/Contents/MacOS/Alpha", 500),
        ]
        let expected = [
            "/Applications/Beta.app",    // 900 MB, largest first
            "/Applications/Alpha.app",   // 500 MB, ties broken by name: alpha < tool < zed
            "name:tool",
            "/Applications/Zed.app",
        ]
        #expect(grouper.group(processes).map(\.id) == expected)
        #expect(grouper.group(Array(processes.reversed())).map(\.id) == expected)
        let rotated = Array(processes.dropFirst(2)) + Array(processes.prefix(2))
        #expect(grouper.group(rotated).map(\.id) == expected)
    }
}
