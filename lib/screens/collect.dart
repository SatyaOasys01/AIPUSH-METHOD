import 'package:cupertino_ui/cupertino_ui.dart';

import '../api.dart';
import '../format.dart';
import '../session.dart';
import '../widgets.dart';
import 'record_tender.dart';

const Map<String, String> _routes = {
  'AUTOMATIC': 'Read by the agent',
  'DAILY': 'Need a person every day',
  'WEEKLY': 'Need a person once a week',
  'CPPP': 'Expected in the CPPP lists',
  'NONE': 'Publish nothing, or repeat another row',
};

/// Today's portals that need a person.
class CollectPage extends StatelessWidget {
  const CollectPage({super.key});

  @override
  Widget build(BuildContext context) => DataPage<Json>(
    title: 'Daily collection',
    load: (api) async => await api.get('/collect') as Json,
    trailing: (context, d, reload) => CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: () => shareFile(context, '/collect/daily.xlsx'),
      child: const Icon(CupertinoIcons.square_arrow_up, semanticLabel: 'Share today\'s Excel file'),
    ),
    builder: (context, d, reload) {
      final due = List<Json>.from(d['due'] as List);
      final done = d['done'] as int;
      final counts = d['counts'] as Json;
      final left = due.length - done;
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(due.isEmpty ? 'No portals are listed yet' : (left == 0 ? 'Today\'s list is finished' : '$left to check today'), style: context.headline),
              const SizedBox(height: 4),
              Text('$done of ${due.length} done. To paste a whole tender table, use the computer.', style: context.small),
            ],
          ),
        ),
        Group(
          children: [
            for (final p in due)
              RowTile(
                onTap: () async {
                  await push<void>(context, _PortalPage(portal: p));
                  await reload();
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${p['name']}', style: context.body),
                    const SizedBox(height: 3),
                    Text(
                      '${p['state'] ?? 'Central'}, ${p['route'] == 'WEEKLY' ? 'once a week' : 'every day'} · last checked ${when(p['last_check'], time: false, none: 'never')}',
                      style: context.small,
                    ),
                    if (p['done'] != null) Padding(padding: const EdgeInsets.only(top: 7), child: _doneTag(p['done'] as Json)),
                  ],
                ),
              ),
          ],
        ),
        Group(
          title: 'How the portals are covered',
          children: [for (final r in _routes.entries) Fact(r.value, '${counts[r.key] ?? 0}')],
        ),
      ];
    },
  );
}

Widget _doneTag(Json done) {
  if (done['result'] == 'PROBLEM') return Tag('Problem: ${done['note']}', Tone.bad);
  final added = done['tenders_added'] as int? ?? 0;
  return Tag(added > 0 ? '${plural(added, 'tender')} added' : (done['result'] == 'FOUND' ? 'Updated' : 'Nothing new'), Tone.good);
}

class _PortalPage extends StatelessWidget {
  const _PortalPage({required this.portal});

  final Json portal;

  @override
  Widget build(BuildContext context) {
    final p = portal;
    final session = SessionScope.of(context);
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      navigationBar: const CupertinoNavigationBar(middle: Text('Portal')),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 28),
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 0), child: Text('${p['name']}', style: context.headline)),
            if (p['guide'] != null) Note('${p['guide']}', tone: Tone.plain),
            Group(
              children: [
                if (p['url'] != null) ActionRow('Open the portal', onPressed: () => openLink(context, p['url'])),
                if (session.isBidder)
                  ActionRow(
                    'Nothing new',
                    onPressed: () async {
                      final navigator = Navigator.of(context);
                      final ok = await act(context, () async => session.api.post('/collect/${p['id']}/check', {'result': 'NONE'}), done: 'Marked as checked');
                      if (ok) navigator.pop();
                    },
                  ),
                if (session.isBidder)
                  ActionRow('Record a tender by hand', onPressed: () => pushTask(context, RecordTenderForm(sourceId: '${p['id']}', state: p['state'] as String?))),
                if (session.isBidder)
                  ActionRow(
                    'Report a problem',
                    destructive: true,
                    onPressed: () async {
                      final navigator = Navigator.of(context);
                      if (await pushTask(context, _ProblemForm(portal: p))) navigator.pop();
                    },
                  ),
              ],
            ),
            Group(
              children: [
                Fact('Source ID', '${p['code']}'),
                Fact('State', '${p['state'] ?? 'Central'}'),
                Fact('Priority', word(p['priority'])),
                Fact('Last checked', when(p['last_check'], time: false, none: 'Never')),
                Fact('Why a person', '${p['why']}'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProblemForm extends StatefulWidget {
  const _ProblemForm({required this.portal});

  final Json portal;

  @override
  State<_ProblemForm> createState() => _ProblemFormState();
}

class _ProblemFormState extends State<_ProblemForm> {
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Problem',
    save: 'Save',
    done: 'Saved',
    onSave: () async {
      await SessionScope.read(context).api.post('/collect/${widget.portal['id']}/check', {'result': 'PROBLEM', 'note': _note.text.trim()});
    },
    children: [Field(label: 'What went wrong?', controller: _note, placeholder: 'The website did not open', lines: 3)],
  );
}
