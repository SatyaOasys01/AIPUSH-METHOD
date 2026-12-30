import 'package:cupertino_ui/cupertino_ui.dart';

import '../api.dart';
import '../format.dart';
import '../session.dart';
import '../widgets.dart';

const Map<String, (String, Tone)> _outcomes = {
  'READ': ('Read', Tone.good),
  'EMPTY': ('Read, nothing open', Tone.good),
  'FEED': ('Official feed', Tone.good),
  'PERSON': ('Needs a person', Tone.warn),
  'UNCLEAR': ('No list recognised', Tone.warn),
  'UNREACHABLE': ('Did not answer', Tone.bad),
  'SKIPPED': ('Not visited', Tone.plain),
};

class BotPage extends StatefulWidget {
  const BotPage({super.key});

  @override
  State<BotPage> createState() => _BotPageState();
}

class _BotPageState extends State<BotPage> {
  String _filter = '';

  static bool _running(Json d) => (d['run'] as Json?)?['status'] == 'RUNNING';

  @override
  Widget build(BuildContext context) => DataPage<Json>(
    title: 'Morning bot',
    load: (api) async => await api.get('/bot') as Json,
    poll: (d) => _running(d) ? const Duration(seconds: 6) : null,
    builder: (context, d, reload) {
      final session = SessionScope.of(context);
      final run = d['run'] as Json?;
      final accepted = d['accepted_by'] != null;
      final running = _running(d);
      final visits = List<Json>.from(d['visits'] as List);
      final outcomes = run == null ? const <String, dynamic>{} : run['outcomes'] as Json? ?? const <String, dynamic>{};
      final shown = visits.where((v) => _filter.isEmpty || (_filter == 'NEW' ? (v['tenders_new'] as int? ?? 0) > 0 : v['outcome'] == _filter)).toList();
      final documents = d['documents_waiting'] as int? ?? 0;
      final summaries = d['summaries_waiting'] as int? ?? 0;

      return [
        if (!accepted)
          const Note('The bot is off. An administrator switches it on once, on the computer, because it asks for the company\'s consent.')
        else
          Note(
            d['enabled'] == true ? 'Runs every day at ${d['start_time']} (${d['websites']} websites).' : 'The daily run is switched off. You can still start it here.',
            tone: d['enabled'] == true ? Tone.good : Tone.plain,
          ),
        if (accepted && session.isBidder)
          Group(
            children: [
              if (running)
                ActionRow(
                  'Stop the bot',
                  destructive: true,
                  onPressed: () async {
                    final yes = await confirm(context, title: 'Stop the bot now?', text: 'Websites already visited keep their results.', action: 'Stop', destructive: true);
                    if (!yes || !context.mounted) return;
                    await act(context, () async {
                      await session.api.post('/bot/stop');
                      await reload();
                    }, done: 'Stopped');
                  },
                )
              else
                ActionRow(
                  'Run now',
                  onPressed: () async {
                    await act(context, () async {
                      await session.api.post('/bot/run');
                      await reload();
                    }, done: 'Started');
                  },
                ),
            ],
          ),
        if (run == null && accepted) const Blank('The bot has not run yet.', icon: CupertinoIcons.sunrise),
        if (run != null)
          Group(
            title: running ? 'Running: ${run['visited'] ?? 0} of ${d['websites']}' : when(run['created_at']),
            footer: documents + summaries == 0 ? null : 'Still working: documents of $documents tenders to download, $summaries to be read by Gemini.',
            children: [
              Fact('New tenders', '${run['new'] ?? 0}'),
              Fact('Changed tenders', '${run['changed'] ?? 0}'),
              for (final o in _outcomes.entries)
                if (outcomes[o.key] != null) Fact(o.value.$1, '${outcomes[o.key]}'),
              if (run['note'] != null) Fact('Note', '${run['note']}'),
            ],
          ),
        if (visits.isNotEmpty) ...[
          Pills(
            value: _filter,
            options: {
              '': 'All',
              'NEW': 'With new tenders',
              for (final o in _outcomes.entries)
                if (outcomes[o.key] != null) o.key: o.value.$1,
            },
            onChanged: (v) => setState(() => _filter = v),
          ),
          if (shown.isEmpty) const Blank('No website has this result.'),
          Group(
            children: [
              for (final v in shown)
                RowTile(
                  onTap: v['page_url'] == null && v['website'] == null ? null : () => openLink(context, v['page_url'] ?? v['website']),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${v['name']}', style: context.body),
                      if (v['message'] != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text('${v['message']}', style: context.small)),
                      const SizedBox(height: 7),
                      Tags([
                        Tag(_outcomes[v['outcome']]?.$1 ?? word(v['outcome']), _outcomes[v['outcome']]?.$2 ?? Tone.plain),
                        if ((v['tenders_new'] as int? ?? 0) > 0) Tag('${v['tenders_new']} new', Tone.good),
                      ]),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ];
    },
  );
}
