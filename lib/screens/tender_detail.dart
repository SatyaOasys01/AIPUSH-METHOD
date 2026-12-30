import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../format.dart';
import '../session.dart';
import '../widgets.dart';
import 'assistant.dart';
import 'prebid.dart';

const List<String> _outcomes = ['MATCH', 'PARTIAL', 'NOT_MET', 'UNKNOWN', 'NOT_APPLICABLE'];
const Map<String, String> _summaryParts = {
  'scope': 'What they want to buy',
  'eligibility': 'Who can bid',
  'documents': 'Documents to submit',
  'money': 'EMD, tender fee and security',
  'dates': 'Important dates',
  'risks': 'Risky conditions',
};

List<Json> _rows(Object? value) => List<Json>.from(value as List? ?? const []);

class TenderDetailPage extends StatelessWidget {
  const TenderDetailPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => DataPage<Json>(
    title: 'Tender',
    load: (api) async => await api.get('/tenders/$id') as Json,
    trailing: (context, t, reload) => CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: () => _menu(context, t, reload),
      child: const Icon(CupertinoIcons.ellipsis_circle, semanticLabel: 'More actions'),
    ),
    builder: _build,
  );

  Future<void> _menu(BuildContext context, Json t, Reload reload) async {
    final session = SessionScope.read(context);
    final picked = await choose<String>(
      context,
      title: '${t['tender_code']}',
      options: {
        'ask': 'Ask about this tender',
        if (session.isManager) 'decision': 'Record decision',
        if (session.isBidder) 'assign': 'Assign to someone',
        if (session.isBidder) 'recheck': 'Check conditions again',
        'export': 'Share reconciliation (Excel)',
      },
    );
    if (picked == null || !context.mounted) return;
    switch (picked) {
      case 'ask':
        await push<void>(context, AssistantPage(tenderCode: t['tender_code'] as String));
      case 'decision':
        if (await pushTask(context, _DecisionForm(tender: t))) await reload();
      case 'assign':
        if (await pushTask(context, _AssignForm(tender: t))) await reload();
      case 'recheck':
        await act(context, () async {
          await session.api.post('/tenders/$id/recheck');
          await reload();
        }, done: 'Checked again');
      case 'export':
        await shareFile(context, '/tenders/$id/reconciliation.xlsx');
    }
  }

  List<Widget> _build(BuildContext context, Json t, Reload reload) {
    final session = SessionScope.of(context);
    final results = _rows(t['results']);
    final failed = results.where((r) => (r['criterion'] as Json)['mandatory'] == true && r['outcome'] == 'NOT_MET').length;
    final verdict = t['eligibility_verdict'];
    final headline = failed > 0
        ? 'Not eligible: ${plural(failed, 'mandatory condition')} not met'
        : switch (verdict) {
            'NEEDS_VERIFICATION' => 'A person needs to verify some conditions',
            'CRITERIA_MET' => 'All mandatory conditions read so far are met',
            _ => 'No eligibility conditions read yet',
          };
    final duplicate = t['possible_duplicate'] as Json?;
    final score = t['score'] as Json?;
    final decision = t['decision'];
    final description = '${t['description'] ?? ''}'.trim();

    return [
      if (t['is_synthetic'] == true) const Note('Test data created by the demo. This is not a real tender.'),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(header: true, child: Text('${t['title']}', style: context.headline.copyWith(fontSize: 22))),
            const SizedBox(height: 10),
            Tags([Tag.of(t['status']), if (decision != 'UNDECIDED') Tag.of(decision), Tag('Relevance ${pct(t['relevance'])}', Tone.plain)]),
          ],
        ),
      ),
      if (duplicate != null) ..._duplicate(context, session, duplicate, reload),
      Group(
        title: 'Eligibility',
        footer: t['match_percentage'] == null
            ? 'Upload the tender document so the conditions can be read.'
            : '${t['match_percentage']}% of conditions matched. For information only; it never outweighs a mandatory condition.',
        children: [
          RowTile(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tag.of(verdict),
                const SizedBox(height: 8),
                Text(headline, style: context.strong.copyWith(fontSize: 17)),
              ],
            ),
          ),
          for (final r in results) _condition(context, t, r, reload),
        ],
      ),
      Group(
        title: 'Dates and facts',
        children: [
          Fact('Submission', '${when(t['submission_deadline'])}${t['submission_deadline'] == null ? '' : ' (${closing(t['submission_deadline'])})'}'),
          Fact('Clarifications', when(t['clarification_deadline'])),
          Fact('Published', when(t['publication_date'])),
          Fact('Tender ID', '${t['tender_code']}', onTap: () => _copy(context, '${t['tender_code']}')),
          Fact('Reference', '${t['reference_number'] ?? t['global_tender_id'] ?? 'Not stated'}'),
          Fact('Department', '${t['organization'] ?? 'Not stated'}'),
          Fact('State', '${t['state'] ?? 'Not stated'}'),
          Fact('Category', '${t['category'] ?? 'Not stated'}'),
          Fact('Assigned to', '${t['assigned_to'] ?? 'Nobody'}'),
          if (decision != 'UNDECIDED') Fact('Decision', '${word(decision)}: ${t['decision_reason'] ?? ''}'),
        ],
      ),
      ..._summary(context, t),
      Group(
        title: 'Documents',
        children: [
          for (final d in _rows(t['documents']))
            RowTile(
              onTap: () => shareFile(context, '/documents/${d['id']}/file'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${d['filename']}', style: context.body.copyWith(color: context.accentColor)),
                  const SizedBox(height: 2),
                  Text('${word(d['kind'])}, added ${when(d['created_at'])}', style: context.small),
                  if (d['text_status'] != 'OK')
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Tag(d['text_status'] == 'NO_TEXT' ? 'Scan, no readable text' : 'Could not be read', Tone.bad),
                    ),
                ],
              ),
            ),
          if (_rows(t['documents']).isEmpty) RowTile(child: Text('No documents yet.', style: context.small)),
          if (session.isBidder) ActionRow('Add a document', onPressed: () => _upload(context, reload)),
        ],
      ),
      if (_rows(t['prebid']).isNotEmpty)
        Group(
          title: 'Pre-bid requests',
          children: [
            for (final p in _rows(t['prebid']))
              RowTile(
                onTap: () async {
                  await push<void>(context, PrebidDetailPage(id: p['id'] as String));
                  await reload();
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text('${p['subject']}', style: context.body), const SizedBox(height: 6), Tag.of(p['status'])],
                ),
              ),
          ],
        ),
      if (score != null)
        Group(
          title: 'Why it was selected',
          children: [RowTile(child: Text('${score['explanation'] ?? ''}', style: context.body))],
        ),
      Group(
        title: 'Where it was found',
        children: [
          for (final r in _rows(t['references']))
            RowTile(
              onTap: r['url'] == null ? null : () => openLink(context, r['url']),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${r['portal_name']}', style: context.body),
                  const SizedBox(height: 2),
                  Text('${r['url'] == null ? 'No link recorded' : 'Open official notice'} · ${when(r['first_seen_at'])}', style: context.small),
                ],
              ),
            ),
        ],
      ),
      Group(
        title: 'History',
        children: [
          for (final v in _rows(t['versions']))
            RowTile(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${word(v['change_type'])}, version ${v['version']}', style: context.strong),
                  for (final line in _changes(v['changes'])) Text(line, style: context.small),
                  Text('${when(v['created_at'])}, ${v['actor']}', style: context.small),
                ],
              ),
            ),
        ],
      ),
      if (description.isNotEmpty)
        Group(
          title: 'Notice text',
          children: [
            RowTile(child: Text(description, maxLines: 8, overflow: TextOverflow.ellipsis, style: context.body.copyWith(fontSize: 15))),
            ActionRow('Read all', onPressed: () => push<void>(context, _TextPage(description))),
          ],
        ),
    ];
  }

  static Iterable<String> _changes(Object? value) sync* {
    if (value is! Map) return;
    for (final e in value.entries) {
      final change = e.value;
      if (change is! Map) continue;
      if (e.key == 'description') {
        yield 'Description changed';
        continue;
      }
      final date = '${e.key}'.endsWith('deadline');
      String show(Object? v) => date ? when(v, none: 'nothing') : '${v ?? 'nothing'}';
      yield '${word(e.key)}: ${show(change['from'])} to ${show(change['to'])}';
    }
  }

  List<Widget> _duplicate(BuildContext context, Session session, Json other, Reload reload) => [
    Note(
      'This may be the same procurement as ${other['tender_code']}: ${other['title']}',
      action: 'Open ${other['tender_code']}',
      onAction: () => push<void>(context, TenderDetailPage(id: other['id'] as String)),
    ),
    if (session.isBidder)
      Group(
        children: [
          ActionRow(
            'Same tender, merge',
            onPressed: () async {
              final yes = await confirm(context, title: 'Merge into ${other['tender_code']}?', text: 'Sources and documents move across.', action: 'Merge');
              if (!yes || !context.mounted) return;
              final navigator = Navigator.of(context);
              final merged = await act(context, () async => session.api.post('/tenders/$id/duplicate?same=true'), done: 'Merged');
              if (merged) {
                await navigator.pushReplacement<void, void>(CupertinoPageRoute<void>(builder: (_) => TenderDetailPage(id: other['id'] as String)));
              }
            },
          ),
          ActionRow(
            'Different tender',
            onPressed: () async {
              await act(context, () async {
                await session.api.post('/tenders/$id/duplicate?same=false');
                await reload();
              }, done: 'Kept separate');
            },
          ),
        ],
      ),
  ];

  Widget _condition(BuildContext context, Json t, Json r, Reload reload) {
    final criterion = r['criterion'] as Json;
    return RowTile(
      onTap: () async {
        await push<void>(context, _ConditionPage(tender: t, result: r));
        await reload();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${r['required_qualification']}', style: context.body),
          if (r['gap'] != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text('${r['gap']}', style: context.small)),
          const SizedBox(height: 7),
          Tags([Tag.of(r['outcome']), Tag(criterion['mandatory'] == true ? 'Mandatory' : 'Optional', Tone.plain)]),
        ],
      ),
    );
  }

  List<Widget> _summary(BuildContext context, Json t) {
    final s = t['ai_summary'] as Json?;
    if (s == null || s['one_line'] == null) {
      return [if (t['summary_pending'] == true && _rows(t['documents']).isNotEmpty) const Note('The documents are waiting to be read by Gemini.', tone: Tone.plain)];
    }
    final files = List<String>.from(s['files'] as List? ?? const []).join(', ');
    return [
      Group(
        title: 'Summary of the documents',
        footer: 'Draft by AI from $files. Check it in the original before bidding.${s['partial'] == true ? ' Some pages were not read.' : ''}',
        children: [
          RowTile(child: Text('${s['one_line']}', style: context.strong)),
          for (final part in _summaryParts.entries)
            RowTile(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(part.value, style: context.strong),
                  if (_rows(s[part.key]).isEmpty) Text('Not found in the documents.', style: context.small),
                  for (final p in _rows(s[part.key]))
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text('• ${p['point']}${p['clause'] == null ? '' : ' (${p['clause']})'}', style: context.body.copyWith(fontSize: 15)),
                    ),
                ],
              ),
            ),
        ],
      ),
    ];
  }

  Future<void> _copy(BuildContext context, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) showDone(context, 'Copied');
  }

  Future<void> _upload(BuildContext context, Reload reload) async {
    final kind = await choose<String>(context, title: 'What are you adding?', options: const {'TENDER': 'Tender document', 'CORRIGENDUM': 'Official corrigendum'});
    if (kind == null) return;
    const types = XTypeGroup(
      label: 'Documents',
      extensions: ['pdf', 'docx', 'txt'],
      uniformTypeIdentifiers: ['com.adobe.pdf', 'org.openxmlformats.wordprocessingml.document', 'public.plain-text'],
    );
    XFile? file;
    try {
      file = await openFile(acceptedTypeGroups: const [types]);
    } on PlatformException {
      if (context.mounted) await showProblem(context, 'The file could not be opened.');
      return;
    }
    final picked = file;
    if (picked == null || !context.mounted) return;
    await act(context, () async {
      final api = SessionScope.read(context).api;
      await api.upload('/tenders/$id/documents', filename: picked.name, bytes: await picked.readAsBytes(), fields: {'kind': kind});
      await reload();
    }, done: 'Document added and read');
  }
}

class _TextPage extends StatelessWidget {
  const _TextPage(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    navigationBar: const CupertinoNavigationBar(middle: Text('Notice text')),
    child: SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: Text(text, style: context.body))),
  );
}

/// Everything about one condition, and what can be done about it.
class _ConditionPage extends StatefulWidget {
  const _ConditionPage({required this.tender, required this.result});

  final Json tender;
  final Json result;

  @override
  State<_ConditionPage> createState() => _ConditionPageState();
}

class _ConditionPageState extends State<_ConditionPage> {
  late bool _drafted = _rows(widget.tender['prebid']).any((p) => p['criterion_id'] == widget.result['criterion_id']);

  bool get _canAsk =>
      widget.result['relaxable'] == true &&
      widget.result['evidence_validity'] != 'EXPIRED' &&
      !const ['MATCH', 'NOT_APPLICABLE'].contains(widget.result['outcome']) &&
      !_drafted;

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final c = r['criterion'] as Json;
    final session = SessionScope.of(context);
    final evidence = _rows(r['evidence']);
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      navigationBar: const CupertinoNavigationBar(middle: Text('Condition')),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 28),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${r['required_qualification']}', style: context.headline),
                  const SizedBox(height: 10),
                  Tags([Tag.of(r['outcome']), Tag(c['mandatory'] == true ? 'Mandatory' : 'Optional', Tone.plain)]),
                ],
              ),
            ),
            Group(
              title: 'In the tender',
              footer: '${r['document']}${c['amendment_reference'] == null ? '' : '. ${c['amendment_reference']}'}',
              children: [
                RowTile(child: Text('${c['clause_number'] == null ? '' : 'Clause ${c['clause_number']}. '}“${c['clause_text']}”', style: context.body)),
              ],
            ),
            Group(
              title: 'Company position',
              children: [
                RowTile(child: Text('${r['company_qualification'] ?? 'Nothing recorded'}', style: context.body)),
                for (final e in evidence)
                  Fact('Evidence', '${e['filename']}', onTap: session.canSeeEvidence ? () => shareFile(context, '/evidence/${e['id']}/file') : null),
                if (r['gap'] != null) Fact('Gap', '${r['gap']}'),
                if (r['proposed_action'] != null) Fact('Next step', '${r['proposed_action']}'),
                if (r['responsible'] != null) Fact('Responsible', '${r['responsible']}'),
                if (r['review_status'] != 'PENDING') Fact('Reviewed', '${word(r['review_status'])} by ${r['reviewed_by']}: ${r['review_note']}'),
              ],
            ),
            if (session.isBidder)
              Group(
                footer: session.isManager ? 'To correct or amend the condition itself, use AI-BTMS on the computer.' : null,
                children: [
                  ActionRow(
                    'Review this result',
                    onPressed: () async {
                      final navigator = Navigator.of(context);
                      if (await pushTask(context, _ReviewForm(result: r))) navigator.pop();
                    },
                  ),
                  if (_canAsk)
                    ActionRow(
                      'Draft pre-bid request',
                      onPressed: () async {
                        final ok = await act(context, () async => session.api.post('/results/${r['id']}/prebid'), done: 'Draft created under Pre-bid');
                        if (ok && mounted) setState(() => _drafted = true);
                      },
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ReviewForm extends StatefulWidget {
  const _ReviewForm({required this.result});

  final Json result;

  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  late String _outcome = widget.result['outcome'] as String;
  final TextEditingController _note = TextEditingController();
  late final TextEditingController _who = TextEditingController(text: '${widget.result['responsible'] ?? ''}');

  @override
  void dispose() {
    _note.dispose();
    _who.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locked = (widget.result['criterion'] as Json)['mandatory'] == true && widget.result['system_outcome'] == 'NOT_MET';
    return FormPage(
      title: 'Review',
      save: 'Save',
      done: 'Review saved',
      onSave: () async {
        if (_note.text.trim().length < 5) throw const ApiException('Write what you checked.', status: 422);
        await SessionScope.read(context).api.post('/results/${widget.result['id']}/review', {
          'outcome': _outcome,
          'note': _note.text.trim(),
          if (_who.text.trim().isNotEmpty) 'responsible': _who.text.trim(),
        });
      },
      children: [
        if (locked) const Note('This mandatory condition can\'t be overridden here. Upload new evidence, or record the official amendment.'),
        Group(
          children: [
            PickRow(label: 'Your finding', value: _outcome, options: {for (final o in _outcomes) o: word(o)}, onChanged: (v) => setState(() => _outcome = v)),
          ],
        ),
        Field(label: 'What did you check?', controller: _note, lines: 3),
        Field(label: 'Responsible person (optional)', controller: _who, capitals: TextCapitalization.words),
      ],
    );
  }
}

class _DecisionForm extends StatefulWidget {
  const _DecisionForm({required this.tender});

  final Json tender;

  @override
  State<_DecisionForm> createState() => _DecisionFormState();
}

class _DecisionFormState extends State<_DecisionForm> {
  late String _decision = widget.tender['decision'] == 'UNDECIDED' ? 'BID' : widget.tender['decision'] as String;
  late final TextEditingController _reason = TextEditingController(text: '${widget.tender['decision_reason'] ?? ''}');

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Decision',
    save: 'Save',
    done: 'Decision saved',
    onSave: () async {
      await SessionScope.read(context).api.send('PATCH', '/tenders/${widget.tender['id']}', {'decision': _decision, 'decision_reason': _reason.text.trim()});
    },
    children: [
      Group(
        footer: 'No bid stops the alerts and keeps the record.',
        children: [
          PickRow(
            label: 'Decision',
            value: _decision,
            options: const {'BID': 'Bid', 'NO_BID': 'No bid', 'UNDECIDED': 'Undecided'},
            onChanged: (v) => setState(() => _decision = v),
          ),
        ],
      ),
      Field(label: 'Reason', controller: _reason, lines: 3),
    ],
  );
}

class _AssignForm extends StatefulWidget {
  const _AssignForm({required this.tender});

  final Json tender;

  @override
  State<_AssignForm> createState() => _AssignFormState();
}

class _AssignFormState extends State<_AssignForm> {
  late final TextEditingController _who = TextEditingController(text: '${widget.tender['assigned_to'] ?? ''}');

  @override
  void dispose() {
    _who.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Assign',
    save: 'Save',
    done: 'Saved',
    onSave: () async {
      await SessionScope.read(context).api.send('PATCH', '/tenders/${widget.tender['id']}', {'assigned_to': _who.text.trim()});
    },
    children: [
      Field(label: 'Name or email', controller: _who, placeholder: 'Leave empty for nobody', capitals: TextCapitalization.words),
      Group(children: [ActionRow('Assign to me', onPressed: () async => _who.text = SessionScope.read(context).userEmail)]),
    ],
  );
}
