import '../l10n/localized_label.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_message.dart';

/// The in-conversation search sheet: a field, the hits, nothing else.
///
/// Hits match message text only - tool cards and attachments are not prose
/// to search - and each hit shows the line it was found on, so picking the
/// right one is a reading decision, not a guess between timestamps.
class ConversationSearch extends StatefulWidget {
  final List<ChatMessage> messages;
  final ValueChanged<ChatMessage> onOpen;

  /// Bookmarks are optional and local to this conversation and device.
  final String conversationId;

  /// Formats a stored timestamp for the hit subtitle. Passed in so this leaf
  /// widget does not depend on the chat screen's formatter.
  final String Function(String createdAt) stamp;

  const ConversationSearch({
    super.key,
    required this.messages,
    required this.onOpen,
    required this.stamp,
    this.conversationId = '',
  });

  @override
  State<ConversationSearch> createState() => _ConversationSearchState();
}

class _ConversationSearchState extends State<ConversationSearch> {
  final _field = TextEditingController();

  final _scroll = ScrollController();
  final _keys = Expando<String>();
  SharedPreferences? _prefs;
  Set<String> _bookmarks = {};
  bool _bookmarksOnly = false;
  bool _savingBookmark = false;

  String get _key => 'netbuilder.chat.bookmarks.v1.${widget.conversationId}';

  @override
  void initState() {
    super.initState();
    if (widget.conversationId.isNotEmpty) _loadBookmarks();
  }

  Future<void> _loadBookmarks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = (prefs.getStringList(_key) ?? []).toSet();
      if (mounted) {
        setState(() {
          _prefs = prefs;
          _bookmarks = saved;
        });
      }
    } catch (_) {
      // Search remains usable when local preferences are unavailable.
    }
  }

  bool _isBookmarked(ChatMessage message) =>
      message.id != null && _bookmarks.contains(message.id.toString());

  Future<void> _toggleBookmark(ChatMessage message) async {
    final prefs = _prefs;
    final id = message.id?.toString();
    if (prefs == null || id == null || _savingBookmark) return;
    final next = {..._bookmarks};
    if (!next.remove(id)) next.add(id);
    setState(() => _savingBookmark = true);
    try {
      if (!await prefs.setStringList(_key, next.toList())) {
        throw StateError('Could not save bookmark');
      }
      if (mounted) setState(() => _bookmarks = next);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: LocalizedLabel(
              'Could not save the bookmark on this device.',
              'تعذّر حفظ الإشارة المرجعية على الجهاز.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingBookmark = false);
    }
  }

  static final _spaces = RegExp(r'\s+');
  static final _marks = RegExp(r'[\u0640\u064b-\u0652\u0670]');
  static final _digits = RegExp(r'[\u0660-\u0669\u06f0-\u06f9]');
  static String _flat(String s) => s.replaceAll(_spaces, ' ').trim();
  static String _fold(String s) =>
      s.toLowerCase().replaceAll(_marks, '').replaceAllMapped(_digits, (m) {
        final n = m[0]!.codeUnitAt(0);
        return (n - (n >= 0x06f0 ? 0x06f0 : 0x0660)).toString();
      });

  @override
  void dispose() {
    _scroll.dispose();
    _field.dispose();
    super.dispose();
  }

  /// The turns whose text contains the query, oldest first. An empty query
  /// matches nothing: an empty hit list is the honest answer to an empty box.
  List<ChatMessage> matches(List<ChatMessage> messages, String query) {
    final needle = _fold(_flat(query));
    if (needle.isEmpty && !_bookmarksOnly) return const [];
    return [
      for (final message in messages)
        if ((!_bookmarksOnly || _isBookmarked(message)) &&
            (_keys[message] ??= _fold(_flat(message.text))).contains(needle))
          message,
    ];
  }

  // Return original glyphs, not the folded key. Map through graphemes so
  // dropped vowel marks or multi-unit glyphs cannot shift or split the hit.
  String snippet(ChatMessage message, String needle) {
    final flat = _flat(message.text);
    final chars = flat.characters;
    if (chars.take(121).length <= 120) return flat;
    final at = _keys[message]!.indexOf(needle);
    var offset = 0, first = 0, last = 0, i = 0;
    for (final ch in chars) {
      final next = offset + _fold(ch).length;
      if (offset <= at && at < next) first = i;
      if (next >= at + needle.length) {
        last = i + 1;
        break;
      }
      offset = next;
      i++;
    }
    final start = first > 20 ? first - 20 : 0;
    final cap = last + 60 - start;
    final cut = chars.skip(start).take(cap + 1);
    return '${start > 0 ? '...' : ''}${cut.take(cap)}${cut.length > cap ? '...' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hits = matches(widget.messages, _field.text);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextField(
                  controller: _field,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) {
                    if (_scroll.hasClients) _scroll.jumpTo(0);
                    setState(() {});
                  },
                  onSubmitted: (_) {
                    // Enter opens the first hit: a search field that needs a
                    // second, precise tap to reach the obvious answer is a
                    // keyboard dead end.
                    final hits = matches(widget.messages, _field.text);
                    if (hits.isNotEmpty) widget.onOpen(hits.first);
                  },
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search, size: 20),
                    hint: LocalizedLabel(
                      'Search this conversation',
                      'البحث في المحادثة',
                    ),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              if (_prefs != null && widget.messages.any((m) => m.id != null))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilterChip(
                      label: const LocalizedLabel(
                        'Bookmarked turns',
                        'الرسائل المحفوظة',
                      ),
                      avatar: const Icon(Icons.bookmark_outline, size: 17),
                      selected: _bookmarksOnly,
                      onSelected: (value) {
                        if (_scroll.hasClients) _scroll.jumpTo(0);
                        setState(() => _bookmarksOnly = value);
                      },
                    ),
                  ),
                ),
              const Divider(height: 1),
              if (hits.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _bookmarksOnly
                        ? (_field.text.trim().isEmpty
                              ? 'No bookmarked turns in this conversation.'
                              : 'No bookmarked turns match that.')
                        : _field.text.trim().isEmpty
                        ? 'Type to search the messages in this conversation.'
                        : 'No messages in this conversation match that.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      '${hits.length} ${hits.length == 1 ? 'match' : 'matches'}',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    controller: _scroll,
                    itemCount: hits.length,
                    itemBuilder: (_, index) {
                      final message = hits[index];
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          message.isUser
                              ? Icons.person_outline
                              : Icons.auto_awesome,
                          size: 18,
                        ),
                        title: Text(
                          snippet(message, _fold(_flat(_field.text))),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${message.isUser ? 'You' : 'Assistant'}'
                          '${widget.stamp(message.createdAt).isEmpty ? '' : ' - ${widget.stamp(message.createdAt)}'}',
                          style: theme.textTheme.labelSmall,
                        ),
                        trailing: _prefs == null || message.id == null
                            ? null
                            : IconButton(
                                tooltip: _isBookmarked(message)
                                    ? 'Remove turn bookmark'
                                    : 'Bookmark turn',
                                onPressed: _savingBookmark
                                    ? null
                                    : () => _toggleBookmark(message),
                                icon: Icon(
                                  _isBookmarked(message)
                                      ? Icons.bookmark
                                      : Icons.bookmark_border,
                                ),
                              ),
                        onTap: () => widget.onOpen(message),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
