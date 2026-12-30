// @license
// Copyright (c) ggsuite
//
// Use of this source code is governed by terms that can be
// found in the LICENSE file in the root of this package.

import 'dart:io';

import 'package:gg_args/gg_args.dart';
import 'package:gg_changelog/gg_changelog.dart';
import 'package:gg_console_colors/gg_console_colors.dart';
import 'package:gg_log/gg_log.dart';

// #############################################################################

/// The type of the commit message.
enum LogType {
  /// Added a new feature.
  added,

  /// Changed something.
  changed,

  /// Deprecated something.
  deprecated,

  /// Fixed a bug.
  fixed,

  /// Removed something.
  removed,

  /// Fixed a security issue.
  security,
}

final _logTypes = LogType.values.map((e) => e.name);

// #############################################################################
/// An example command
class Add extends DirCommand<bool> {
  /// Constructor
  Add({
    required super.ggLog,
    super.name = 'add',
    super.description = 'Adds a message to the change log.',
    CiderProject? ciderProject,
  }) : _ciderProject = ciderProject ?? const CiderProject() {
    _addParam();
  }

  // ...........................................................................
  /// Returns true if a message was added to the change log.
  @override
  Future<bool> exec({
    required Directory directory,
    required GgLog ggLog,
    String? message,
    LogType? logType,
    Map<String, dynamic> options = const {},
  }) => get(
    directory: directory,
    ggLog: ggLog,
    message: message,
    logType: logType,
  );

  // ...........................................................................
  /// Returns true if a message was added to the change log.
  ///
  /// Each line of the [message] becomes a list entry of its own. Lines that
  /// are already listed below »## Unreleased« are skipped. When no line is
  /// left, CHANGELOG.md is not touched.
  @override
  Future<bool> get({
    required Directory directory,
    required GgLog ggLog,
    String? message,
    LogType? logType,
  }) async {
    // Does the directory exist?
    await check(directory: directory);

    // Check needed options
    message ??= _messageFromArgs();
    logType ??= _logTypeFromArgs();

    // Read CHANGELOG.md
    final changelogFile = File('${directory.path}/CHANGELOG.md');
    final changelog = await changelogFile.exists()
        ? await changelogFile.readAsString()
        : '# Changelog\n\n';

    // Cider keeps nothing but the list entries when it rewrites CHANGELOG.md.
    // A line that is no entry would get lost with the next message or release.
    final present = _unreleasedEntries(changelog);
    final entries = _entries(message).difference(present);
    if (entries.isEmpty) {
      ggLog.call(darkGray('The message »$message« is already in CHANGELOG.md'));
      return false;
    }

    // Create CHANGELOG.md if it does not exist
    await changelogFile.writeAsString(changelog);

    // Revert the escapes and links a previous cider run has left behind.
    // Otherwise cider does not recognize headlines like »## \[1.1.3\] - ...«
    // as a release and inserts the new message at the wrong place.
    await _removeCiderArtifacts(directory);

    final cider = await _ciderProject.get(directory: directory);
    for (final entry in entries) {
      await cider.addUnreleased(logType.name, entry);

      // Revert what cider added while rewriting the changelog
      await _removeCiderArtifacts(directory);
    }

    // Pretty print the changelog
    await prettyPrintChangelogInDirectory(directory);

    return true;
  }

  // ######################
  // Private
  // ######################

  final CiderProject _ciderProject;

  // ...........................................................................
  void _addParam() {
    argParser.addOption(
      'message',
      abbr: 'm',
      help: 'The message for the commit.',
      mandatory: true,
    );

    argParser.addOption(
      'log-type',
      abbr: 'l',
      help: 'The type of the commit.',
      mandatory: true,
      allowed: _logTypes,
    );
  }

  // ...........................................................................
  String _messageFromArgs() {
    try {
      final message = argResults!['message'] as String;
      return message;
    } catch (e) {
      throw Exception(yellow('Run again with ') + blue('-m "yourMessage"'));
    }
  }

  // ...........................................................................
  LogType _logTypeFromArgs() {
    try {
      final logTypeString = argResults!['log-type'] as String;
      return LogType.values.firstWhere(
        (element) => element.name == logTypeString,
      );
    } catch (e) {
      throw Exception(
        yellow('Run again with ') + blue('-l ${_logTypes.join(' | ')}'),
      );
    }
  }

  // ...........................................................................
  /// Removes the markdown escapes cider writes and the repository links it
  /// takes over from previous releases.
  Future<void> _removeCiderArtifacts(Directory directory) async {
    await unescapeChangelogInDirectory(directory);
    await removeChangelogLinksInDirectory(directory);
  }

  // ...........................................................................
  /// Matches the bullet at the beginning of a list entry
  static final _bullet = RegExp(r'^[-*+](\s+|$)');

  // ...........................................................................
  /// Matches the backslash cider writes into entries like »\#12« and »1\.«,
  /// which would start a headline or a list otherwise
  static final _escapedStart = RegExp(r'^([-*+]\s+\d*)\\(?=[-+#.])');

  // ...........................................................................
  /// The lines of the [message] without bullets, empty and repeated lines.
  Set<String> _entries(String message) => {
    for (final line in message.split('\n'))
      line.trim().replaceFirst(_bullet, ''),
  }..remove('');

  // ...........................................................................
  /// The entries below all headlines of the »## Unreleased« section.
  Set<String> _unreleasedEntries(String changelog) {
    final section = unescapeChangelog(changelog)
        .split('\n')
        .skipWhile((line) => !isUnreleasedChangelogHeadline(line))
        .skip(1)
        .takeWhile((line) => !line.startsWith('## '))
        .map((line) => line.trim())
        .where((line) => line.startsWith(_bullet))
        .map((line) => line.replaceFirstMapped(_escapedStart, (m) => m[1]!));

    return _entries(section.join('\n'));
  }
}

// .............................................................................
/// Mock for [Add]
class MockAdd extends MockDirCommand<bool> implements Add {}
