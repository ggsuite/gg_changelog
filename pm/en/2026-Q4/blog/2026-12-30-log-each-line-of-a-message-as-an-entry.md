<!--
@license
Copyright (c) ggsuite

Use of this source code is governed by terms that can be
found in the LICENSE file in the root of this package.
-->

# Log each line of a message as an entry

## Motivation

- `add` accepts a message with several lines: a summary and, after a blank
  line, its details. The details were written below the list as plain text
- The next `add` and every `release` removed them again without a word, so a
  released changelog held the summaries only

## Strategy

- Find out what survives: cider reads CHANGELOG.md, changes it and writes it
  again. Of a section it keeps nothing but the list entries
- Write only what survives: each line of a message becomes a list entry of
  its own
- Fix it in `add`, where the text is written. `release` needs no change

## Implementation

- `Add` splits the message into lines, drops blank and repeated ones and
  removes a leading `-`, `*` or `+`, so no bullet is doubled
- A line that is already listed below `## Unreleased` is skipped, whatever
  the type of its entry. The comparison covers whole entries: `Detail` is
  added although `Detail 1` is there
- `#12` and `1.` at the beginning of a line are recognized again, although
  cider writes them as `\#12` and `1\.`
- When no line is left, `Add` returns `false` and does not touch the file. It
  used to clean up the file before it looked for the message

## Result

The message »First line«, a blank line, »Detail 1« and »Detail 2« is written
like this and stays like this:

```markdown
## Unreleased

### Changed

- First line
- Detail 1
- Detail 2
```

A message with one line is logged as before.

## Open Points

- Plain text an older version left below a list still gets lost with the next
  `add` or `release`. Turn it into list entries by hand
- A line that is only a rule, such as `---`, does not survive
