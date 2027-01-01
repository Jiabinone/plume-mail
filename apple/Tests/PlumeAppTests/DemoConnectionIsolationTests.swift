import Testing
@testable import PlumeAppCore

struct DemoConnectionIsolationTests {
    @Test(arguments: ["remote", "local"])
    func isolatedDemoDoesNotUseTheSavedConnection(savedMode: String) {
        for home in ["/tmp/plume-a", "/tmp/plume-b/"] {
            let settings = InitialConnectionSettings(
                demo: true, environment: ["PLUME_HOME": home],
                savedSocket: "/saved/plume.sock", savedMode: savedMode, home: "/user"
            )
            #expect(settings.mode == "local")
            #expect(settings.socketPath == (home.hasSuffix("/") ? home : home + "/") + "plume.sock")
        }
    }

    @Test(arguments: [true, false])
    func explicitSocketHasPriority(demo: Bool) {
        let settings = InitialConnectionSettings(
            demo: demo, environment: ["PLUME_HOME": "/demo", "PLUME_SOCKET": "/explicit/plume.sock"],
            savedSocket: "/saved/plume.sock", savedMode: "remote", home: "/user"
        )
        #expect(settings.mode == "local")
        #expect(settings.socketPath == "/explicit/plume.sock")
    }

    @Test func normalStartupPreservesSettingsAndFallbacks() {
        for demo in [true, false] {
            let saved = InitialConnectionSettings(
                demo: demo, environment: demo ? [:] : ["PLUME_HOME": "/custom"],
                savedSocket: "/saved/plume.sock", savedMode: "remote", home: "/user"
            )
            #expect(saved.mode == "remote")
            #expect(saved.socketPath == "/saved/plume.sock")
        }
        let fallback = InitialConnectionSettings(
            demo: false, environment: [:], savedSocket: nil, savedMode: nil, home: "/user"
        )
        #expect(fallback.socketPath == "/user/.plume/plume.sock")
        #expect(fallback.mode == "local")
    }
}
