use super::{strip, strip_settled};

/// (written, sent). The first rows are the ones `markdownAnswerHighlights.test.ts` pins for copy.
const CASES: &[(&str, &str)] = &[
    (
        ":hl1[`~/.npm` 대신 `setup-node`에 맡기면 돼.] 설명이야.",
        "`~/.npm` 대신 `setup-node`에 맡기면 돼. 설명이야.",
    ),
    ("배열 :hl1[[0]을 고친다]이야.", "배열 [0]을 고친다이야."),
    ("평범한 답: 링크 [a](b) 끝", "평범한 답: 링크 [a](b) 끝"),
    (
        ":hl2[환불이 안 됩니다]{.warn}. :hl3[내일 가능]{.ok}",
        "환불이 안 됩니다. 내일 가능",
    ),
    (":hl2[a] {.caution} b", "a b"),
    (":hl2[a]{not a tone}", "a{not a tone}"),
    (
        ":hl1[**굵게** [문서](https://a.dev/x?y=[1]) 봐]",
        "**굵게** [문서](https://a.dev/x?y=[1]) 봐",
    ),
    (":hl1[밖 :hl2[안]{.ok} 밖]", "밖 안 밖"),
    (
        "인라인 `:hl1[그대로]` 밖 :hl1[지움]",
        "인라인 `:hl1[그대로]` 밖 지움",
    ),
    (
        "```md\n:hl1[그대로]\n```\n:hl1[지움]",
        "```md\n:hl1[그대로]\n```\n지움",
    ),
    ("~~~\n:hl1[그대로]\n~~~\n", "~~~\n:hl1[그대로]\n~~~\n"),
    (
        "글\n\n    :hl1[코드]\n\n:hl1[지움]",
        "글\n\n    :hl1[코드]\n\n지움",
    ),
    ("- 하나\n\n    :hl2[목록 안]", "- 하나\n\n    목록 안"),
    ("\\:hl1[그대로]", "\\:hl1[그대로]"),
    ("::hl1[그대로]", "::hl1[그대로]"),
    (":hl7[a] :hl[b] :hl0[c]", "a :hl[b] :hl0[c]"),
    (":hl1[안 닫힘\n\n다음 문단]", "안 닫힘\n\n다음 문단]"),
    (":hl1[안 닫힘 **굵게**", "안 닫힘 **굵게**"),
    ("- :hl2[표시]\n- 끝", "- 표시\n- 끝"),
    ("a ` b :hl1[c]\n\nd", "a ` b c\n\nd"),
    (":hl1[a `]` b] c", "a `]` b c"),
    (":hl1[]", ""),
];

#[test]
fn strips_marks_and_keeps_links_bold_and_code() {
    for (written, sent) in CASES {
        assert_eq!(strip(written), *sent, "{written:?}");
    }
}

/// Every prefix of a message settles to a prefix of the finished message, and never shrinks: a
/// channel that appends as the answer is written shows no mark and repeats nothing.
#[test]
fn settled_text_only_grows_towards_the_finished_text() {
    let all = CASES.iter().map(|c| c.0).collect::<Vec<_>>().join("\n\n");
    let messages = CASES.iter().map(|c| c.0).chain([all.as_str()]);
    for message in messages {
        let done = strip(message);
        let mut shown = 0;
        for end in (0..=message.len()).filter(|i| message.is_char_boundary(*i)) {
            let settled = strip_settled(&message[..end]);
            assert!(
                done.starts_with(settled.as_ref()),
                "{:?} settled to {settled:?}, finished {done:?}",
                &message[..end]
            );
            assert!(settled.len() >= shown, "shrank at {:?}", &message[..end]);
            shown = settled.len();
        }
    }
}

#[test]
fn settled_text_holds_back_only_what_may_become_a_mark() {
    for (partial, shown) in [
        ("결론:", "결론"),
        ("결론: ", "결론: "),
        ("a :hl", "a "),
        ("a :hl1", "a "),
        ("a :hl1[b", "a b"),
        ("a :hl1[b]", "a b"),
        ("a :hl2[b]{.wa", "a b"),
        ("a :hl2[b]{.warn} c", "a b c"),
        ("a :hl2[b] c", "a b c"),
        (":hl1[b] `:hl", "b "),
        (":hl1[b] `:hl1[x]`", "b "),
        (":hl1[b] `:hl1[x]` y", "b `:hl1[x]` y"),
        ("a `b :hl", "a `b "),
    ] {
        assert_eq!(strip_settled(partial), shown, "{partial:?}");
    }
}
