import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeProductivityKit

@Test func aiProviderPresetL10nHasExactEnAndZhHansParity() {
    let enKeys = Set(AiProviderPresetL10n.enTable.keys)
    let zhKeys = Set(AiProviderPresetL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let enVal = AiProviderPresetL10n.string(key, localeCode: "en")
        let zhVal = AiProviderPresetL10n.string(key, localeCode: "zh-Hans")
        #expect(!enVal.isEmpty)
        #expect(!zhVal.isEmpty)
        #expect(enVal.components(separatedBy: "%@").count == zhVal.components(separatedBy: "%@").count)
        #expect(!enVal.contains("`"))
        #expect(!zhVal.contains("`"))
    }
}

@Test func catalogContainsAllSevenExpectedPresetsWithValidDefaults() {
    let presets = AiProviderPresetEngine.presets
    #expect(presets.count == 7)
    #expect(presets.map(\.id) == ["ollama", "lm_studio", "openai", "deepseek", "gemini", "openrouter", "groq"])

    let localIds = Set(presets.filter(\.isLocal).map(\.id))
    #expect(localIds == ["ollama", "lm_studio"])

    for preset in presets {
        #expect(!preset.suggestedModels.isEmpty)
        #expect(!preset.iconName.isEmpty)
        #expect(preset.requiresApiKey == !preset.isLocal)
        #expect(!preset.localizedName(localeCode: "en").isEmpty)
        #expect(!preset.localizedName(localeCode: "zh-Hans").isEmpty)
    }

    let openAi = presets.first { $0.id == "openai" }
    #expect(openAi?.defaultProtocol == .responses)
    let ollama = presets.first { $0.id == "ollama" }
    #expect(ollama?.defaultProtocol == .chatCompletions)
}

@Test func detectsAllSevenPresetUrlsWithNormalization() {
    let cases: [(url: String, expectedId: String)] = [
        ("http://127.0.0.1:11434/v1", "ollama"),
        ("HTTP://127.0.0.1:11434/v1/", "ollama"),
        ("  http://localhost:11434/v1/  ", "ollama"),
        ("http://127.0.0.1:1234/v1", "lm_studio"),
        ("http://LOCALHOST:1234/v1/", "lm_studio"),
        ("https://api.openai.com/v1", "openai"),
        ("HTTPS://API.OPENAI.COM:443/v1///", "openai"),
        ("https://api.deepseek.com/v1", "deepseek"),
        ("https://generativelanguage.googleapis.com/v1beta/openai/", "gemini"),
        ("https://openrouter.ai/api/v1", "openrouter"),
        ("https://api.groq.com/openai/v1/", "groq"),
    ]

    for (url, expectedId) in cases {
        let matched = AiProviderPresetEngine.detectPreset(forBaseUrl: url)
        #expect(matched?.id == expectedId, "Expected \(expectedId) for \(url), got \(matched?.id ?? "nil")")
    }

    #expect(AiProviderPresetEngine.detectPreset(forBaseUrl: "https://custom.llm.example.com/v1") == nil)
    #expect(AiProviderPresetEngine.detectPreset(forBaseUrl: "") == nil)
}

@Test func classifiesEndpointPrivacyAcrossLocalLanCloudInsecureAndInvalid() {
    // Local on-device
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://localhost:11434/v1") == .localOnDevice)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://127.0.0.1:1234/v1") == .localOnDevice)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://127.0.1.1:8080/v1") == .localOnDevice)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://[::1]:11434/v1") == .localOnDevice)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://mac-studio.local:11434/v1") == .localOnDevice)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "https://localhost:8443/v1") == .localOnDevice)

    // Private LAN & Tailscale CGNAT
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://192.168.1.50:11434/v1") == .privateLan)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://10.0.0.12:8000/v1") == .privateLan)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://172.16.4.20:11434/v1") == .privateLan)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://172.31.255.1:11434/v1") == .privateLan)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://100.80.1.2:8080/v1") == .privateLan)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "https://100.127.10.5:8443/v1") == .privateLan)

    // Public boundaries not in RFC 1918 / CGNAT
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://172.32.0.1:8080/v1") == .insecureRemoteHttp)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://100.63.0.1:8080/v1") == .insecureRemoteHttp)

    // Cloud HTTPS vs Insecure Remote HTTP
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "https://api.openai.com/v1") == .cloudHttps)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "http://api.openai.com/v1") == .insecureRemoteHttp)

    // Empty / invalid
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "") == .invalidOrEmpty)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "   ") == .invalidOrEmpty)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "not-a-url") == .invalidOrEmpty)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "ftp://api.openai.com/v1") == .invalidOrEmpty)
    #expect(AiProviderPresetEngine.classifyEndpointPrivacy(baseUrl: "https://") == .invalidOrEmpty)
}

@Test func evaluatesReadinessTreatingLocalAsKeyOptionalAndCloudAsKeyRequired() {
    // Local endpoint ready without API key
    let localReady = AiProviderPresetEngine.evaluateReadiness(
        baseUrl: "http://127.0.0.1:11434/v1",
        model: "qwen2.5:7b",
        hasStoredApiKey: false,
        apiKeyInput: ""
    )
    #expect(localReady.privacyScope == .localOnDevice)
    #expect(localReady.endpointValid)
    #expect(localReady.authSatisfied)
    #expect(localReady.modelConfigured)
    #expect(localReady.isReady)

    // Cloud endpoint NOT ready without stored or input key
    let cloudMissingKey = AiProviderPresetEngine.evaluateReadiness(
        baseUrl: "https://api.openai.com/v1",
        model: "gpt-4.1-mini",
        hasStoredApiKey: false,
        apiKeyInput: "   "
    )
    #expect(cloudMissingKey.privacyScope == .cloudHttps)
    #expect(cloudMissingKey.endpointValid)
    #expect(!cloudMissingKey.authSatisfied)
    #expect(cloudMissingKey.modelConfigured)
    #expect(!cloudMissingKey.isReady)

    // Cloud endpoint ready with stored vault key
    let cloudVaultReady = AiProviderPresetEngine.evaluateReadiness(
        baseUrl: "https://api.deepseek.com/v1",
        model: "deepseek-chat",
        hasStoredApiKey: true,
        apiKeyInput: ""
    )
    #expect(cloudVaultReady.authSatisfied)
    #expect(cloudVaultReady.isReady)

    // Cloud endpoint ready with plaintext input key
    let cloudInputReady = AiProviderPresetEngine.evaluateReadiness(
        baseUrl: "https://api.groq.com/openai/v1",
        model: "llama-3.3-70b-versatile",
        hasStoredApiKey: false,
        apiKeyInput: "gsk_test_123"
    )
    #expect(cloudInputReady.authSatisfied)
    #expect(cloudInputReady.isReady)

    // Missing model makes readiness false
    let missingModel = AiProviderPresetEngine.evaluateReadiness(
        baseUrl: "http://localhost:11434/v1",
        model: "  ",
        hasStoredApiKey: false,
        apiKeyInput: ""
    )
    #expect(!missingModel.modelConfigured)
    #expect(!missingModel.isReady)
}

@Test func applyPresetUpdatesDefaultOrPresetModelAndPreservesCustomModel() {
    let deepseek = AiProviderPresetEngine.presets.first { $0.id == "deepseek" }!
    let ollama = AiProviderPresetEngine.presets.first { $0.id == "ollama" }!

    // Empty model -> fills preset default
    let fromEmpty = AiProviderPresetEngine.applyPreset(ollama, currentModel: "")
    #expect(fromEmpty.baseUrl == "http://127.0.0.1:11434/v1")
    #expect(fromEmpty.apiProtocol == .chatCompletions)
    #expect(fromEmpty.model == "qwen2.5:7b")

    // Previous preset default -> switches to new preset default
    let fromPresetModel = AiProviderPresetEngine.applyPreset(deepseek, currentModel: "qwen2.5:7b")
    #expect(fromPresetModel.baseUrl == "https://api.deepseek.com/v1")
    #expect(fromPresetModel.apiProtocol == .chatCompletions)
    #expect(fromPresetModel.model == "deepseek-chat")

    // Custom user-typed model -> preserved
    let fromCustom = AiProviderPresetEngine.applyPreset(deepseek, currentModel: "my-fine-tuned-model-v2")
    #expect(fromCustom.baseUrl == "https://api.deepseek.com/v1")
    #expect(fromCustom.model == "my-fine-tuned-model-v2")
}

@Test func demoDefaultSeedingActivatesOllamaOnlyWhenDefaultAndDemo() {
    var cfg = AiConfig()
    let seeded = AiProviderPresetEngine.applyDemoPresetIfDefault(
        &cfg,
        isDemo: true,
        hasUnsavedChanges: false
    )
    #expect(seeded)
    #expect(cfg.enabled)
    #expect(cfg.backend == .api)
    #expect(cfg.baseUrl == "http://127.0.0.1:11434/v1")
    #expect(cfg.model == "qwen2.5:7b")

    // Does not seed when not in demo mode
    var prodCfg = AiConfig()
    #expect(!AiProviderPresetEngine.applyDemoPresetIfDefault(&prodCfg, isDemo: false, hasUnsavedChanges: false))
    #expect(!prodCfg.enabled)

    // Does not override if user has unsaved edits
    var editedCfg = AiConfig()
    #expect(!AiProviderPresetEngine.applyDemoPresetIfDefault(&editedCfg, isDemo: true, hasUnsavedChanges: true))
}
