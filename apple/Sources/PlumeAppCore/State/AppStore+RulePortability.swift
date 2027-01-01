import Foundation
import PlumeModels
import PlumeTriageKit

@MainActor
package extension AppStore {
    /// Returns true if a rule with matching structural signature or exact localized template title already exists.
    func isRuleTemplateInstalled(_ template: MailRuleTemplate) -> Bool {
        let templateSignature = MailRuleSignature(template: template)
        let enTitle = RuleTemplatesAndPortabilityL10n.string(template.titleKey, localeCode: "en")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let zhTitle = RuleTemplatesAndPortabilityL10n.string(template.titleKey, localeCode: "zh-Hans")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        return mailRules.contains { existing in
            if MailRuleSignature(rule: existing) == templateSignature {
                return true
            }
            let normalizedName = existing.name
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            return !normalizedName.isEmpty && (normalizedName == enTitle || normalizedName == zhTitle)
        }
    }

    /// Installs a curated rule template directly via `saveMailRule` unless already present.
    func installRuleTemplate(_ template: MailRuleTemplate) async {
        let locale = effectiveLocaleCode
        let title = RuleTemplatesAndPortabilityL10n.string(template.titleKey, localeCode: locale)

        guard !isRuleTemplateInstalled(template) else {
            ruleErrorMessage = nil
            ruleStatusMessage = RuleTemplatesAndPortabilityL10n.formatted(
                "rules.gallery.template_already_added",
                localeCode: locale,
                title
            )
            return
        }

        let nextPriority = Int32((mailRules.map(\.priority).max() ?? 0) + 10)
        let rule = template.materializeRule(localeCode: locale, priority: nextPriority)
        let ok = await saveMailRule(rule)
        if ok {
            ruleErrorMessage = nil
            ruleStatusMessage = RuleTemplatesAndPortabilityL10n.formatted(
                "rules.gallery.template_added_status",
                localeCode: locale,
                rule.name
            )
        }
    }

    /// Opens the visual rule editor pre-populated with a curated template draft.
    func openRuleTemplateInEditor(_ template: MailRuleTemplate) {
        let nextPriority = Int32((mailRules.map(\.priority).max() ?? 0) + 10)
        let draft = template.materializeRule(localeCode: effectiveLocaleCode, priority: nextPriority)
        openNewRuleEditor(template: draft)
    }

    /// Serializes current mail rules into a versioned, sanitized JSON bundle.
    func exportMailRulesBundleData() throws -> Data {
        try MailRulePortabilityCodec.encodeBundle(rules: mailRules)
    }

    /// Parses and deduplicates an external JSON rules bundle against current rules.
    func previewImportMailRules(from data: Data) throws -> MailRuleImportPreview {
        try MailRulePortabilityCodec.previewImport(from: data, existingRules: mailRules)
    }

    /// Persists validated rules from an import preview sequentially and updates status feedback.
    @discardableResult
    func commitImportedMailRules(_ preview: MailRuleImportPreview) async -> (imported: Int, failed: Int) {
        let locale = effectiveLocaleCode
        guard !preview.rulesToImport.isEmpty else {
            ruleErrorMessage = nil
            ruleStatusMessage = RuleTemplatesAndPortabilityL10n.string(
                "rules.portability.import_none",
                localeCode: locale
            )
            return (0, 0)
        }

        var nextPriority = (mailRules.map(\.priority).max() ?? 0) + 10
        var imported = 0
        var failed = 0
        var lastError: String? = nil

        for var rule in preview.rulesToImport {
            rule.id = ""
            rule.priority = nextPriority
            nextPriority += 10
            do {
                _ = try await client.upsertMailRule(rule)
                imported += 1
            } catch {
                failed += 1
                lastError = error.localizedDescription
            }
        }

        if imported > 0 {
            await refreshMailRules()
        }

        if failed == 0 {
            ruleErrorMessage = nil
            ruleStatusMessage = RuleTemplatesAndPortabilityL10n.formatted(
                "rules.portability.import_success",
                localeCode: locale,
                Int64(imported)
            )
        } else if imported > 0 {
            ruleErrorMessage = nil
            ruleStatusMessage = RuleTemplatesAndPortabilityL10n.formatted(
                "rules.portability.import_partial",
                localeCode: locale,
                Int64(imported),
                Int64(failed)
            )
        } else {
            ruleStatusMessage = nil
            ruleErrorMessage = lastError ?? RuleTemplatesAndPortabilityL10n.string(
                "rules.portability.import_none",
                localeCode: locale
            )
        }

        return (imported, failed)
    }
}
