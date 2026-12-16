// Models, loaders, validation and scoring for the Packet Tracer reference
// fixtures under test/fixtures/pt_reference. That folder's manifest.json and
// capture files are the contract; this file reads it.
//
// Nothing here imports Flutter, on purpose: one copy of the rules serves the
// tests (`flutter test`) and the baseline tool (`dart run`). The half that
// needs the app - replaying a capture through the device CLI simulator - is
// pt_reference_replay.dart.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// A fixture, baseline or replay report file is missing or malformed.
/// [message] names the file and says what is wrong with it.
class PtFixtureException implements Exception {
  final String message;

  const PtFixtureException(this.message);

  @override
  String toString() => message;
}

// --- Where the fixtures are ------------------------------------------------

/// Names another fixture root, as an environment variable or as a
/// `--dart-define`. The tests read it through [ptDefaultRoot].
const ptReferenceRootVariable = 'PT_REFERENCE_ROOT';

/// The file the replay worker writes its report to. The baseline tool sets it
/// for the `flutter test` run it starts.
const ptReferenceReplayOutVariable = 'PT_REFERENCE_REPLAY_OUT';

/// Records the pass counts the parity gate then refuses to let fall.
const ptBaselineToolCommand = 'dart run tool/pt_reference_baseline.dart';

/// The manifest's capture kinds. Each has a folder of the same name.
const ptCaptureKinds = ['inventory', 'ui', 'cli', 'simulation'];

/// Folders that hold raw material rather than captures. Their files are never
/// reported as unlisted; everything else under their parent folder must be
/// listed in the manifest.
const ptUnlistedFolders = ['ui/shots', 'ui/raw', 'cli/raw'];

/// The one file allowed directly under `cli/`. It is the command plan the
/// captures were made from, not a device capture, so it is checked for
/// existence only.
const ptCapturePlanFile = 'cli/capture-plan.json';

/// The lists an inventory file must carry, by file name.
const ptInventoryArrays = <String, List<String>>{
  'commands.json': ['references', 'modeNames'],
  'features.json': ['pages', 'shortcuts'],
};

/// The fixture root: `PT_REFERENCE_ROOT` when set, else the real tree,
/// relative to the project (the working directory of `flutter test`).
Directory ptDefaultRoot() {
  final defined = const String.fromEnvironment(ptReferenceRootVariable).trim();
  if (defined.isNotEmpty) return Directory(defined);
  final overridden =
      Platform.environment[ptReferenceRootVariable]?.trim() ?? '';
  if (overridden.isNotEmpty) return Directory(overridden);
  return Directory('test/fixtures/pt_reference');
}

// --- Models ----------------------------------------------------------------

/// One topology the captures were recorded from. [file] is relative to the
/// fixture root and may leave it (`../labs/ospf-correct.pkt`).
class PtTopology {
  final String id;
  final String file;
  final List<String> devices;

  const PtTopology({
    required this.id,
    required this.file,
    this.devices = const [],
  });
}

/// The parsed `manifest.json`. [captures] holds every `captures.<kind>` entry,
/// its `file` normalised to a `/`-separated path relative to the root.
class PtReferenceManifest {
  final List<PtTopology> topologies;
  final Map<String, List<String>> captures;

  PtReferenceManifest({required this.topologies, required this.captures});

  /// The files listed under `captures.<kind>`, in listing order.
  List<String> capturesOf(String kind) => captures[kind] ?? const [];

  PtTopology? topology(String id) {
    for (final topology in topologies) {
      if (topology.id == id) return topology;
    }
    return null;
  }
}

/// What kind of CLI session entry a capture holds.
enum PtCliEntryKind {
  help,
  show,
  exec,
  config;

  /// v1 replays what a device prints. A `config` entry changes the device
  /// instead, so it is read but skipped.
  bool get replayed => this != config;

  /// The kind with this JSON spelling, or null when there is none.
  static PtCliEntryKind? named(Object? name) {
    for (final kind in values) {
      if (name is String && name == kind.name) return kind;
    }
    return null;
  }
}

/// One captured command: typed after the `at` commands, in [mode].
class PtCliEntry {
  /// The entry's position in `entries`, zero based.
  final int index;
  final PtCliEntryKind kind;

  /// The commands that bring the device from its user prompt to the mode the
  /// command was typed in. Empty means the user prompt.
  final List<String> at;

  /// A label the results are grouped by.
  final String mode;
  final String command;

  /// Packet Tracer's output between the echoed command and the next prompt.
  final List<String> lines;

  const PtCliEntry({
    required this.index,
    required this.kind,
    required this.at,
    required this.mode,
    required this.command,
    required this.lines,
  });
}

/// One device's CLI capture: `cli/<topology>/<device>.json`.
class PtCliCapture {
  /// The capture's path relative to the fixture root, `/`-separated.
  final String file;
  final String topology;
  final String device;

  /// The device's kind in the Packet Tracer catalog (`Router`, `Switch`,
  /// `Pc`, ...).
  final String deviceClass;
  final String? model;
  final String? image;
  final List<PtCliEntry> entries;

  const PtCliCapture({
    required this.file,
    required this.topology,
    required this.device,
    required this.deviceClass,
    required this.entries,
    this.model,
    this.image,
  });

  /// The entries v1 replays.
  Iterable<PtCliEntry> get replayed =>
      entries.where((entry) => entry.kind.replayed);
}

/// One control of a UI capture's accessibility tree.
class PtUiElement {
  final String kind;
  final String? title;
  final Object? value;

  const PtUiElement({required this.kind, this.title, this.value});
}

/// One UI capture: `ui/<id>.json`. [shot] is relative to `ui/`.
class PtUiCapture {
  final String file;
  final String id;
  final String title;
  final String reach;
  final String? shot;
  final List<PtUiElement> elements;

  const PtUiCapture({
    required this.file,
    required this.id,
    this.title = '',
    this.reach = '',
    this.shot,
    this.elements = const [],
  });
}

// --- Reading and validating the tree ---------------------------------------

/// Everything under the fixture root, read once.
class PtReferenceTree {
  /// Null when the root or `manifest.json` is missing or unreadable.
  final PtReferenceManifest? manifest;

  /// Every device capture on disk, in path order. A capture that breaks a
  /// rule is still listed, with placeholders where its content was malformed.
  final List<PtCliCapture> cliCaptures;

  /// Every UI capture listed in the manifest, in listing order.
  final List<PtUiCapture> uiCaptures;

  /// Every rule the tree breaks, each naming the file. Empty when valid.
  final List<String> problems;

  PtReferenceTree._(
    this.manifest,
    this.cliCaptures,
    this.uiCaptures,
    this.problems,
  );

  bool get valid => problems.isEmpty;
}

/// Reads the fixture root and checks every rule it must satisfy. Never throws
/// for missing or malformed content: each problem is a message in
/// [PtReferenceTree.problems].
PtReferenceTree readPtReferenceTree(Directory root) =>
    _PtTreeReader(root).read();

/// The fixtures at [root]. The tree is read once and cached.
class PtReferenceFixtures {
  PtReferenceFixtures.root(Directory root)
    : root = Directory(p.normalize(p.absolute(root.path)));

  factory PtReferenceFixtures.atDefaultRoot() =>
      PtReferenceFixtures.root(ptDefaultRoot());

  final Directory root;
  PtReferenceTree? _cached;

  PtReferenceTree get tree => _cached ??= readPtReferenceTree(root);

  /// Throws with the first problem when `manifest.json` was not read.
  PtReferenceManifest get manifest {
    final manifest = tree.manifest;
    if (manifest != null) return manifest;
    throw PtFixtureException(
      tree.problems.firstOrNull ?? 'manifest.json could not be read.',
    );
  }

  List<PtCliCapture> get cliCaptures => tree.cliCaptures;

  List<PtUiCapture> get uiCaptures => tree.uiCaptures;

  /// A path as the manifest writes it (relative to the root, `/`-separated),
  /// on disk.
  File file(String relative) => File(
    p.normalize(
      p.joinAll([root.path, ...ptNormalizePath(relative).split('/')]),
    ),
  );

  /// The save of [topology], wherever its `file` points.
  File topologyFile(PtTopology topology) => file(topology.file);
}

/// The message both the integrity test and the parity gate fail with when
/// the fixture root is not there at all.
String ptFixturesMissingMessage(Directory root) =>
    'Packet Tracer reference fixtures are missing: `${root.path}` does not '
    'exist. Step 1 of the Packet Tracer parity work records them there from '
    'a real Packet Tracer 9 install; nothing can be checked until the folder '
    'does.';

/// The message the parity gate fails with when the fixtures hold nothing it
/// can score. [captures] is how many device capture files were found.
String ptNothingToReplayMessage(Directory root, {required int captures}) {
  final found = captures == 0
      ? 'there is no `cli/<topology>/<device>.json`'
      : 'the $captures device ${captures == 1 ? 'capture' : 'captures'} hold '
            'no help, show or exec entry';
  return 'Packet Tracer reference fixtures at `${root.path}` hold nothing the '
      'parity gate can score: $found. The gate does not pass on an empty set. '
      'Record the captures, then their scores: $ptBaselineToolCommand';
}

/// The failure text for a tree's problems: the message itself when there is
/// one, a list under a heading otherwise.
String ptProblemsMessage(List<String> problems) {
  if (problems.length == 1) return problems.single;
  return 'The Packet Tracer reference fixtures break ${problems.length} '
      'rules:\n${[for (final problem in problems) '  - $problem'].join('\n')}';
}

/// `manifest.json` paths are `/`-separated. Backslashes are accepted so a
/// tree written on Windows reads the same anywhere.
String ptNormalizePath(String path) =>
    p.posix.normalize(path.trim().replaceAll('\\', '/'));

/// True for the path of a device's CLI capture, `cli/<topology>/<device>.json`.
bool ptIsDeviceCapture(String relative) =>
    relative.startsWith('cli/') && relative.split('/').length >= 3;

/// `path` as seen from `from`, `/`-separated.
String ptRelativePath(String path, String from) =>
    p.split(p.relative(path, from: from)).join('/');

/// Files an operating system or an editor drops into a folder. They are not
/// fixtures and are never reported as unlisted.
bool ptIsOsLitter(String name) =>
    name.startsWith('.') || name == 'Thumbs.db' || name == 'desktop.ini';

/// A non-blank string, or null.
String? ptText(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

bool ptIsTextList(Object? value) =>
    value is List && value.every((item) => item is String);

List<String> ptTexts(Object? value) => [
  for (final item in value is List ? value : const [])
    if (item is String) item,
];

/// How a value that was not what a rule expects is described in a message.
String ptDescribeJson(Object? value) {
  if (value == null) return 'null';
  if (value is String) return 'a string';
  if (value is bool) return 'a boolean';
  if (value is num) return 'a number';
  if (value is List) return 'a list';
  return 'a ${value.runtimeType}';
}

class _PtTreeReader {
  _PtTreeReader(Directory root)
    : root = Directory(p.normalize(p.absolute(root.path)));

  final Directory root;
  final _problems = <String>[];

  PtReferenceTree read() {
    final manifest = _manifest();
    // Without the manifest there is nothing to check the rest against.
    if (manifest == null) {
      return PtReferenceTree._(
        null,
        const [],
        const [],
        List.unmodifiable(_problems),
      );
    }
    _checkInventory(manifest);
    final ui = [for (final file in manifest.capturesOf('ui')) _uiCapture(file)];
    return PtReferenceTree._(
      manifest,
      List.unmodifiable(_cliCaptures(manifest)),
      List.unmodifiable(ui),
      List.unmodifiable(_problems),
    );
  }

  // manifest.json itself, the topology files, the listed captures, and the
  // listing's honesty: every file on disk is listed, nothing listed is missing.
  PtReferenceManifest? _manifest() {
    if (!root.existsSync()) {
      _problems.add(ptFixturesMissingMessage(root));
      return null;
    }
    final manifest = _file('manifest.json');
    if (!manifest.existsSync()) {
      _problems.add(
        'manifest.json: the file is missing, so nothing lists the fixtures.',
      );
      return null;
    }
    final decoded = _json(manifest, 'manifest.json');
    if (decoded == null) return null;
    if (decoded is! Map) {
      _problems.add(
        'manifest.json: expected a JSON object, found ${ptDescribeJson(decoded)}.',
      );
      return null;
    }
    _checkSchema(decoded, 'manifest.json');
    final topologies = _topologies(decoded);
    final captures = _captures(decoded);
    for (final kind in ptCaptureKinds) {
      final listed = captures[kind]?.toSet() ?? const <String>{};
      for (final file in _filesUnder(kind)) {
        if (listed.contains(file)) continue;
        _problems.add(
          '$file: on disk but not listed in manifest.json (captures.$kind).',
        );
      }
    }
    return PtReferenceManifest(topologies: topologies, captures: captures);
  }

  List<PtTopology> _topologies(Map<dynamic, dynamic> manifest) {
    final listed = manifest['topologies'];
    if (listed is! List) {
      _problems.add(
        'manifest.json: `topologies` must be a list of `{id, file, devices}` '
        'objects.',
      );
      return const [];
    }
    final topologies = <PtTopology>[];
    final ids = <String>{};
    for (final (position, entry) in listed.indexed) {
      final where = 'manifest.json: topologies[$position]';
      if (entry is! Map) {
        _problems.add('$where must be an object.');
        continue;
      }
      final id = ptText(entry['id']);
      var file = ptText(entry['file']);
      if (id == null) _problems.add('$where needs a non-empty `id`.');
      if (file == null) {
        _problems.add(
          '$where needs a non-empty `file`, relative to the fixture root.',
        );
      } else if (p.posix.isAbsolute(file)) {
        _problems.add(
          '$where lists `$file`; a topology file must be relative to the '
          'fixture root.',
        );
        file = null;
      }
      final devices = entry['devices'];
      if (!ptIsTextList(devices)) {
        _problems.add('$where `devices` must be a list of device names.');
      }
      if (id == null || file == null) continue;
      if (!ids.add(id)) {
        _problems.add(
          '$where declares topology id "$id" a second time; ids must be '
          'unique.',
        );
      }
      if (FileSystemEntity.typeSync(_absolute(file)) ==
          FileSystemEntityType.notFound) {
        _problems.add(
          '$where: topology "$id" lists `$file`, which does not exist.',
        );
      }
      topologies.add(PtTopology(id: id, file: file, devices: ptTexts(devices)));
    }
    return topologies;
  }

  Map<String, List<String>> _captures(Map<dynamic, dynamic> manifest) {
    final listed = manifest['captures'];
    final captures = <String, List<String>>{};
    if (listed is! Map) {
      _problems.add(
        'manifest.json: `captures` must be an object whose keys are capture '
        'kinds and whose values are lists of `{file, ...}` objects.',
      );
    } else {
      for (final MapEntry(:key, :value) in listed.entries) {
        final name = '$key';
        if (value is! List) {
          _problems.add(
            'manifest.json: captures.$name must be a list of `{file, ...}` '
            'objects.',
          );
          continue;
        }
        captures[name] = [
          for (final (position, entry) in value.indexed)
            ?_listedCapture(name, position, entry),
        ];
      }
    }
    for (final kind in ptCaptureKinds) {
      captures.putIfAbsent(kind, () => <String>[]);
    }
    return captures;
  }

  /// Checks one `captures.<kind>[position]` entry and returns its normalised
  /// path (null when the entry names no file).
  String? _listedCapture(String kind, int position, Object? entry) {
    final where = 'manifest.json: captures.$kind[$position]';
    final file = entry is Map ? ptText(entry['file']) : null;
    if (file == null) {
      _problems.add('$where needs a non-empty `file`.');
      return null;
    }
    final normalized = ptNormalizePath(file);
    if (p.posix.isAbsolute(normalized)) {
      _problems.add(
        '$where lists `$file`; a capture file must be relative to the '
        'fixture root.',
      );
      return null;
    }
    if (!normalized.startsWith('$kind/')) {
      _problems.add(
        '$where lists `$file`, which is not under `$kind/`; each capture '
        'kind has a folder of its own.',
      );
    }
    final absolute = _absolute(normalized);
    final inside =
        p.isWithin(root.path, absolute) || p.equals(root.path, absolute);
    if (!inside) {
      _problems.add('$where lists `$file`, which is outside the fixture root.');
    } else if (FileSystemEntity.typeSync(absolute) ==
        FileSystemEntityType.notFound) {
      _problems.add('$where lists `$file`, which does not exist.');
    }
    return normalized;
  }

  // inventory/: top-level shape only, and only for files that exist.
  void _checkInventory(PtReferenceManifest? manifest) {
    if (manifest == null) return;
    for (final file in manifest.capturesOf('inventory')) {
      if (FileSystemEntity.typeSync(_absolute(file)) ==
          FileSystemEntityType.notFound) {
        continue;
      }
      final decoded = _json(_file(file), file);
      if (decoded == null) continue;
      if (decoded is! Map) {
        _problems.add(
          '$file: expected a JSON object, found ${ptDescribeJson(decoded)}.',
        );
        continue;
      }
      _checkSchema(decoded, file);
      final source = decoded['source'];
      if (source == null || (source is String && source.trim().isEmpty)) {
        _problems.add(
          '$file: needs a `source` saying what the inventory was derived from.',
        );
      }
      final arrays = ptInventoryArrays[p.posix.basename(file)];
      for (final key in arrays ?? const <String>[]) {
        final value = decoded[key];
        if (value is! List || value.isEmpty) {
          _problems.add('$file: `$key` must be a non-empty list.');
        }
      }
    }
  }

  PtUiCapture _uiCapture(String file) {
    final decoded = _json(_file(file), file);
    if (decoded == null || decoded is! Map) {
      if (decoded != null) {
        _problems.add(
          '$file: expected a JSON object, found ${ptDescribeJson(decoded)}.',
        );
      }
      return PtUiCapture(file: file, id: '');
    }
    _checkSchema(decoded, file);
    final id = ptText(decoded['id']);
    if (id == null) {
      _problems.add('$file: needs a non-empty `id`.');
    } else {
      final stem = p.posix.basenameWithoutExtension(file);
      if (id != stem) {
        _problems.add(
          '$file: `id` is "$id" but the file stem is "$stem"; they must match.',
        );
      }
    }
    final elements = <PtUiElement>[];
    final listed = decoded['elements'];
    if (listed is! List || listed.isEmpty) {
      _problems.add(
        '$file: `elements` must be a non-empty list, one object per control '
        'in tree order.',
      );
    } else {
      for (final (position, element) in listed.indexed) {
        final where = '$file: elements[$position]';
        if (element is! Map) {
          _problems.add('$where must be an object.');
          continue;
        }
        final kind = ptText(element['kind']);
        final title = element['title'];
        if (kind == null) {
          _problems.add('$where needs a non-empty string `kind`.');
        }
        if (title != null && title is! String) {
          _problems.add(
            '$where `title` must be a string or null, found '
            '${ptDescribeJson(title)}.',
          );
        }
        elements.add(
          PtUiElement(
            kind: kind ?? '',
            title: title is String ? title : null,
            value: element['value'],
          ),
        );
      }
    }
    final shotValue = decoded['shot'];
    final shot = shotValue is String ? shotValue : null;
    String? existingShot;
    if (shotValue != null && shot == null) {
      _problems.add(
        '$file: `shot` must be a path relative to `ui/`, or null, found '
        '${ptDescribeJson(shotValue)}.',
      );
    } else if (shot != null && shot.trim().isEmpty) {
      _problems.add('$file: `shot` is empty; use null when there is no shot.');
    } else if (shot != null) {
      final path = p.normalize(
        p.joinAll([root.path, 'ui', ...ptNormalizePath(shot).split('/')]),
      );
      if (!File(path).existsSync()) {
        _problems.add(
          '$file: `shot` points at `$shot`, which does not exist under `ui/`.',
        );
      }
      existingShot = shot;
    }
    return PtUiCapture(
      file: file,
      id: id ?? '',
      title: _textOrEmpty(decoded['title']),
      reach: _textOrEmpty(decoded['reach']),
      shot: existingShot,
      elements: List.unmodifiable(elements),
    );
  }

  // cli/: below cli/raw/, every file is either the capture plan or a device
  // capture at cli/<topology>/<device>.json, which gets the full rules.
  List<PtCliCapture> _cliCaptures(PtReferenceManifest? manifest) {
    final captures = <PtCliCapture>[];
    for (final file in _filesUnder('cli')) {
      if (ptIsDeviceCapture(file)) {
        captures.add(_cliCapture(file, manifest));
      } else if (file != ptCapturePlanFile) {
        _problems.add(
          '$file: a CLI capture must be `cli/<topology>/<device>.json`. Only '
          '`$ptCapturePlanFile` and the raw files under `cli/raw/` sit '
          'elsewhere under `cli/`.',
        );
      }
    }
    return captures;
  }

  PtCliCapture _cliCapture(String file, PtReferenceManifest? manifest) {
    final decoded = _json(_file(file), file);
    if (decoded == null || decoded is! Map) {
      if (decoded != null) {
        _problems.add(
          '$file: expected a JSON object, found ${ptDescribeJson(decoded)}.',
        );
      }
      return _unparsedCapture(file);
    }
    _checkSchema(decoded, file);
    final folder = file.split('/')[1];
    final stem = p.posix.basenameWithoutExtension(file);
    final topology = ptText(decoded['topology']);
    final device = ptText(decoded['device']);
    if (topology == null) {
      _problems.add('$file: needs a non-empty `topology`.');
    } else if (topology != folder) {
      _problems.add(
        '$file: `topology` is "$topology" but the file sits in `cli/$folder/`; '
        'the folder must be the topology id.',
      );
    } else if (manifest == null || manifest.topology(topology) == null) {
      _problems.add(
        '$file: topology "$topology" is not declared in manifest.json.',
      );
    }
    if (device == null) {
      _problems.add('$file: needs a non-empty `device`.');
    } else if (device != stem) {
      _problems.add(
        '$file: `device` is "$device" but the file stem is "$stem"; the file '
        'must be `cli/<topology>/<device>.json`.',
      );
    }
    final deviceClass = ptText(decoded['deviceClass']);
    if (deviceClass == null) {
      _problems.add(
        '$file: needs a non-empty `deviceClass`, the device kind from the '
        'Packet Tracer catalog (Router, Switch, Pc, ...).',
      );
    }
    final entries = <PtCliEntry>[];
    final listed = decoded['entries'];
    if (listed is! List || listed.isEmpty) {
      _problems.add('$file: `entries` must be a non-empty list.');
    } else {
      for (final (position, entry) in listed.indexed) {
        final parsed = _cliEntry(file, position, entry);
        if (parsed != null) entries.add(parsed);
      }
    }
    return PtCliCapture(
      file: file,
      topology: topology ?? '',
      device: device ?? '',
      deviceClass: deviceClass ?? '',
      model: _textOrNull(decoded['model']),
      image: _textOrNull(decoded['image']),
      entries: List.unmodifiable(entries),
    );
  }

  PtCliEntry? _cliEntry(String file, int position, Object? entry) {
    final where = '$file: entry ${position + 1}';
    if (entry is! Map) {
      _problems.add('$where must be an object.');
      return null;
    }
    final kind = PtCliEntryKind.named(entry['kind']);
    final mode = ptText(entry['mode']);
    final command = ptText(entry['command']);
    final at = entry['at'];
    final lines = entry['lines'];
    if (kind == null) {
      final allowed = PtCliEntryKind.values.map((k) => k.name).join(', ');
      _problems.add(
        '$where has `kind` ${jsonEncode(entry['kind'])}; allowed: $allowed.',
      );
    }
    if (mode == null) {
      _problems.add(
        '$where needs a non-empty `mode`, the label results are grouped by.',
      );
    }
    if (command == null) _problems.add('$where needs a non-empty `command`.');
    if (!ptIsTextList(at)) {
      _problems.add(
        '$where `at` must be a list of strings, the commands that reach the '
        "entry's mode ([] is the user prompt).",
      );
    }
    if (!ptIsTextList(lines)) {
      _problems.add(
        '$where `lines` must be a list of strings, the output between the '
        'echoed command and the next prompt.',
      );
    }
    return PtCliEntry(
      index: position,
      kind: kind ?? PtCliEntryKind.show,
      at: ptTexts(at),
      mode: mode ?? '',
      command: command ?? '',
      lines: ptTexts(lines),
    );
  }

  // paths and files

  File _file(String relative) => File(_absolute(relative));

  String _absolute(String relative) => p.normalize(
    p.joinAll([root.path, ...ptNormalizePath(relative).split('/')]),
  );

  /// Every file under `<root>/<folder>` except OS litter and the raw
  /// folders, as `/`-separated paths relative to the root, sorted.
  List<String> _filesUnder(String folder) {
    final directory = Directory(p.joinAll([root.path, ...folder.split('/')]));
    if (!directory.existsSync()) return const [];
    final files = <String>[];
    for (final entity in directory.listSync(recursive: true)) {
      if (entity is! File) continue;
      final relative = ptRelativePath(entity.path, root.path);
      final raw = ptUnlistedFolders.any(
        (exempt) => relative == exempt || relative.startsWith('$exempt/'),
      );
      if (raw || ptIsOsLitter(p.posix.basename(relative))) continue;
      files.add(relative);
    }
    return files..sort();
  }

  Object? _json(File file, String where) {
    try {
      final text = utf8.decode(file.readAsBytesSync());
      return jsonDecode(text.replaceFirst(RegExp(r'^\uFEFF'), ''));
    } on FileSystemException catch (error) {
      final reason = error.osError?.message ?? error.message;
      _problems.add('$where: could not be read ($reason).');
      return null;
    } on FormatException catch (error) {
      _problems.add('$where: is not valid JSON (${error.message}).');
      return null;
    }
  }

  void _checkSchema(Map<dynamic, dynamic> decoded, String where) {
    if (decoded['schema'] != 1) {
      _problems.add(
        '$where: `schema` is ${jsonEncode(decoded['schema'])}, expected 1.',
      );
    }
  }
}

PtCliCapture _unparsedCapture(String file) => PtCliCapture(
  file: file,
  topology: '',
  device: '',
  deviceClass: '',
  entries: const [],
);

String _textOrEmpty(Object? value) => value is String ? value : '';

String? _textOrNull(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

// --- Comparing one command's output ----------------------------------------

/// The lines of an output under the comparison the gate uses: every line
/// loses its trailing whitespace and empty lines at the very end of the
/// output are dropped. Leading whitespace, blank lines inside the output and
/// letter case stay as captured.
List<String> normalizePtOutput(Iterable<String> lines) {
  final normalized = [for (final line in lines) line.trimRight()];
  while (normalized.isNotEmpty && normalized.last.isEmpty) {
    normalized.removeLast();
  }
  return normalized;
}

/// Whether the app's output matches Packet Tracer's. `match` compares
/// normalized outputs and is what the gate scores; `strictMatch` compares the
/// raw lines and is recorded alongside it.
({bool match, bool strictMatch}) comparePtOutput(
  List<String> expected,
  List<String> actual,
) => (
  match: _sameLines(normalizePtOutput(expected), normalizePtOutput(actual)),
  strictMatch: _sameLines(expected, actual),
);

bool _sameLines(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

// --- Scoring ---------------------------------------------------------------

/// What the app printed for one captured command, and how it compares.
class PtEntryResult {
  final String captureFile;
  final String topology;
  final String device;

  /// The device kind from the capture, as the group name starts with it.
  final String deviceClass;

  /// The mode label from the capture, as the group name ends with it.
  final String mode;
  final PtCliEntryKind kind;

  /// The entry's position in the capture's `entries`, zero based.
  final int index;
  final List<String> at;
  final String command;

  /// Packet Tracer's lines, as captured.
  final List<String> expected;

  /// What the app printed. Empty when nothing could be replayed.
  final List<String> actual;
  final bool match;
  final bool strictMatch;

  /// Why nothing could be replayed: the topology did not load, or the
  /// simulator threw. Such an entry always counts as a miss.
  final String? error;

  const PtEntryResult({
    required this.captureFile,
    required this.topology,
    required this.device,
    required this.deviceClass,
    required this.mode,
    required this.kind,
    required this.index,
    required this.at,
    required this.command,
    required this.expected,
    required this.actual,
    required this.match,
    required this.strictMatch,
    this.error,
  });

  /// The outcome of replaying [entry] of [capture].
  factory PtEntryResult.replayed(
    PtCliCapture capture,
    PtCliEntry entry, {
    required List<String> actual,
    required bool match,
    required bool strictMatch,
    String? error,
  }) => PtEntryResult(
    captureFile: capture.file,
    topology: capture.topology,
    device: capture.device,
    deviceClass: capture.deviceClass,
    mode: entry.mode,
    kind: entry.kind,
    index: entry.index,
    at: entry.at,
    command: entry.command,
    expected: entry.lines,
    actual: actual,
    match: error == null && match,
    strictMatch: error == null && strictMatch,
    error: error,
  );

  /// An entry that could not be replayed at all.
  factory PtEntryResult.notReplayable(
    PtCliCapture capture,
    PtCliEntry entry, {
    required String error,
  }) => PtEntryResult(
    captureFile: capture.file,
    topology: capture.topology,
    device: capture.device,
    deviceClass: capture.deviceClass,
    mode: entry.mode,
    kind: entry.kind,
    index: entry.index,
    at: entry.at,
    command: entry.command,
    expected: entry.lines,
    actual: const [],
    match: false,
    strictMatch: false,
    error: error,
  );

  /// Results are grouped by device class and by the mode the command was
  /// typed in.
  String get group => '$deviceClass/$mode';

  /// Where to find the entry: its capture file and its one based position.
  String get id => '$captureFile #${index + 1}';

  Map<String, dynamic> toJson() => {
    'captureFile': captureFile,
    'topology': topology,
    'device': device,
    'deviceClass': deviceClass,
    'mode': mode,
    'kind': kind.name,
    'index': index,
    'at': at,
    'command': command,
    'expected': expected,
    'actual': actual,
    'match': match,
    'strictMatch': strictMatch,
    if (error != null) 'error': error,
  };

  factory PtEntryResult.fromJson(Map<dynamic, dynamic> json, String where) =>
      PtEntryResult(
        captureFile: ptJsonText(json, 'captureFile', where),
        topology: ptJsonText(json, 'topology', where),
        device: ptJsonText(json, 'device', where),
        deviceClass: ptJsonText(json, 'deviceClass', where),
        mode: ptJsonText(json, 'mode', where),
        kind: PtCliEntryKind.named(json['kind']) ?? PtCliEntryKind.show,
        index: ptJsonInt(json, 'index', where),
        at: ptJsonTextList(json, 'at', where),
        command: ptJsonText(json, 'command', where),
        expected: ptJsonTextList(json, 'expected', where),
        actual: ptJsonTextList(json, 'actual', where),
        match: ptJsonBool(json, 'match', where),
        strictMatch: ptJsonBool(json, 'strictMatch', where),
        error: json['error'] is String ? json['error'] as String : null,
      );
}

/// One group's score: `deviceClass/mode`, how many entries it has, and how
/// many matched.
class PtGroupScore {
  final String group;
  final int total;
  final int pass;
  final int strictPass;

  /// The entries that did not match, in capture order.
  final List<PtEntryResult> failures;

  const PtGroupScore(
    this.group,
    this.total,
    this.pass,
    this.strictPass,
    this.failures,
  );

  factory PtGroupScore.of(String group, List<PtEntryResult> results) =>
      PtGroupScore(
        group,
        results.length,
        results.where((result) => result.match).length,
        results.where((result) => result.strictMatch).length,
        List.unmodifiable(results.where((result) => !result.match)),
      );

  Map<String, int> get counts => {
    'total': total,
    'pass': pass,
    'strictPass': strictPass,
  };
}

/// The whole replay: one score per group that has replayed entries.
class PtParityReport {
  /// In group name order. A group with nothing to replay is left out.
  final List<PtGroupScore> groups;

  /// The `config` entries, which v1 reads but does not replay.
  final int skipped;

  /// Why a topology could not be loaded, by topology id. Its entries count
  /// as misses.
  final Map<String, String> loadErrors;

  PtParityReport.of(
    Iterable<PtEntryResult> results, {
    this.skipped = 0,
    Map<String, String> loadErrors = const {},
  }) : loadErrors = Map.unmodifiable(loadErrors),
       groups = _grouped(results);

  const PtParityReport._(this.groups, this.skipped, this.loadErrors);

  static List<PtGroupScore> _grouped(Iterable<PtEntryResult> results) {
    final byGroup = <String, List<PtEntryResult>>{};
    for (final result in results) {
      byGroup.putIfAbsent(result.group, () => <PtEntryResult>[]).add(result);
    }
    final names = byGroup.keys.toList()..sort();
    return [for (final name in names) PtGroupScore.of(name, byGroup[name]!)];
  }

  PtGroupScore? group(String name) {
    for (final score in groups) {
      if (score.group == name) return score;
    }
    return null;
  }

  int get total => groups.fold(0, (sum, score) => sum + score.total);

  int get pass => groups.fold(0, (sum, score) => sum + score.pass);

  int get strictPass => groups.fold(0, (sum, score) => sum + score.strictPass);

  Map<String, dynamic> toJson() => {
    'skipped': skipped,
    'loadErrors': loadErrors,
    'groups': [
      for (final score in groups)
        {
          'group': score.group,
          ...score.counts,
          'failures': [for (final failure in score.failures) failure.toJson()],
        },
    ],
  };

  /// The report the replay worker wrote.
  factory PtParityReport.fromJson(Object? json) {
    if (json is! Map) {
      throw const PtFixtureException('the replay report is not a JSON object.');
    }
    final groups = json['groups'];
    if (groups is! List) {
      throw const PtFixtureException('the replay report has no `groups` list.');
    }
    final loadErrors = <String, String>{};
    final errors = json['loadErrors'];
    if (errors is Map) {
      for (final MapEntry(:key, :value) in errors.entries) {
        if (value is String) loadErrors['$key'] = value;
      }
    }
    final skipped = json['skipped'];
    return PtParityReport._(
      [
        for (final (position, group) in groups.indexed)
          _groupFromJson(group, position),
      ],
      skipped is int ? skipped : 0,
      Map.unmodifiable(loadErrors),
    );
  }

  static PtGroupScore _groupFromJson(Object? json, int position) {
    final where = 'the replay report, groups[$position]';
    if (json is! Map) {
      throw PtFixtureException('$where must be an object.');
    }
    final failures = json['failures'];
    if (failures is! List) {
      throw PtFixtureException('$where has no `failures` list.');
    }
    return PtGroupScore(
      ptJsonText(json, 'group', where),
      ptJsonInt(json, 'total', where),
      ptJsonInt(json, 'pass', where),
      ptJsonInt(json, 'strictPass', where),
      List.unmodifiable([
        for (final (index, failure) in failures.indexed)
          if (failure is Map)
            PtEntryResult.fromJson(failure, '$where, failures[$index]')
          else
            throw PtFixtureException(
              '$where, failures[$index] must be an object.',
            ),
      ]),
    );
  }
}

// --- The baseline and the ratchet ------------------------------------------

/// `{total, pass, strictPass}`, as the baseline stores them for a group and
/// for the whole replay.
class PtBaselineCount {
  final int total;
  final int pass;
  final int strictPass;

  const PtBaselineCount({
    required this.total,
    required this.pass,
    required this.strictPass,
  });

  factory PtBaselineCount.of(PtGroupScore score) => PtBaselineCount(
    total: score.total,
    pass: score.pass,
    strictPass: score.strictPass,
  );

  factory PtBaselineCount.fromJson(Map<dynamic, dynamic> json, String where) {
    final count = PtBaselineCount(
      total: ptJsonInt(json, 'total', where),
      pass: ptJsonInt(json, 'pass', where),
      strictPass: ptJsonInt(json, 'strictPass', where),
    );
    final valid =
        count.total >= 0 &&
        count.pass >= 0 &&
        count.pass <= count.total &&
        count.strictPass >= 0 &&
        count.strictPass <= count.total;
    if (!valid) {
      throw PtFixtureException(
        '$where: total, pass and strictPass (${count.total}, ${count.pass}, '
        '${count.strictPass}) must count up from zero.',
      );
    }
    return count;
  }

  Map<String, int> toJson() => {
    'total': total,
    'pass': pass,
    'strictPass': strictPass,
  };
}

/// `baseline.json`: the score each group had when the baseline tool last ran.
class PtBaseline {
  static const schema = 1;
  static const fileName = 'baseline.json';

  /// The UTC date the baseline was generated.
  final String generatedAt;

  /// The app's `version:` from pubspec.yaml at that time.
  final String appVersion;

  /// By group name, `deviceClass/mode`, in name order.
  final Map<String, PtBaselineCount> groups;
  final PtBaselineCount overall;

  PtBaseline({
    required this.generatedAt,
    required this.appVersion,
    required Map<String, PtBaselineCount> groups,
    required this.overall,
  }) : groups = Map.unmodifiable(groups);

  /// The baseline recording exactly what [report] scored.
  factory PtBaseline.of(
    PtParityReport report, {
    required String generatedAt,
    required String appVersion,
  }) => PtBaseline(
    generatedAt: generatedAt,
    appVersion: appVersion,
    groups: {
      for (final score in report.groups) score.group: PtBaselineCount.of(score),
    },
    overall: PtBaselineCount(
      total: report.total,
      pass: report.pass,
      strictPass: report.strictPass,
    ),
  );

  Map<String, dynamic> toJson() => {
    'schema': schema,
    'generatedAt': generatedAt,
    'appVersion': appVersion,
    'overall': overall.toJson(),
    'groups': {
      for (final MapEntry(:key, :value) in groups.entries) key: value.toJson(),
    },
  };

  /// Throws [PtFixtureException] naming the malformed field.
  factory PtBaseline.fromJson(Object? json) {
    if (json is! Map) {
      throw const PtFixtureException('expected a JSON object.');
    }
    if (json['schema'] != schema) {
      throw PtFixtureException(
        '`schema` is ${jsonEncode(json['schema'])}, expected $schema.',
      );
    }
    final listed = json['groups'];
    if (listed is! Map) {
      throw const PtFixtureException(
        '`groups` must be an object keyed by `deviceClass/mode`.',
      );
    }
    final overall = json['overall'];
    if (overall is! Map) {
      throw const PtFixtureException(
        '`overall` must be an object with `total`, `pass` and `strictPass`.',
      );
    }
    final groups = <String, PtBaselineCount>{};
    for (final MapEntry(:key, :value) in listed.entries) {
      final name = '$key';
      if (value is! Map) {
        throw PtFixtureException(
          'groups["$name"] must be an object with `total`, `pass` and '
          '`strictPass`.',
        );
      }
      groups[name] = PtBaselineCount.fromJson(value, 'groups["$name"]');
    }
    return PtBaseline(
      generatedAt: _stringField(json, 'generatedAt'),
      appVersion: _stringField(json, 'appVersion'),
      groups: groups,
      overall: PtBaselineCount.fromJson(overall, '`overall`'),
    );
  }

  static String _stringField(Map<dynamic, dynamic> json, String key) {
    final value = json[key];
    return value is String ? value : '';
  }

  /// Reads `baseline.json`. Throws [PtFixtureException] naming the file and
  /// the field when it cannot be used.
  static PtBaseline read(File file) {
    try {
      return PtBaseline.fromJson(jsonDecode(file.readAsStringSync()));
    } on FileSystemException catch (error) {
      final reason = error.osError?.message ?? error.message;
      throw PtFixtureException('${file.path}: could not be read ($reason).');
    } on FormatException catch (error) {
      throw PtFixtureException(
        '${file.path}: is not valid JSON (${error.message}).',
      );
    }
  }

  static void write(File file, PtBaseline baseline) {
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(baseline.toJson())}\n',
    );
  }
}

/// What the parity gate decided when a report was held against the baseline.
class PtRatchetVerdict {
  /// The groups whose pass count is lower than recorded, in name order.
  final List<PtGroupScore> regressed;

  /// The groups on disk that the baseline has no entry for, in name order.
  final List<PtGroupScore> unbaselined;

  /// The baseline groups that recorded passes but have no entry on disk any
  /// more, in name order.
  final List<MapEntry<String, PtBaselineCount>> vanished;

  const PtRatchetVerdict({
    required this.regressed,
    required this.unbaselined,
    required this.vanished,
  });

  bool get ok => regressed.isEmpty && unbaselined.isEmpty && vanished.isEmpty;
}

/// Holds [report] against [baseline]. A group may hold or gain passes, never
/// lose one; a group that is new on disk must be recorded first.
PtRatchetVerdict judgePtParity(PtParityReport report, PtBaseline baseline) {
  final regressed = <PtGroupScore>[];
  final unbaselined = <PtGroupScore>[];
  for (final score in report.groups) {
    final recorded = baseline.groups[score.group];
    if (recorded == null) {
      unbaselined.add(score);
    } else if (score.pass < recorded.pass) {
      regressed.add(score);
    }
  }
  final vanished = [
    for (final MapEntry(:key, :value) in baseline.groups.entries)
      if (value.pass > 0 && report.group(key) == null) MapEntry(key, value),
  ];
  return PtRatchetVerdict(
    regressed: regressed,
    unbaselined: unbaselined,
    vanished: vanished,
  );
}

/// The failure text of a gate that did not hold: per group, the commands that
/// fail today with a few lines of what each side printed.
String describePtRatchet(
  PtRatchetVerdict verdict,
  PtBaseline baseline, {
  required String baselinePath,
  int maxCommands = 8,
  int maxLines = 6,
}) {
  final out = StringBuffer();
  if (verdict.regressed.isNotEmpty) {
    out
      ..writeln(
        'Device CLI output matches Packet Tracer less often than the baseline '
        'allows. A group may hold or gain passes, never lose one.',
      )
      ..writeln(
        'Baseline: $baselinePath (generated ${baseline.generatedAt} for app '
        '${baseline.appVersion}).',
      )
      ..writeln(
        'The baseline stores counts, so each group below lists every command '
        'that fails today.',
      );
    for (final score in verdict.regressed) {
      final recorded = baseline.groups[score.group]!;
      out
        ..writeln()
        ..writeln(
          '${score.group}: pass ${score.pass} of ${score.total}, baseline '
          '${recorded.pass} of ${recorded.total} '
          '(strict ${score.strictPass}, baseline ${recorded.strictPass})',
        );
      _describeFailures(out, score.failures, maxCommands, maxLines);
    }
  }
  if (verdict.unbaselined.isNotEmpty || verdict.vanished.isNotEmpty) {
    if (out.isNotEmpty) out.writeln();
    for (final score in verdict.unbaselined) {
      out.writeln(
        '${score.group}: ${score.total} CLI '
        '${score.total == 1 ? 'entry' : 'entries'} on disk but no entry in '
        'baseline.json.',
      );
    }
    for (final MapEntry(:key, :value) in verdict.vanished) {
      out.writeln(
        '$key: baseline.json records ${value.pass} '
        '${value.pass == 1 ? 'pass' : 'passes'}, but no help, show or exec '
        'entry is on disk any more.',
      );
    }
    out.writeln(
      'Record the current fixture set and its scores: $ptBaselineToolCommand',
    );
  }
  return out.toString();
}

void _describeFailures(
  StringBuffer out,
  List<PtEntryResult> failures,
  int maxCommands,
  int maxLines,
) {
  for (final failure in failures.take(maxCommands)) {
    out.writeln(
      '  ${failure.id} [${failure.kind.name}] '
      'at [${failure.at.join(', ')}] ${failure.command}',
    );
    final error = failure.error;
    if (error != null) {
      out.writeln('    could not be replayed: $error');
      continue;
    }
    _describeLines(out, 'expected', failure.expected, maxLines);
    _describeLines(out, 'actual', failure.actual, maxLines);
  }
  if (failures.length > maxCommands) {
    final rest = failures.length - maxCommands;
    out.writeln(
      '  ... and $rest more failing ${rest == 1 ? 'command' : 'commands'} in this group.',
    );
  }
}

/// Lists up to [maxLines] lines behind a `|`, so leading whitespace and empty
/// lines stay visible. An output that printed nothing says so.
void _describeLines(
  StringBuffer out,
  String label,
  List<String> lines,
  int maxLines,
) {
  if (lines.isEmpty) {
    out.writeln('    $label (0 lines): nothing');
    return;
  }
  out.writeln(
    '    $label (${lines.length} ${lines.length == 1 ? 'line' : 'lines'}):',
  );
  for (final line in lines.take(maxLines)) {
    out.writeln('      |$line');
  }
  if (lines.length > maxLines) {
    out.writeln('      ... and ${lines.length - maxLines} more lines');
  }
}

/// The table the baseline tool prints: per group the passes of its total,
/// then the strict passes, and the overall score.
String ptScoreTable(PtParityReport report) {
  String row(String label, int total, int pass, int strictPass) {
    String fraction(int count) => '${count.toString().padLeft(4)}/$total';
    String percentage(int count) => total == 0
        ? '    -'
        : '${(100 * count / total).round().toString().padLeft(4)}%';
    return '${label.padRight(34)}'
        '${fraction(pass).padRight(12)}${percentage(pass).padRight(8)}'
        '${fraction(strictPass).padRight(12)}${percentage(strictPass)}';
  }

  final header = '${'Group'.padRight(34)}${'Pass'.padRight(20)}Strict';
  final lines = [
    header,
    for (final score in report.groups)
      row(score.group, score.total, score.pass, score.strictPass),
  ];
  if (report.groups.isNotEmpty) lines.add('-' * header.length);
  lines.add(row('OVERALL', report.total, report.pass, report.strictPass));
  return lines.join('\n');
}

// --- Small JSON readers ----------------------------------------------------

String ptJsonText(Map<dynamic, dynamic> json, String key, String where) {
  final value = json[key];
  if (value is String) return value;
  throw PtFixtureException(
    '$where: `$key` must be a string, found ${ptDescribeJson(value)}.',
  );
}

int ptJsonInt(Map<dynamic, dynamic> json, String key, String where) {
  final value = json[key];
  if (value is int) return value;
  throw PtFixtureException(
    '$where: `$key` must be an integer, found ${ptDescribeJson(value)}.',
  );
}

bool ptJsonBool(Map<dynamic, dynamic> json, String key, String where) {
  final value = json[key];
  if (value is bool) return value;
  throw PtFixtureException(
    '$where: `$key` must be a boolean, found ${ptDescribeJson(value)}.',
  );
}

List<String> ptJsonTextList(
  Map<dynamic, dynamic> json,
  String key,
  String where,
) {
  final value = json[key];
  if (ptIsTextList(value)) return List<String>.from(value as List);
  throw PtFixtureException(
    '$where: `$key` must be a list of strings, found ${ptDescribeJson(value)}.',
  );
}

// --- Version and date ------------------------------------------------------

/// The date part of [time] in UTC, `YYYY-MM-DD`.
String ptUtcDate(DateTime time) {
  final utc = time.toUtc();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${utc.year.toString().padLeft(4, '0')}-'
      '${two(utc.month)}-${two(utc.day)}';
}

/// The app's `version:` line from `pubspec.yaml` (`1.3.1+8`).
String ptAppVersion(File pubspec) {
  final text = pubspec.readAsStringSync();
  final match = RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(text);
  if (match == null) {
    throw PtFixtureException(
      '${pubspec.path}: has no `version:` line to read the app version from.',
    );
  }
  return match.group(1)!.replaceAll(RegExp("['\"]"), '');
}
