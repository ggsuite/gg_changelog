# gg_changelog

gg_changelog offers various tools manipulate dart CHANGELOG.md files. Based on cider package.

## Log a message

`add` writes a message below `## Unreleased`. Each line becomes a list entry of
its own, lines that are listed already are skipped:

```bash
gg_changelog add --log-type fixed --message "Fix the login"
```

`release` turns `## Unreleased` into the version of `pubspec.yaml`.
