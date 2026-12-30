import 'package:cupertino_ui/cupertino_ui.dart';

import '../api.dart';
import '../format.dart';
import '../session.dart';
import '../widgets.dart';
import 'record_tender.dart';

const List<String> sourceStates = ['ACTIVE', 'PENDING_VERIFICATION', 'MANUAL_REVIEW', 'CONNECTOR_UNAVAILABLE', 'FAILED', 'DISABLED'];

class SourcesPage extends StatefulWidget {
  const SourcesPage({super.key, this.status = ''});

  final String status;

  @override
  State<SourcesPage> createState() => _SourcesPageState();
}

class _SourcesPageState extends State<SourcesPage> {
  late String _status = widget.status;
  String _find = '';

  @override
  Widget build(BuildContext context) => DataPage<List<Json>>(
    title: 'Tender sources',
    load: (api) async {
      final data = await api.get('/sources') as Json;
      return List<Json>.from(data['items'] as List).where((s) => s['is_active'] == true || s['origin'] == 'SYNTHETIC').toList();
    },
    builder: (context, all, reload) {
      final find = _find.toLowerCase();
      final shown = all
          .where((s) => _status.isEmpty || s['connector_status'] == _status)
          .where((s) => find.isEmpty || '${s['portal_name']} ${s['state']} ${s['website_url']} ${s['source_code']}'.toLowerCase().contains(find))
          .toList();
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: CupertinoSearchTextField(placeholder: 'Portal, state or website', onChanged: (v) => setState(() => _find = v)),
        ),
        Pills(
          value: _status,
          options: {'': 'All ${all.length}', for (final s in sourceStates) s: '${word(s)} ${all.where((x) => x['connector_status'] == s).length}'},
          onChanged: (v) => setState(() => _status = v),
        ),
        if (shown.isEmpty) const Blank('No sources match.', icon: CupertinoIcons.globe),
        Group(
          children: [
            for (final s in shown)
              RowTile(
                onTap: () async {
                  await push<void>(context, SourceDetailPage(id: s['id'] as String));
                  await reload();
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${s['portal_name']}', style: context.body),
                    const SizedBox(height: 3),
                    Text('${s['state'] ?? 'Central'} · last update ${when(s['last_success_at'], none: 'never')}', style: context.small),
                    const SizedBox(height: 7),
                    Tag.of(s['connector_status']),
                  ],
                ),
              ),
          ],
        ),
      ];
    },
  );
}

class SourceDetailPage extends StatelessWidget {
  const SourceDetailPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => DataPage<Json>(
    title: 'Source',
    load: (api) async => await api.get('/sources/$id') as Json,
    builder: (context, s, reload) {
      final session = SessionScope.of(context);
      final issues = List<Json>.from(s['issues'] as List? ?? const []).where((i) => i['level'] != 'INFO');
      final history = List<Json>.from(s['history'] as List? ?? const []);
      final checks = const ['ACTIVE', 'FAILED'].contains(s['connector_status']);
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${s['portal_name']}', style: context.headline),
              const SizedBox(height: 10),
              Tag.of(s['connector_status']),
              if (s['status_reason'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${s['status_reason']}', style: context.small)),
            ],
          ),
        ),
        for (final i in issues) Note('${i['message']}'),
        if (s['last_error'] != null) Note('${s['last_error']}', tone: Tone.bad),
        Group(
          children: [
            if (s['website_url'] != null) ActionRow('Open the website', onPressed: () => openLink(context, s['website_url'])),
            if (session.isBidder)
              ActionRow(
                'Record a tender by hand',
                onPressed: () => pushTask(context, RecordTenderForm(sourceId: id, state: s['state'] as String?, organization: s['organization'] as String?)),
              ),
            if (session.isAdmin && checks)
              ActionRow(
                'Check now',
                onPressed: () async {
                  await act(context, () async {
                    await session.api.send('POST', '/sources/$id/sync', null, const Duration(minutes: 3));
                    await reload();
                  }, done: 'Checked');
                },
              ),
          ],
        ),
        Group(
          title: 'Facts',
          footer: 'Feeds are added, verified and switched on at the computer.',
          children: [
            Fact('Source ID', '${s['source_code']}'),
            Fact('State', '${s['state'] ?? 'Central'}'),
            Fact('Priority', word(s['monitoring_priority'])),
            Fact('Checked every', '${s['polling_interval_minutes']} minutes'),
            Fact('Last success', when(s['last_success_at'], none: 'Never')),
            Fact('Last new tender', when(s['last_tender_at'], none: 'Never')),
          ],
        ),
        Group(
          title: 'Recent checks',
          children: [
            if (history.isEmpty) RowTile(child: Text('Not checked yet.', style: context.small)),
            for (final h in history.take(15))
              RowTile(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tag.of(h['outcome']),
                    const SizedBox(height: 5),
                    Text(h['error'] == null ? '${h['items_seen']} seen, ${h['items_new']} new, ${h['items_changed']} changed' : '${h['error']}', style: context.body),
                    Text(when(h['started_at']), style: context.small),
                  ],
                ),
              ),
          ],
        ),
      ];
    },
  );
}
