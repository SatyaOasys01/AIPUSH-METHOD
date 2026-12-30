import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/gestures.dart';

import '../api.dart';
import '../format.dart';
import '../session.dart';
import '../widgets.dart';
import 'sources.dart';
import 'tender_detail.dart';
import 'tenders.dart';

class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key, this.tenderCode});

  /// When set, every question is about this tender.
  final String? tenderCode;

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  final TextEditingController _text = TextEditingController();
  final ScrollController _scroll = ScrollController();
  String? _conversation;
  List<Json> _messages = const [];
  bool _busy = false;
  bool? _connected;
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_settings());
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _settings() async {
    try {
      final data = await SessionScope.read(context).api.get('/assistant/settings') as Json;
      if (mounted) setState(() => _connected = data['connected'] == true);
    } on ApiException {
      // The note about Gemini is only information; questions report their own problems.
    }
  }

  List<String> get _starters {
    final code = widget.tenderCode;
    return code == null
        ? const [
            'Show new tenders in Gujarat and prepare the list',
            'Which open tender should we bid for first?',
            'Which of our certificates are missing or expired?',
            'What closes in the next 7 days?',
          ]
        : ['Are we eligible for $code?', 'Prepare the bid pack for $code', 'What are the EMD and payment terms?', 'What should we do first?'];
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!_scroll.hasClients) return;
    unawaited(_scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut));
  });

  void _new() => setState(() {
    _turn++;
    _conversation = null;
    _messages = const [];
    _busy = false;
  });

  Future<void> _ask(String question) async {
    final q = question.trim();
    if (q.isEmpty || _busy) return;
    final turn = ++_turn;
    final before = _messages;
    _text.clear();
    setState(() {
      _busy = true;
      _messages = [...before, {'id': 'mine-$turn', 'role': 'USER', 'text': q}];
    });
    _toEnd();
    try {
      final answer =
          await SessionScope.read(context).api.send('POST', '/assistant/ask', {
                'message': q,
                'conversation_id': _conversation,
                'tender_code': widget.tenderCode,
              }, const Duration(minutes: 3))
              as Json;
      if (!mounted || turn != _turn) return;
      setState(() {
        _conversation = answer['conversation_id'] as String;
        _messages = [..._messages, answer['message'] as Json];
        _busy = false;
      });
      _toEnd();
    } on ApiException catch (e) {
      if (!mounted || turn != _turn) return;
      setState(() {
        _busy = false;
        _messages = before;
      });
      _text.text = q;
      if (e.status != 401) await showProblem(context, e.message);
    }
  }

  Future<void> _history() async {
    final picked = await Navigator.of(context).push<String>(CupertinoPageRoute<String>(builder: (_) => _HistoryPage(current: _conversation, onDeleted: _new)));
    if (picked == null || !mounted) return;
    final turn = ++_turn;
    await act(context, () async {
      final data = await SessionScope.read(context).api.get('/assistant/conversations/$picked') as Json;
      if (!mounted || turn != _turn) return;
      setState(() {
        _conversation = picked;
        _messages = List<Json>.from(data['messages'] as List);
        _busy = false;
      });
      _toEnd();
    });
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    backgroundColor: CupertinoColors.systemGroupedBackground,
    navigationBar: CupertinoNavigationBar(
      leading: widget.tenderCode == null
          ? CupertinoButton(padding: EdgeInsets.zero, onPressed: _history, child: const Icon(CupertinoIcons.clock, semanticLabel: 'Earlier conversations'))
          : null,
      middle: Text(widget.tenderCode ?? 'Ask the assistant'),
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: _messages.isEmpty ? null : _new,
        child: const Icon(CupertinoIcons.square_pencil, semanticLabel: 'New conversation'),
      ),
    ),
    child: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                if (_connected == false) const Note('Gemini is not connected, so answers are basic look-ups in your records.', tone: Tone.plain),
                if (_messages.isEmpty)
                  Group(
                    title: 'What do you need?',
                    children: [
                      for (final s in _starters) RowTile(onTap: () => _ask(s), child: Text(s, style: context.body)),
                    ],
                  ),
                for (final m in _messages) m['role'] == 'USER' ? _Mine('${m['text']}') : _Answer(m),
                if (_busy)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                    child: Row(
                      children: [
                        const CupertinoActivityIndicator(),
                        const SizedBox(width: 10),
                        Expanded(child: Text('Looking through your records…', style: context.small)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          _Composer(controller: _text, busy: _busy, onSend: () => _ask(_text.text)),
        ],
      ),
    ),
  );
}

class _Composer extends StatelessWidget {
  const _Composer({required this.controller, required this.busy, required this.onSend});

  final TextEditingController controller;
  final bool busy;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Semantics(
            label: 'Your question',
            child: CupertinoTextField(
              controller: controller,
              placeholder: 'New CCTV tenders in Gujarat',
              minLines: 1,
              maxLines: 5,
              maxLength: 4000,
              textCapitalization: TextCapitalization.sentences,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              style: context.body,
              decoration: BoxDecoration(
                color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context),
                borderRadius: BorderRadius.circular(21),
                border: Border.all(color: CupertinoColors.separator.resolveFrom(context)),
              ),
            ),
          ),
        ),
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => CupertinoButton(
            padding: EdgeInsets.zero,
            minimumSize: const Size(48, 44),
            onPressed: busy || controller.text.trim().isEmpty ? null : onSend,
            child: const Icon(CupertinoIcons.arrow_up_circle_fill, size: 34, semanticLabel: 'Send'),
          ),
        ),
      ],
    ),
  );
}

class _Mine extends StatelessWidget {
  const _Mine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(56, 16, 16, 0),
    child: Align(
      alignment: Alignment.centerRight,
      child: DecoratedBox(
        decoration: BoxDecoration(color: context.accentColor, borderRadius: BorderRadius.circular(18)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(text, style: context.body.copyWith(color: onAccent.resolveFrom(context))),
        ),
      ),
    ),
  );
}

class _Answer extends StatelessWidget {
  const _Answer(this.message);

  final Json message;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final tenders = List<Json>.from(m['tenders'] as List? ?? const []);
    if (m['mode'] == 'REFUSED') return Note('${m['text']}');
    final files = List<Json>.from(m['files'] as List? ?? const []);
    final actions = List<Json>.from(m['actions'] as List? ?? const []);
    final unconfirmed = List<dynamic>.from(m['unconfirmed'] as List? ?? const []);
    final query = m['web_query'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: RichAnswer('${m['text']}', tenders: {for (final t in tenders) '${t['tender_code']}': '${t['id']}'}),
        ),
        if (unconfirmed.isNotEmpty) Note('Not found in your records, so check before using: ${unconfirmed.join(', ')}', tone: Tone.bad),
        Group(
          children: [for (final t in tenders) TenderRow(t, onTap: () => push<void>(context, TenderDetailPage(id: t['id'] as String)))],
        ),
        Group(
          children: [
            for (final f in files) ActionRow('Open ${f['name']}', onPressed: () => shareFile(context, '/assistant/files/${f['id']}')),
            for (final a in actions) _action(context, a),
            if (query != null)
              ActionRow('Search Google for “$query”', onPressed: () => openLink(context, Uri.https('www.google.com', '/search', {'q': '$query'}))),
          ],
        ),
      ],
    );
  }

  Widget _action(BuildContext context, Json a) {
    final link = a['link'] as String?;
    return ActionRow(
      '${a['label']}',
      onPressed: () async {
        if (link == null) {
          await act(context, () async => SessionScope.read(context).api.send('${a['method']}', '${a['path']}'), done: '${a['done'] ?? 'Done'}');
        } else if (link.startsWith('#/tenders/')) {
          await push<void>(context, TenderDetailPage(id: link.substring('#/tenders/'.length)));
        } else {
          await push<void>(context, const SourcesPage());
        }
      },
    );
  }
}

/// Bold, bullets, links and tender IDs. Anything else is shown as plain text.
class RichAnswer extends StatefulWidget {
  const RichAnswer(this.text, {super.key, this.tenders = const {}});

  final String text;
  final Map<String, String> tenders;

  @override
  State<RichAnswer> createState() => _RichAnswerState();
}

class _RichAnswerState extends State<RichAnswer> {
  static final RegExp _pieces = RegExp(r'\*\*([^*]+)\*\*|\[([^\]]+)\]\((https?://[^\s)]+)\)|(https?://[^\s)\]>"]+)|(TND-\d+)');
  static final RegExp _bullet = RegExp(r'^\s*(?:[-*•]|(\d+)[.)])\s+(.*)$');
  final List<TapGestureRecognizer> _taps = [];

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  TextSpan _link(BuildContext context, String text, VoidCallback onTap) {
    final tap = TapGestureRecognizer()..onTap = onTap;
    _taps.add(tap);
    return TextSpan(
      text: text,
      recognizer: tap,
      style: TextStyle(color: context.accentColor, fontWeight: FontWeight.w600),
    );
  }

  List<InlineSpan> _inline(BuildContext context, String line) {
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in _pieces.allMatches(line)) {
      if (m.start > at) spans.add(TextSpan(text: line.substring(at, m.start)));
      at = m.end;
      final bold = m.group(1);
      final label = m.group(2);
      final url = m.group(3) ?? m.group(4);
      final code = m.group(5);
      if (bold != null) {
        spans.add(TextSpan(style: const TextStyle(fontWeight: FontWeight.w700), children: _inline(context, bold)));
      } else if (url != null) {
        final clean = url.replaceFirst(RegExp(r'[.,;:]+$'), '');
        spans.add(_link(context, label ?? clean, () => openLink(context, clean)));
        if (label == null && clean.length < url.length) spans.add(TextSpan(text: url.substring(clean.length)));
      } else {
        final id = widget.tenders[code];
        spans.add(id == null ? TextSpan(text: code) : _link(context, code!, () => push<void>(context, TenderDetailPage(id: id))));
      }
    }
    if (at < line.length) spans.add(TextSpan(text: line.substring(at)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final children = <Widget>[];
    for (final line in widget.text.split('\n')) {
      if (line.trim().isEmpty) continue;
      final m = _bullet.firstMatch(line);
      final content = Text.rich(TextSpan(children: _inline(context, m?.group(2) ?? line.replaceFirst(RegExp(r'^#+\s*'), ''))), style: context.body);
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: m == null
              ? content
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(padding: const EdgeInsets.only(right: 8), child: Text(m.group(1) == null ? '•' : '${m.group(1)}.', style: context.body)),
                    Expanded(child: content),
                  ],
                ),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }
}

class _HistoryPage extends StatelessWidget {
  const _HistoryPage({required this.current, required this.onDeleted});

  final String? current;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context) => DataPage<List<Json>>(
    title: 'Conversations',
    load: (api) async => List<Json>.from(await api.get('/assistant/conversations') as List),
    builder: (context, list, reload) => [
      if (list.isEmpty) const Blank('Your questions appear here. Only you can see them.', icon: CupertinoIcons.chat_bubble_2),
      Group(
        children: [
          for (final c in list)
            Row(
              children: [
                Expanded(
                  child: RowTile(
                    chevron: false,
                    onTap: () => Navigator.of(context).pop('${c['id']}'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${c['title']}', style: context.body, maxLines: 2, overflow: TextOverflow.ellipsis),
                        Text(when(c['updated_at']), style: context.small),
                      ],
                    ),
                  ),
                ),
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  minimumSize: const Size(44, 44),
                  onPressed: () async {
                    final yes = await confirm(context, title: 'Delete this conversation?', action: 'Delete', destructive: true);
                    if (!yes || !context.mounted) return;
                    await act(context, () async {
                      await SessionScope.read(context).api.send('DELETE', '/assistant/conversations/${c['id']}');
                      if (c['id'] == current) onDeleted();
                      await reload();
                    });
                  },
                  child: Icon(CupertinoIcons.trash, size: 20, color: context.tone(Tone.bad), semanticLabel: 'Delete ${c['title']}'),
                ),
              ],
            ),
        ],
      ),
    ],
  );
}
