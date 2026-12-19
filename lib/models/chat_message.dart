import 'dart:convert';

import '../services/human_language.dart';
import 'network_intent.dart';

/// Source identity and observation limits, never authority to change a project.
/// [contentHash] is SHA-256 of the original attachment bytes, not its file path
/// or OCR text. Missing metadata on older sessions stays unknown. A page,
/// region or confidence is present only when the reader actually supplied it.
class AttachmentSource {
  final String attachmentId;
  final String contentHash;
  final String name;
  final String mimeType;
  final String location;
  final int? page;
  final String? region;
  final double? confidence;
  final String uncertainty;
  final bool incomplete;

  const AttachmentSource({
    this.attachmentId = '',
    this.contentHash = '',
    this.name = '',
    this.mimeType = '',
    this.location = '',
    this.page,
    this.region,
    this.confidence,
    this.uncertainty = 'unknown',
    this.incomplete = true,
  });

  bool get hasContentIdentity =>
      attachmentId.isNotEmpty &&
      RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(contentHash);

  Map<String, dynamic> toMap() => {
    'attachmentId': attachmentId,
    'contentHash': contentHash,
    if (name.isNotEmpty) 'name': NetworkIntent.redactSecrets(name),
    if (mimeType.isNotEmpty) 'mimeType': mimeType,
    if (location.isNotEmpty) 'location': NetworkIntent.redactSecrets(location),
    if (page != null) 'page': page,
    if (region != null) 'region': NetworkIntent.redactSecrets(region!),
    if (confidence != null) 'confidence': confidence,
    'uncertainty': NetworkIntent.redactSecrets(uncertainty),
    'incomplete': incomplete,
  };

  factory AttachmentSource.fromMap(Map<String, dynamic> map) {
    final page = map['page'];
    final confidence = map['confidence'];
    if (page != null && (page is! int || page < 1)) {
      throw const FormatException(
        'Attachment page must be a positive integer.',
      );
    }
    if (confidence != null &&
        (confidence is! num ||
            !confidence.isFinite ||
            confidence < 0 ||
            confidence > 1)) {
      throw const FormatException(
        'Attachment confidence must be between 0 and 1.',
      );
    }
    return AttachmentSource(
      attachmentId: (map['attachmentId'] ?? '').toString(),
      contentHash: (map['contentHash'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      mimeType: (map['mimeType'] ?? '').toString(),
      location: (map['location'] ?? '').toString(),
      page: page as int?,
      region: map['region']?.toString(),
      confidence: (confidence as num?)?.toDouble(),
      uncertainty: (map['uncertainty'] ?? 'unknown').toString(),
      incomplete: map['incomplete'] is bool ? map['incomplete'] as bool : true,
    );
  }

  AttachmentSource copyWith({
    String? attachmentId,
    String? contentHash,
    String? name,
    String? mimeType,
    String? location,
    int? page,
    String? region,
    double? confidence,
    bool clearReaderPrecision = false,
    String? uncertainty,
    bool? incomplete,
  }) => AttachmentSource(
    attachmentId: attachmentId ?? this.attachmentId,
    contentHash: contentHash ?? this.contentHash,
    name: name ?? this.name,
    mimeType: mimeType ?? this.mimeType,
    location: location ?? this.location,
    page: page ?? this.page,
    region: clearReaderPrecision ? null : region ?? this.region,
    confidence: clearReaderPrecision ? null : confidence ?? this.confidence,
    uncertainty: uncertainty ?? this.uncertainty,
    incomplete: incomplete ?? this.incomplete,
  );
}

/// One attachment on a chat message.
///
/// Images live on disk (see [ChatService.persistImage]) and only the path is
/// stored in the database. Keeping multi-megabyte PNGs out of SQLite keeps
/// the memory DB small enough that the rest of the app stays fast, and the
/// path is what gets read back to build a Gemini `inlineData` part.
class ChatImage {
  final String path;
  final String name;
  final String mimeType;
  final int bytes;
  final AttachmentSource? source;

  const ChatImage({
    required this.path,
    required this.name,
    this.mimeType = 'image/png',
    this.bytes = 0,
    this.source,
  });

  Map<String, dynamic> toMap() => {
    'path': path,
    'name': name,
    'mimeType': mimeType,
    'bytes': bytes,
    if (source != null) 'source': source!.toMap(),
  };

  factory ChatImage.fromMap(Map<String, dynamic> m) => ChatImage(
    path: (m['path'] ?? '').toString(),
    name: (m['name'] ?? 'image').toString(),
    mimeType: (m['mimeType'] ?? 'image/png').toString(),
    bytes: (m['bytes'] as num?)?.toInt() ?? 0,
    source: m['source'] is Map
        ? AttachmentSource.fromMap(
            Map<String, dynamic>.from(m['source'] as Map),
          )
        : null,
  );

  ChatImage copyWith({AttachmentSource? source}) => ChatImage(
    path: path,
    name: name,
    mimeType: mimeType,
    bytes: bytes,
    source: source ?? this.source,
  );

  String get sizeLabel => bytes <= 0
      ? ''
      : bytes < 1024
      ? '${bytes}B'
      : '${(bytes / 1024).round()}KB';
}

/// A concrete, approvable thing the assistant proposed doing.
///
/// The model never executes anything. It returns these, the UI renders each
/// as a card with its own approve button, and only a click runs it - the same
/// gate [AnalyzeScreen] puts in front of suggested fixes. That keeps a bad
/// model answer from ever changing a device on its own.
class ChatAction {
  final String kind;
  final Map<String, dynamic> payload;
  final String summary;

  const ChatAction({
    required this.kind,
    required this.payload,
    this.summary = '',
  });

  static const supported = {
    'save_rule',
    'save_preference',
    'paste_cli',
    'config_pcs',
    'run_control',
    'open_project',
    // Read-only: runs the app's own validator on the current plan.
    'check_plan',
    // Offline capture work: no Packet Tracer, no window, no clicks.
    'pkt_scan',
    // Put a file the app already built into a folder the user can browse.
    'pkt_export',
    'pkt_fix',
    'pkt_undo',
    'pkt_generate',
    // Render the standing plan as a human build guide - no file, no engine.
    'build_guide',
    // Rewriting the file this conversation already produced, with a backup.
    'pkt_edit',
    // Hand a built file to the operating system (Packet Tracer takes it via
    // the .pkt association). Attached to every build answer on desktops.
    'pkt_open',
    // Show the drawing this plan would be built with, before Packet Tracer.
    'layout_preview',
    // A structured design-advice answer: recommendation highlighted, options
    // with their trade-offs, and a "Plan this" button when the advisor has a
    // plan-able sentence. Read-only - "Plan this" sends a normal chat turn
    // through the planner, so the advice itself still never edits the plan.
    'advice_card',
    // A network read from an attached picture (vision model or OCR), shown as
    // a draft card before the user sends it to the planner.
    'image_plan_card',
    // The conversation's design brief ("what I know so far / what's still
    // open"). Read-only: it shows the state the readiness gate uses, and it
    // persists so a reopened conversation still shows what was settled.
    'brief_card',
    'ledger',
    // Open the interactive visual packet-trace walkthrough on the topology canvas.
    'trace_path',
  };

  Map<String, dynamic> toMap() => {
    'kind': kind,
    'payload': payload,
    'summary': summary,
  };

  factory ChatAction.fromMap(Map<String, dynamic> m) => ChatAction(
    kind: (m['kind'] ?? '').toString(),
    payload: Map<String, dynamic>.from((m['payload'] as Map?) ?? const {}),
    summary: (m['summary'] ?? '').toString(),
  );

  /// Parse the model's `actions` array, dropping anything unsupported.
  ///
  /// Dropping is the safe direction: an unknown kind is a model invention,
  /// and silently ignoring it is better than inventing an executor for it.
  ///
  /// Two shapes are accepted: the model's own flat form ({"kind":"pkt_fix",
  /// "path":...}) and the nested form this class writes to the store
  /// ({"kind":"pkt_fix","payload":{...}}). Re-reading a saved action through
  /// the flat parser produced a payload of one key called "payload", so a
  /// repair card reopened after a restart lost the commands it was about to run.
  static List<ChatAction> parseList(dynamic raw) {
    if (raw is! List) return const [];
    final out = <ChatAction>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final kind = (entry['kind'] ?? '').toString().trim();
      if (!supported.contains(kind)) continue;
      final payload = <String, dynamic>{};
      final nested = entry['payload'];
      if (nested is Map) {
        nested.forEach((k, v) => payload[k.toString()] = v);
      }
      entry.forEach((k, v) {
        if (k == 'kind' || k == 'summary' || k == 'payload') return;
        payload[k.toString()] = v;
      });
      out.add(
        ChatAction(
          kind: kind,
          payload: payload,
          summary: (entry['summary'] ?? '').toString(),
        ),
      );
    }
    return out;
  }

  String get label {
    if (summary.isNotEmpty) return summary;
    switch (kind) {
      case 'save_rule':
        return 'Save a rule: ${payload['rule'] ?? ''}';
      case 'save_preference':
        return 'Remember ${payload['key'] ?? '?'} = ${payload['value'] ?? ''}';
      case 'paste_cli':
        final configs = (payload['configs'] as Map?) ?? const {};
        return 'Type CLI on ${HumanLanguage.count(configs.length, 'device')}: '
            '${configs.keys.join(', ')}';
      case 'config_pcs':
        final pcs = (payload['pcs'] as Map?) ?? const {};
        return 'Set desktop IPs on ${HumanLanguage.count(pcs.length, 'PC')}: '
            '${pcs.keys.join(', ')}';
      case 'run_control':
        return '${(payload['command'] ?? 'pause').toString().toUpperCase()} '
            'the autopilot';
      case 'open_project':
        return 'Open project ${payload['project'] ?? ''}';
      case 'pkt_scan':
        return 'Re-read ${payload['name'] ?? payload['path'] ?? 'the capture'} '
            '(read-only)';
      case 'pkt_export':
        return 'Save ${payload['name'] ?? 'the file'} to a folder you choose';
      case 'pkt_fix':
        return 'Create a repaired .pkt copy';
      case 'pkt_undo':
        return 'Undo the last repair';
      case 'pkt_generate':
        return 'Build the .pkt from the current plan';
      case 'build_guide':
        return 'Show step-by-step build instructions (no .pkt)';
      case 'trace_path':
        return 'Visualize packet path';
      case 'pkt_edit':
        return 'Edit ${payload['name'] ?? payload['path'] ?? 'the file'} in '
            'place (a backup is kept)';
      case 'pkt_open':
        return 'Open ${payload['name'] ?? 'the file'} in Packet Tracer';
      case 'advice_card':
        return 'Design advice: ${payload['topic'] ?? 'recommendation'}';
      case 'image_plan_card':
        return 'Build from image: '
            '${(payload['devices'] as List? ?? const []).length} devices';
      case 'brief_card':
        return 'Design brief: what I know so far';
      case 'layout_preview':
        return 'Preview the drawing this plan would be built with';
      case 'ledger':
        return 'Show the repair ledger';
      case 'check_plan':
        return 'Check the plan for errors (read-only)';
    }
    return kind;
  }

  /// True when approving this types commands or configuration into the live
  /// Packet Tracer simulator. Offline .pkt file operations never do that.
  bool get touchesPacketTracer =>
      kind == 'paste_cli' || kind == 'config_pcs' || kind == 'run_control';
}

/// One turn of the conversation, including any attachments and proposals.
class ChatMessage {
  final int? id;
  final String role; // 'user' | 'model' | 'system'
  final String text;
  final List<ChatImage> images;
  final List<ChatAction> actions;
  final List<String> executed;
  final String createdAt;

  /// Where this answer came from: "via Google Gemini (gemini-2.5-flash)", or
  /// "from the built-in planner - no API key". Stored with the turn so a
  /// reopened conversation still says which model answered it, instead of the
  /// user having to remember whether a key was set that day. Empty on user
  /// turns and on turns saved before this field existed.
  final String source;

  const ChatMessage({
    this.id,
    required this.role,
    required this.text,
    this.images = const [],
    this.actions = const [],
    this.executed = const [],
    this.createdAt = '',
    this.source = '',
  });

  bool get isUser => role == 'user';
  bool get isError => role == 'system';

  Map<String, dynamic> toMap() => {
    if (id != null) 'id': id,
    'role': role,
    'text': text,
    'imagesJson': jsonEncode(images.map((i) => i.toMap()).toList()),
    'actionsJson': jsonEncode(actions.map((a) => a.toMap()).toList()),
    'executedJson': jsonEncode(executed),
    'createdAt': createdAt,
    'source': source,
  };

  factory ChatMessage.fromMap(Map<String, dynamic> m) {
    List<ChatImage> images = const [];
    try {
      final raw = jsonDecode((m['imagesJson'] ?? '[]').toString());
      if (raw is List) {
        images = raw
            .whereType<Map>()
            .map((e) => ChatImage.fromMap(Map<String, dynamic>.from(e)))
            .where((i) => i.path.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    List<ChatAction> actions = const [];
    try {
      final raw = jsonDecode((m['actionsJson'] ?? '[]').toString());
      actions = ChatAction.parseList(raw);
    } catch (_) {}
    List<String> executed = const [];
    try {
      final raw = jsonDecode((m['executedJson'] ?? '[]').toString());
      if (raw is List) executed = raw.map((e) => e.toString()).toList();
    } catch (_) {}
    return ChatMessage(
      id: (m['id'] as num?)?.toInt(),
      role: (m['role'] ?? 'user').toString(),
      text: (m['text'] ?? '').toString(),
      images: images,
      actions: actions,
      executed: executed,
      createdAt: (m['createdAt'] ?? '').toString(),
      source: (m['source'] ?? '').toString(),
    );
  }

  ChatMessage copyWith({
    int? id,
    String? text,
    List<ChatImage>? images,
    List<ChatAction>? actions,
    List<String>? executed,
    String? source,
  }) => ChatMessage(
    id: id ?? this.id,
    role: role,
    text: text ?? this.text,
    images: images ?? this.images,
    actions: actions ?? this.actions,
    executed: executed ?? this.executed,
    createdAt: createdAt,
    source: source ?? this.source,
  );

  /// The turn as the Gemini API expects it, newest last.
  ///
  /// Only text goes here: attachments are attached separately as
  /// `inlineData` parts on the current user turn, because replaying every
  /// historical screenshot would blow the request size for no benefit.
  Map<String, dynamic> toGeminiTurn() => {
    'role': isUser ? 'user' : 'model',
    'parts': [
      {'text': text.isEmpty ? '(no text)' : text},
    ],
  };
}
