import PlumeProductivityKit
import Testing

@Suite
struct AiProviderPrivacyPresentationTests {
    @Test(arguments: [
        ("http://localhost:11434/v1", "localhost:11434"),
        ("http://127.12.34.56/v1", "127.12.34.56"),
        ("http://[::1]:11434/v1", "[::1]:11434"),
        ("http://[0:0:0:0:0:0:0:1]/v1", "0:0:0:0:0:0:0:1"),
    ])
    func loopbackShowsThisMac(url: String, host: String) {
        let readiness = readiness(for: url)
        let english = AiProviderPrivacyPresentation(readiness: readiness, localeCode: "en")
        let chinese = AiProviderPrivacyPresentation(readiness: readiness, localeCode: "zh-Hans")

        #expect(english.title == "Loopback Address")
        #expect(chinese.title == "本机回环地址")
        #expect(english.subtitle == "Requests target \(host).")
        #expect(chinese.subtitle == "请求目标为 \(host)。")
    }

    @Test
    func dotLocalShowsNetworkHostAndKeepsKeylessReadiness() {
        let readiness = readiness(for: "http://fixture:secret@LAB.LOCAL.:11434/private?token=mock")
        let english = AiProviderPrivacyPresentation(readiness: readiness, localeCode: "en")
        let chinese = AiProviderPrivacyPresentation(readiness: readiness, localeCode: "zh-Hans")

        #expect(english.title == "Local Network Address")
        #expect(chinese.title == "局域网地址")
        #expect(english.subtitle == "Requests target lab.local:11434.")
        #expect(chinese.subtitle == "请求目标为 lab.local:11434。")
        #expect(readiness.privacyScope == .localOnDevice)
        #expect(readiness.authSatisfied)
        #expect(readiness.isReady)
    }

    @Test(arguments: [
        ("http://192.168.1.9:8000/v1", "Private Network Address", "Requests target 192.168.1.9:8000.",
         "私有网络地址", "请求目标为 192.168.1.9:8000。"),
        ("https://api.example.test/v1", "HTTPS Service Address", "Requests target api.example.test.",
         "HTTPS 服务地址", "请求目标为 api.example.test。"),
        ("https://lab.local.example.test/v1", "HTTPS Service Address", "Requests target lab.local.example.test.",
         "HTTPS 服务地址", "请求目标为 lab.local.example.test。"),
        ("http://api.example.test/v1", "Unencrypted HTTP", "api.example.test uses HTTP. Keys and email content may be exposed.",
         "未加密的 HTTP", "api.example.test 使用 HTTP，密钥和邮件内容可能泄露。"),
        ("  ", "Service Address Needed", "Enter a valid HTTP or HTTPS service address.",
         "需要服务地址", "请输入有效的 HTTP 或 HTTPS 服务地址。"),
    ])
    func configuredTargetCaptions(
        url: String, englishTitle: String, englishSubtitle: String,
        chineseTitle: String, chineseSubtitle: String
    ) {
        let readiness = readiness(for: url)
        let english = AiProviderPrivacyPresentation(readiness: readiness, localeCode: "en")
        let chinese = AiProviderPrivacyPresentation(readiness: readiness, localeCode: "zh-Hans")

        #expect(english.title == englishTitle)
        #expect(english.subtitle == englishSubtitle)
        #expect(chinese.title == chineseTitle)
        #expect(chinese.subtitle == chineseSubtitle)
    }

    private func readiness(for url: String) -> AiConfigReadiness {
        AiProviderPresetEngine.evaluateReadiness(
            baseUrl: url, model: "fixture-model", hasStoredApiKey: false, apiKeyInput: ""
        )
    }
}
