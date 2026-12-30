import 'package:cupertino_ui/cupertino_ui.dart';

import '../api.dart';
import '../format.dart';
import '../session.dart';
import '../widgets.dart';
import 'collect.dart';
import 'prebid.dart';
import 'sources.dart';
import 'tender_detail.dart';
import 'tenders.dart';

class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key});

  Future<(Json, List<Json>)> _load(Api api) async {
    final results = await Future.wait<dynamic>([api.get('/overview'), api.get('/tenders?min_relevance=0.35&closing_within=15&limit=8')]);
    final soon = List<Json>.from((results[1] as Json)['items'] as List)
      ..sort((a, b) => '${a['submission_deadline']}'.compareTo('${b['submission_deadline']}'));
    return (results[0] as Json, soon);
  }

  @override
  Widget build(BuildContext context) => DataPage<(Json, List<Json>)>(
    title: 'Overview',
    large: true,
    load: _load,
    builder: (context, data, reload) {
      final (d, soon) = data;
      final session = SessionScope.of(context);
      final tenders = d['tenders'] as Json;
      final prebid = d['prebid'] as Json;
      final verdicts = d['verdicts'] as Json;
      final services = d['services'] as Json;
      final sources = d['sources'] as Json;
      final imports = d['imports_waiting'] as int? ?? 0;
      int count(Json from, String key) => from[key] as int? ?? 0;
      final waiting = count(prebid, 'DRAFT') + count(prebid, 'VERIFIED') + count(prebid, 'APPROVED');
      Future<void> list(Map<String, String> filters) => push<void>(context, TendersPage(initial: filters, title: 'Tenders'));

      return [
        Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 0), child: Text('Signed in as ${session.name}', style: context.small)),
        if (imports > 0) Note('${plural(imports, 'Excel import')} waiting for an administrator. Approve on the computer.'),
        if (count(sources, 'ACTIVE') == 0 && imports == 0)
          Note(
            'No tender source is being read automatically yet. Portals that need a person are under Daily collection.',
            action: 'Open daily collection',
            onAction: () => push<void>(context, const CollectPage()),
          ),
        if (services['mail'] == 'file') const Note('Email is not connected, so alerts are only saved on the server.', tone: Tone.plain),
        Group(
          title: 'Tenders',
          children: [
            _Count(count(tenders, 'relevant'), 'Relevant and open', () => list(const {})),
            _Count(count(tenders, 'new_today'), 'Found in the last day', () => list(const {})),
            _Count(count(tenders, 'closing_7_days'), 'Close within 7 days', () => list(const {'closing_within': '7'})),
            _Count(count(tenders, 'needs_review'), 'Need a person to check', () => list(const {'needs_review': 'true', 'min_relevance': ''})),
            _Count(waiting, 'Pre-bid requests waiting', () => push<void>(context, const PrebidPage(large: false))),
          ],
        ),
        Group(
          title: 'Closing in the next 15 days',
          children: soon.isEmpty
              ? [RowTile(child: Text('No relevant tender closes in this period.', style: context.small))]
              : [for (final t in soon) TenderRow(t, onTap: () => push<void>(context, TenderDetailPage(id: t['id'] as String)))],
        ),
        Group(
          title: 'Eligibility',
          children: [
            for (final v in verdictOrder) _Count(count(verdicts, v), word(v), () => list({'verdict': v})),
          ],
        ),
        Group(
          title: 'Tender sources',
          children: [
            for (final s in sourceStates)
              if (count(sources, s) > 0 || s == 'ACTIVE') _Count(count(sources, s), word(s), () => push<void>(context, SourcesPage(status: s))),
          ],
        ),
      ];
    },
  );
}

class _Count extends StatelessWidget {
  const _Count(this.count, this.label, this.onTap);

  final int count;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => RowTile(
    onTap: onTap,
    child: MergeSemantics(
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.body)),
          const SizedBox(width: 12),
          Text('$count', style: context.strong.copyWith(fontSize: 18, color: count == 0 ? context.quiet : context.accentColor)),
        ],
      ),
    ),
  );
}
