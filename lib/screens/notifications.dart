import 'package:cupertino_ui/cupertino_ui.dart';

import '../api.dart';
import '../format.dart';
import '../session.dart';
import '../widgets.dart';
import 'tender_detail.dart';

const Map<String, String> _types = {
  '': 'All',
  'NEW_TENDER': 'New tenders',
  'CORRIGENDUM': 'Corrigenda',
  'DEADLINE_REMINDER': 'Deadlines',
  'APPROVAL': 'Approvals',
  'CREDENTIAL_EXPIRY': 'Expiring documents',
  'SOURCE_HEALTH': 'Source problems',
  'DAILY_DIGEST': 'Daily digest',
};

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  String _type = '';

  @override
  Widget build(BuildContext context) => DataPage<List<Json>>(
    title: 'Notifications',
    load: (api) async => List<Json>.from(await api.get('/notifications') as List),
    builder: (context, all, reload) {
      final session = SessionScope.of(context);
      final shown = all.where((x) => _type.isEmpty || x['event_type'] == _type).toList();
      return [
        Pills(value: _type, options: _types, onChanged: (v) => setState(() => _type = v)),
        if (shown.isEmpty) const Blank('No notifications yet.', icon: CupertinoIcons.bell),
        Group(
          children: [
            for (final x in shown) ...[
              RowTile(
                onTap: x['tender_id'] == null ? null : () => push<void>(context, TenderDetailPage(id: x['tender_id'] as String)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${x['subject']}', style: context.body),
                    const SizedBox(height: 3),
                    Text('${_types[x['event_type']] ?? word(x['event_type'])} · ${when(x['created_at'])}', style: context.small),
                    if (x['error'] != null) Text('${x['error']}', style: context.small.copyWith(color: context.tone(Tone.bad))),
                    const SizedBox(height: 7),
                    Tag('Email: ${word(x['status']).toLowerCase()}', toneOf(x['status'])),
                  ],
                ),
              ),
              if (session.isAdmin && const ['FAILED', 'UNCONFIRMED'].contains(x['status']))
                ActionRow(
                  'Send again',
                  onPressed: () async {
                    if (x['status'] == 'UNCONFIRMED') {
                      final yes = await confirm(context, title: 'Send again?', text: 'This message may already have gone out. Check Sent Items first.', action: 'Send again');
                      if (!yes || !context.mounted) return;
                    }
                    await act(context, () async {
                      await session.api.post('/notifications/${x['id']}/retry');
                      await reload();
                    }, done: 'Queued');
                  },
                ),
            ],
          ],
        ),
      ];
    },
  );
}
