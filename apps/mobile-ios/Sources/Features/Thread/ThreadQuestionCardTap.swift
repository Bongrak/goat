import SwiftUI

/// What a tap on the open question card does (RN `PendingUserInputCard.tsx:198-202`, keyboardShouldPersistTaps
/// "handled"): a tap that no option, button or field takes closes the keyboard.
enum ThreadQuestionCardTap: Equatable {
    /// The tap landed on a custom answer's input: focus that question's field.
    case focusAnswer(questionID: String)
    case closeKeyboard
}

/// The card's tap targets in its own coordinate space, recorded as the card lays out.
@MainActor
final class ThreadQuestionCardTapTargets {
    nonisolated static let space = "thread-question-card"
    /// Each custom answer's whole input (the padded pill, RN `CustomAnswerInput` is one TextInput) by question id.
    var answerFields: [String: CGRect] = [:]

    init() {}

    func resolve(_ location: CGPoint) -> ThreadQuestionCardTap {
        .closeKeyboard
    }
}
