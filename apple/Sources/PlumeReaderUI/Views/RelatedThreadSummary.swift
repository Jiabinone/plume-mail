import Foundation

package enum RelatedThreadSummary {
    package static func displaySubject(from subjects: [String], fallback: String) -> String {
        for subject in subjects {
            let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedSubject.isEmpty {
                return trimmedSubject
            }
        }
        return fallback
    }
}
