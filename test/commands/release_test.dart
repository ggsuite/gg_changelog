// @license
// Copyright (c) ggsuite
//
// Use of this source code is governed by terms that can be
// found in the LICENSE file in the root of this package.

import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:gg_changelog/gg_changelog.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:test/test.dart';

import '../pubspec_yaml.dart';

void main() {
  final messages = <String>[];
  final ggLog = messages.add;
  late Directory d;
  late Add add;
  late Release release;

  // .........................................................................
  Future<String> changelogContent() async {
    final changelogFile = File('${d.path}/CHANGELOG.md');
    return await changelogFile.readAsString();
  }

  // .........................................................................
  Future<void> prepareUnreleasedVersion() async {
    // Prepare an unreleased version
    await add.exec(
      directory: d,
      ggLog: ggLog,
      message: 'Message 1',
      logType: LogType.added,
    );

    var content = changelogContent();
    expect(await content, contains('Unreleased'));
    expect(await content, contains('## Added\n'));
    expect(await content, contains('- Message 1'));
  }

  // ...........................................................................
  Future<void> expectVersion(String version) async {
    var content = changelogContent();
    expect(await content, contains('## $version -'));
  }

  // ...........................................................................
  Future<void> expectDate(DateTime date) async {
    var content = changelogContent();
    final year = date.year.toString();
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');

    expect(await content, contains('$year-$month-$day'));
  }

  // ...........................................................................
  setUp(() async {
    messages.clear();
    d = await Directory.systemTemp.createTemp();
    final pubspecFile = File('${d.path}/pubspec.yaml');
    await pubspecFile.writeAsString(pubspecExample);
    release = Release(ggLog: ggLog);
    add = Add(ggLog: ggLog);
    await prepareUnreleasedVersion();
  });

  tearDown(() async {
    await d.delete(recursive: true);
  });

  group('Release', () {
    group('exec(directory, ggLog, releaseVersion, releaseDate)', () {
      group('succeeds', () {
        group('and writes no repository links into CHANGELOG.md', () {
          test('for the released version', () async {
            await release.exec(
              directory: d,
              ggLog: ggLog,
              releaseVersion: Version(1, 2, 3),
              releaseDate: DateTime(2024, 1, 2),
            );

            final content = await changelogContent();
            expect(content, contains('## 1.2.3 - 2024-01-02'));
            expect(content, isNot(contains('https://github.com')));
          });

          test('and removes the links of previous releases', () async {
            // Write a change log containing links of previous releases
            final changelogFile = File('${d.path}/CHANGELOG.md');
            final changelog = await changelogFile.readAsString();
            await changelogFile.writeAsString(
              '$changelog\n'
              '## [1.0.0] - 2024-01-01\n\n'
              '### Added\n\n'
              '- Message 0\n\n'
              '[1.0.0]: https://github.com/inlavigo/gg_changelog/tag/1.0.0\n',
            );

            await release.exec(
              directory: d,
              ggLog: ggLog,
              releaseVersion: Version(1, 2, 3),
              releaseDate: DateTime(2024, 1, 2),
            );

            final content = await changelogContent();
            expect(content, contains('## 1.2.3 - 2024-01-02'));
            expect(content, contains('## 1.0.0 - 2024-01-01'));
            expect(content, isNot(contains('https://github.com')));
          });
        });

        test('and keeps all lines of a message with several lines', () async {
          await add.exec(
            directory: d,
            ggLog: ggLog,
            message: 'First line\n\nDetail 1\nDetail 2',
            logType: LogType.added,
          );

          await release.exec(
            directory: d,
            ggLog: ggLog,
            releaseVersion: Version(1, 2, 3),
            releaseDate: DateTime(2024, 1, 2),
          );

          expect(
            await changelogContent(),
            '# Changelog\n\n'
            '## 1.2.3 - 2024-01-02\n\n'
            '### Added\n\n'
            '- Message 1\n'
            '- First line\n'
            '- Detail 1\n'
            '- Detail 2\n',
          );
        });

        test('and writes no markdown escapes into CHANGELOG.md', () async {
          // Write a change log containing underscores
          final changelogFile = File('${d.path}/CHANGELOG.md');
          final changelog = await changelogFile.readAsString();
          await changelogFile.writeAsString(
            '$changelog\n'
            '## 1.0.0 - 2024-01-01\n\n'
            '### Added\n\n'
            '- Initial version of gg_changelog\n',
          );

          await release.exec(
            directory: d,
            ggLog: ggLog,
            releaseVersion: Version(1, 2, 3),
            releaseDate: DateTime(2024, 1, 2),
          );

          final content = await changelogContent();
          expect(content, contains('- Initial version of gg_changelog'));
          expect(content, isNot(contains(r'\_')));
        });

        test('and repairs version headlines escaped by a '
            'previous run', () async {
          // A headline like »## \[1.0.0\] - 2024-01-01« is not recognized as a
          // release by cider. It has to be repaired before cider reads it.
          final changelogFile = File('${d.path}/CHANGELOG.md');
          final changelog = await changelogFile.readAsString();
          await changelogFile.writeAsString(
            '$changelog\n'
            r'## \[1.0.0\] - 2024-01-01'
            '\n\n'
            '### Added\n\n'
            '- Message 0\n',
          );

          await release.exec(
            directory: d,
            ggLog: ggLog,
            releaseVersion: Version(1, 2, 3),
            releaseDate: DateTime(2024, 1, 2),
          );

          final content = await changelogContent();
          expect(content, contains('## 1.2.3 - 2024-01-02'));
          expect(content, contains('## 1.0.0 - 2024-01-01'));
          expect(content, isNot(contains(r'\[')));

          // The new release comes before the repaired one
          expect(
            content.indexOf('## 1.2.3 - 2024-01-02'),
            lessThan(content.indexOf('## 1.0.0 - 2024-01-01')),
          );
        });

        group('and turns ## Unreleased into ## 1.0.0 - 2024-04-05', () {
          group('with release date', () {
            test('from today, when releaseDate is null', () async {
              await release.exec(
                directory: d,
                ggLog: ggLog,
                releaseVersion: null, // release date is null
                releaseDate: null,
              );
              await expectDate(DateTime.now());
            });

            test('from releaseDate param', () async {
              final date = DateTime(2024, 1, 2);
              await release.exec(
                directory: d,
                ggLog: ggLog,
                releaseVersion: null, // release date is null
                releaseDate: date,
              );
              await expectDate(date);
            });

            test('from command line arguments when given', () async {
              final runner = CommandRunner<void>('test', 'test')
                ..addCommand(release);

              await runner.run([
                'release',
                '--release-date',
                '2023-04-05',
                '-i',
                d.path,
              ]);

              await expectDate(DateTime(2023, 4, 5));
            });
          });
          group('with version', () {
            test('from pubspec.yaml, when not version is null', () async {
              await release.exec(
                directory: d,
                ggLog: ggLog,
                releaseVersion: null, // version is null
                releaseDate: null,
              );
              await expectDate(DateTime.now());
              await expectVersion('2.4.6');
            });

            test('from releaseVersion param', () async {
              final releaseVersion = Version(1, 2, 3);

              await release.exec(
                directory: d,
                ggLog: ggLog,
                releaseVersion: releaseVersion, // version is given
                releaseDate: null,
              );
              await expectDate(DateTime.now());
              await expectVersion('$releaseVersion');
            });

            test('from command line arguments when given', () async {
              final runner = CommandRunner<void>('test', 'test')
                ..addCommand(release);

              await runner.run([
                'release',
                '--release-version',
                '8.9.10',
                '-i',
                d.path,
              ]);

              await expectVersion('8.9.10');
            });
          });
        });
      });

      group('does nothing', () {
        group('when the version is already in CHANGELOG.md', () {
          test('and the version is given by param', () async {
            // Release version 1.2.3 a first time
            await release.exec(
              directory: d,
              ggLog: ggLog,
              releaseVersion: Version(1, 2, 3),
              releaseDate: DateTime(2024, 1, 2),
            );

            final contentBefore = await changelogContent();
            messages.clear();

            // Add another unreleased message and release 1.2.3 again
            await add.exec(
              directory: d,
              ggLog: ggLog,
              message: 'Message 2',
              logType: LogType.added,
            );
            final contentAfterAdd = await changelogContent();

            await release.exec(
              directory: d,
              ggLog: ggLog,
              releaseVersion: Version(1, 2, 3),
              releaseDate: DateTime(2024, 3, 4),
            );

            // The change log was not touched
            expect(await changelogContent(), contentAfterAdd);
            expect(contentAfterAdd, contains('Unreleased'));
            expect(contentBefore, contains('## 1.2.3 - 2024-01-02'));
            expect(await changelogContent(), isNot(contains('2024-03-04')));

            // The user was informed
            expect(
              messages.last,
              contains('The version »1.2.3« is already in CHANGELOG.md'),
            );
          });

          test('and the version is taken from pubspec.yaml', () async {
            // pubspecExample has version 2.4.6
            await release.exec(
              directory: d,
              ggLog: ggLog,
              releaseVersion: null,
              releaseDate: DateTime(2024, 1, 2),
            );

            await expectVersion('2.4.6');
            final contentAfterRelease = await changelogContent();
            messages.clear();

            await release.exec(
              directory: d,
              ggLog: ggLog,
              releaseVersion: null,
              releaseDate: DateTime(2024, 3, 4),
            );

            expect(await changelogContent(), contentAfterRelease);
            expect(
              messages.last,
              contains('The version »2.4.6« is already in CHANGELOG.md'),
            );
          });

          test(
            'and the existing headline was escaped by a previous run',
            () async {
              // A headline like »## \[1.2.3\] - 2024-01-02« is not recognized
              // as a release by cider. It must be repaired before the version
              // is looked up. Otherwise the release would be written twice.
              final changelogFile = File('${d.path}/CHANGELOG.md');
              final changelog = await changelogFile.readAsString();
              await changelogFile.writeAsString(
                '$changelog\n'
                r'## \[1.2.3\] - 2024-01-02'
                '\n\n'
                '### Added\n\n'
                '- Message 0\n',
              );

              await release.exec(
                directory: d,
                ggLog: ggLog,
                releaseVersion: Version(1, 2, 3),
                releaseDate: DateTime(2024, 3, 4),
              );

              final content = await changelogContent();
              expect(content, contains('## 1.2.3 - 2024-01-02'));
              expect(content, isNot(contains('2024-03-04')));

              // The version was not released twice
              expect('## 1.2.3'.allMatches(content).length, 1);
              expect(
                messages.last,
                contains('The version »1.2.3« is already in CHANGELOG.md'),
              );
            },
          );
        });
      });

      group('sorts the versions in CHANGELOG.md', () {
        test('after releasing a version', () async {
          // Add two versions in the wrong order. Version 2.0.0 carries an
          // older date than 1.0.0 — like after a git merge.
          final changelogFile = File('${d.path}/CHANGELOG.md');
          final changelog = await changelogFile.readAsString();
          await changelogFile.writeAsString(
            '$changelog\n'
            '## 1.0.0 - 2024-01-01\n\n'
            '### Added\n\n'
            '- Message A\n\n'
            '## 2.0.0 - 2023-12-01\n\n'
            '### Added\n\n'
            '- Message B\n',
          );

          await release.exec(
            directory: d,
            ggLog: ggLog,
            releaseVersion: Version(2, 1, 0),
            releaseDate: DateTime(2024, 1, 2),
          );

          final content = await changelogContent();
          final i210 = content.indexOf('## 2.1.0 - 2024-01-02');
          final i200 = content.indexOf('## 2.0.0 - 2023-12-01');
          final i100 = content.indexOf('## 1.0.0 - 2024-01-01');
          expect(i210, greaterThanOrEqualTo(0));
          expect(i210, lessThan(i200));
          expect(i200, lessThan(i100));
        });

        test('when the version is already released', () async {
          // Write a changelog containing 1.2.3 in the wrong order
          final changelogFile = File('${d.path}/CHANGELOG.md');
          final changelog = await changelogFile.readAsString();
          await changelogFile.writeAsString(
            '$changelog\n'
            '## 1.0.0 - 2024-01-01\n\n'
            '### Added\n\n'
            '- Message A\n\n'
            '## 1.2.3 - 2024-01-02\n\n'
            '### Added\n\n'
            '- Message B\n',
          );

          // Release the already released version 1.2.3
          await release.exec(
            directory: d,
            ggLog: ggLog,
            releaseVersion: Version(1, 2, 3),
            releaseDate: DateTime(2024, 3, 4),
          );

          // The user was informed that nothing was released
          expect(
            messages.last,
            contains('The version »1.2.3« is already in CHANGELOG.md'),
          );

          // But the versions were sorted
          final content = await changelogContent();
          final iUnreleased = content.indexOf('## Unreleased');
          final i123 = content.indexOf('## 1.2.3 - 2024-01-02');
          final i100 = content.indexOf('## 1.0.0 - 2024-01-01');
          expect(iUnreleased, greaterThanOrEqualTo(0));
          expect(iUnreleased, lessThan(i123));
          expect(i123, lessThan(i100));
        });
      });

      group('throws', () {
        test('when CHANGELOG.md does not exist', () async {
          final changelogFile = File('${d.path}/CHANGELOG.md');
          await changelogFile.delete();

          late String exception;

          try {
            await release.exec(
              directory: d,
              ggLog: ggLog,
              releaseVersion: null,
              releaseDate: null,
            );
          } catch (e) {
            exception = e.toString();
          }

          expect(exception, contains('CHANGELOG.md does not exist'));
        });
      });
    });
  });
}
