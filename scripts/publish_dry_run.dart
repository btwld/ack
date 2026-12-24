#!/usr/bin/env dart

import 'dart:io';

import 'src/staging.dart';
import 'src/workspace_packages.dart';

/// Runs `pub publish --dry-run` for every publishable Ack package and requires
/// a clean result.
///
/// `pub` reports packaging problems as warnings, and a warning that reaches
/// pub.dev cannot be withdrawn. The release therefore treats any warning as a
/// failure. A hint is a separate, advisory category that `pub` exits zero on —
/// a version-skip notice is one, and it appears whenever a coordinated release
/// is published incompletely — so hints are reported but do not fail the gate.
///
/// The upload must also match the tracked tree. `pub` uploads every file that
/// no ignore rule matches, tracked or not, and leaves out every file that a
/// `.pubignore` rule matches. The release therefore fails when the upload
/// holds a file that git does not track, or lacks a tracked file under `lib/`
/// or `bin/`.
///
/// Usage:
/// `dart scripts/publish_dry_run.dart [package ...]`
///
/// With no arguments the script checks every publishable package.
Future<void> main(List<String> args) async {
  final packages = args.isEmpty ? publishableAckPackages : args;
  final unknown = packages.where(
    (package) => !publishableAckPackages.contains(package),
  );
  if (unknown.isNotEmpty) {
    stderr.writeln(
      'Unknown packages: ${unknown.join(', ')}. '
      'Available packages: ${publishableAckPackages.join(', ')}',
    );
    exitCode = 64;

    return;
  }

  final failures = <String>[];
  for (final package in packages) {
    stdout.writeln('Validating packages/$package ...');
    final failure = await _dryRun(package);
    if (failure != null) failures.add(failure);
  }

  if (failures.isEmpty) {
    stdout.writeln('All ${packages.length} packages publish cleanly.');

    return;
  }

  stderr.writeln('Publish validation failed:');
  for (final failure in failures) {
    stderr.writeln('  - $failure');
  }
  exitCode = 1;
}

/// Returns a failure description, or `null` when [package] is publishable.
Future<String?> _dryRun(String package) async {
  final directory = 'packages/$package';
  // A Flutter package must resolve through the Flutter SDK, so its dry run
  // goes through the `flutter` executable.
  final executable =
      requiresFlutter(File('$directory/pubspec.yaml').readAsStringSync())
      ? 'flutter'
      : 'dart';

  final ProcessResult result;
  try {
    result = await Process.run(executable, [
      'pub',
      'publish',
      '--dry-run',
    ], workingDirectory: directory);
  } on ProcessException catch (error) {
    return '$package: could not run $executable pub publish: ${error.message}';
  }

  final output = '${result.stdout}${result.stderr}';
  stdout.writeln(output);
  if (result.exitCode != 0) {
    return '$package: $executable pub publish exited with ${result.exitCode}';
  }

  final counts = publishValidationCounts(output);
  if (counts == null) {
    return '$package: publish validation printed no summary to verify';
  }
  if (counts.warnings > 0) {
    return '$package: publish validation reported ${counts.warnings} '
        '${counts.warnings == 1 ? 'warning' : 'warnings'}';
  }
  if (counts.hints > 0) {
    stdout.writeln(
      'Note: $package has ${counts.hints} publish '
      '${counts.hints == 1 ? 'hint' : 'hints'} (advisory, not blocking).',
    );
  }

  return uploadFileSetFailure(
    package,
    output,
    tracked: [
      for (final path in trackedFiles([directory]))
        path.substring(directory.length + 1),
    ],
  );
}

/// Returns a failure description when the upload that the dry-run [output]
/// lists differs from the reviewed tree of [package], or `null` when they
/// agree. [tracked] holds the package-relative paths of its tracked files.
String? uploadFileSetFailure(
  String package,
  String output, {
  required Iterable<String> tracked,
}) {
  final published = publishedFiles(output);
  if (published == null) {
    return '$package: publish validation printed no file list to verify';
  }
  final problems = uploadFileSetProblems(
    published: published,
    tracked: tracked,
  );
  if (problems.isNotEmpty) return '$package: ${problems.join('; ')}';

  return null;
}

/// The package-relative paths of the files that a dry run would upload, or
/// `null` when the output carries no file tree that can be read to its end.
///
/// `pub` draws the upload as a tree under a `Publishing ... to ...:` line. A
/// file line ends with its size, such as `(2 KB)`; a directory line does not.
/// An empty line and the archive size follow the tree. An empty line alone
/// does not end it, because `pub` prints a line feed in a file name as it is.
/// For the same reason the tree starts at the first heading: a later line
/// that reads like one is part of a name, and the tree is then not read.
List<String>? publishedFiles(String output) {
  final lines = output.split('\n').map((line) => line.trimRight()).toList();
  final heading = lines.indexWhere(_uploadTreeHeading.hasMatch);
  final archiveSize = lines.lastIndexWhere(_archiveSizeLine.hasMatch);
  if (heading < 0 || archiveSize < heading + 2) return null;
  if (lines[archiveSize - 1].isNotEmpty) return null;

  final files = <String>[];
  final directories = <String>[];
  for (final line in lines.sublist(heading + 1, archiveSize - 1)) {
    final entry = _uploadTreeEntry.firstMatch(line);
    if (entry == null) return null;

    // Each level of the tree indents its entries by four characters.
    final depth = entry.group(1)!.length ~/ 4;
    final name = entry.group(2)!;
    if (depth > directories.length) return null;
    directories.removeRange(depth, directories.length);
    final size = _uploadFileSize.firstMatch(name);
    if (size == null) {
      directories.add(name);
    } else {
      files.add([...directories, name.substring(0, size.start)].join('/'));
    }
  }

  return files;
}

final _uploadTreeHeading = RegExp(r'^Publishing \S+ \S+ to \S+:$');

final _archiveSizeLine = RegExp(r'^Total compressed archive size: ');

/// The indentation and the name of one tree line. `pub` draws the tree with
/// ASCII characters where it cannot use Unicode.
final _uploadTreeEntry = RegExp(
  r'''^((?:[│|] {3}| {4})*)(?:├── |└── |\|-- |'-- )(.+)$''',
);

final _uploadFileSize = RegExp(r' \((?:<1 KB|[0-9]+ [KMG]B)\)$');

/// Describes each way the [published] upload differs from the reviewed tree,
/// given the [tracked] files of the package. Both lists hold package-relative
/// paths.
///
/// A tracked file outside `lib/` and `bin/` may stay out of the upload: that
/// is what `.pubignore` is for.
List<String> uploadFileSetProblems({
  required Iterable<String> published,
  required Iterable<String> tracked,
}) {
  final uploaded = published.toSet();
  final reviewed = tracked.toSet();

  return [
    for (final path in reviewed.toList()..sort())
      if ((path.startsWith('lib/') || path.startsWith('bin/')) &&
          !uploaded.contains(path))
        'tracked file $path is not in the upload',
    for (final path in uploaded.toList()..sort())
      if (!reviewed.contains(path))
        'the upload contains $path, which git does not track',
  ];
}

/// The warning and hint counts `pub` reports in its dry-run summary, or `null`
/// when the output carries no summary line to read.
///
/// `pub` closes a validated dry run with `Package has 0 warnings.`, or
/// `Package has 0 warnings and 1 hint.` when it also has advice. Matching the
/// clean line literally would read the second form as a failure even though it
/// reports no warnings at all.
({int warnings, int hints})? publishValidationCounts(String output) {
  final summaries = RegExp(r'Package has ([^.\n]*)\.').allMatches(output);
  if (summaries.isEmpty) return null;

  // Only the final summary describes the package that was just validated.
  final summary = summaries.last.group(1)!;

  return (
    warnings: _countOf(summary, 'warning'),
    hints: _countOf(summary, 'hint'),
  );
}

/// The count `pub` attached to [noun] in a summary, or `0` when the summary
/// omits that category entirely.
int _countOf(String summary, String noun) {
  final match = RegExp('([0-9]+) ${noun}s?\\b').firstMatch(summary);

  return match == null ? 0 : int.parse(match.group(1)!);
}
