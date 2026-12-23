import { describe, expect, it } from "vitest";

import { expandableSummary, goatBotPreviewText, threadAnswerPreview } from "./goatBotPreviewText.ts";

describe("goatBotPreviewText reads a message as one plain line", () => {
  it.each([
    ["## Status\n\n**Done.** The *flaky* test passes.", "Status Done. The flaky test passes."],
    ["- first\n- second\n1. third\n- [x] fourth", "first second third fourth"],
    ["See [PR #42](https://github.com/a/b/pull/42) and ![shot](a.png)", "See PR #42 and shot"],
    ["Run `vp test` then:\n```sh\nvp run dev\n```", "Run vp test then: vp run dev"],
    ["> quoted ~~old~~ new\n\n---\n\nafter", "quoted old new after"],
    ["| File | State |\n| --- | --- |\n| a.ts | ok |", "File State a.ts ok"],
    [
      "Keep snake_case_names and 2 * 3 = 6 and \\*stars\\*",
      "Keep snake_case_names and 2 * 3 = 6 and *stars*",
    ],
    ["Visit <https://goat.si> __now__", "Visit https://goat.si now"],
  ])("%j", (markdown, plain) => {
    expect(goatBotPreviewText(markdown)).toBe(plain);
  });
});

describe("bounded card previews", () => {
  it.each([
    ["**`20261215.1` 머지**했습니다: - **PR #6063** (모바일 `아이린` 봇 ...", "20261215.1 머지했습니다: PR #6063 (모바일 아이린 봇 ..."],
    ["> ## 확인\r\n- [X] __merged__  *now*\n1. _ok_ ~~old~~", "확인 merged now ok old"],
    ["goat_thread_send user__id _private $10 2*3 a - b 1.5 #42", "goat_thread_send user__id _private $10 2*3 a - b 1.5 #42"],
    ["`foo_bar`\n```ts\nlet x = a * b;\n```\n끝", "foo_bar let x = a * b; 끝"],
    ["[**docs**](https://a/b_(1)) ![alt](img.png) [PR](https://clipped", "docs alt PR"],
    ["check || stop, build | tee log, 2 ** 3, __dirname, user__id", "check || stop, build | tee log, 2 ** 3, __dirname, user__id"],
    ["결과:**완료**", "결과:완료"],
    ["|| stop and **/*.ts", "|| stop and **/*.ts"],
    ["__filename and __bold__ with ~~deleted~~", "__filename and bold with deleted"],
    ["2 ** 3, 2 * 3, 2*3, $10 and (*emphasis*)", "2 ** 3, 2 * 3, 2*3, $10 and (emphasis)"],
    ["a ![](plot.png) [arr[0]](https://docs/a_(b))", "a arr[0]"],
    ["**streaming `partial", "streaming partial"],
    ["[ordinary] text and (parentheses)", "[ordinary] text and (parentheses)"],
    ["x".repeat(511) + "🚀more", "x".repeat(511)],
  ])("formats %s", (input, expected) => {
    expect(goatBotPreviewText(input)).toBe(expected);
  });

  it("formats 1,500 streaming prefixes in a DOM-free process and ignores the unbounded tail", () => {
    expect("document" in globalThis).toBe(false);
    const tail = " ".repeat(512) + "unread".repeat(100);
    const results = Array.from({ length: 1500 }, (_, i) =>
      goatBotPreviewText(`- [x] **완료 ${i}** [task](url) \`goat_thread_send\`${tail}`),
    );
    expect(results).toEqual(Array.from({ length: 1500 }, (_, i) => `완료 ${i} task goat_thread_send`));
  });

  it.each([
    [":hl1[느려진 원인은 깨진 캐시야.] PR #482 이후 문제.", "느려진 원인은 깨진 캐시야. PR #482 이후 문제."],
    [":hl1[배열 [0]을 고친다]이야", "배열 [0]을 고친다이야"],
    [":hl1[**핵심**은 `pnpm`과 [문서](https://example.com) 확인]", "핵심은 pnpm과 문서 확인"],
    [":hl2[설치 단계가 11분]{.warn}이고 :hl3[테스트는 그대로] {.ok}.", "설치 단계가 11분이고 테스트는 그대로."],
    [":hl2[경고 별칭]{.warning}과 :hl3[주의 별칭] {.caution}과 :hl4[성공 별칭]{.success}.", "경고 별칭과 주의 별칭과 성공 별칭."],
    [":hl1[바깥 :hl2[안쪽]{.ok} 끝]", "바깥 안쪽 끝"],
    [":hl1[닫는 괄호 없이 잘린 결론 문장", "닫는 괄호 없이 잘린 결론 문장"],
    [":hl2[속성이 잘린 경우]{.wa", "속성이 잘린 경우"],
    ["인라인 `:hl1[그대로]`와\n```md\n:hl1[코드 안]\n```\n끝", "인라인 :hl1[그대로]와 :hl1[코드 안] 끝"],
  ])("strips :hl1..3 directives outside code: %s", (input, expected) => {
    expect(goatBotPreviewText(input)).toBe(expected);
  });

  it("handles clipped :hl openers/spans across 512-char and 160-char preview limits", () => {
    const clippedOpener = "a".repeat(510) + ":hl1[결론]";
    expect(goatBotPreviewText(clippedOpener)).toBe("a".repeat(510));

    const clippedSpan = ":hl1[" + "가".repeat(200) + "]";
    expect(threadAnswerPreview(clippedSpan)).toBe("가".repeat(160));
    expect(threadAnswerPreview(clippedSpan)).not.toContain(":hl1");

    expect(expandableSummary(":hl1[결론만]")).toBe("결론만");
  });
});
