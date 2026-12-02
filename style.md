# Writing style

The default writing rules for `research-handoff` pages. If you have your own style guide, point the
`STYLE` setting at it instead. Read this before drafting; check against it before handing off.

## Rules

1. **No em dashes or en dashes.** Use a colon, a semicolon, a comma, parentheses, or two sentences.
   A spaced hyphen used as a dash (" - ") counts as a dash too.
2. **No hyphens unless grammar requires them.** Prefer "follow up" (verb), "one source only",
   "self review" where the meaning stays clear. Code, commands, file names, URLs, CVE IDs and proper
   names keep their hyphens.
3. **Direct address.** Write to the reader: "you", "your team", "your organization".
4. **Practical over theoretical.** Every section should help the reader decide or do something.
5. **Precise over flowery.** Say exactly what happened, with the number, date and source. Cut
   adjectives that add drama and no information.
6. **No anthropomorphizing.** Software, tools, models and documents do not think, want, believe or
   decide. "The scanner flags X", not "the scanner thinks X".
7. **No marketing jargon.** Avoid phrases such as "concrete techniques", "regulatory exposure",
   "robust", "leverage", "cutting edge", "game changer", "in today's threat landscape". Name the
   actual thing instead.
8. **No filler openers or closers.** No "In conclusion", "It's important to note", "Let's dive in".

## Checks (step 5)

Run on the finished page; each should print nothing, or only matches inside code, URLs or names:

```
grep -nE "$(printf '\342\200\224|\342\200\223')" "$PAGE"   # em and en dashes
grep -nE '[[:alnum:]] - [[:alnum:]]' "$PAGE"  # spaced hyphen used as a dash
grep -niE 'leverage|robust|cutting.edge|game.changer|threat landscape|it.s important to note|in conclusion|dive in' "$PAGE"
```

To list the hyphenated words in the visible text only (style and script blocks and HTML tags
removed, so CSS property names and URLs do not flood the result):

```
sed '/<style/,/<\/style>/d; /<script/,/<\/script>/d; s/<[^>]*>//g' "$PAGE" \
  | grep -oE '\b[A-Za-z]+-[A-Za-z0-9]+\b' | sort | uniq -c
```

Keep the ones that are proper names (Well-Architected), code or file names; rewrite the rest. Then
read the visible text once for any sentence where a tool or document "thinks", "wants" or "knows".
