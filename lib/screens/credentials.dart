import 'package:cupertino_ui/cupertino_ui.dart';

import '../api.dart';
import '../format.dart';
import '../session.dart';
import '../widgets.dart';

const List<String> _order = ['EXPIRED', 'EVIDENCE_PENDING', 'CLAIMED_UNVERIFIED', 'NOT_AVAILABLE', 'REJECTED', 'VERIFIED'];

class CredentialsPage extends StatefulWidget {
  const CredentialsPage({super.key});

  @override
  State<CredentialsPage> createState() => _CredentialsPageState();
}

class _CredentialsPageState extends State<CredentialsPage> {
  String _status = '';

  @override
  Widget build(BuildContext context) => DataPage<Json>(
    title: 'Company credentials',
    load: (api) async => await api.get('/credentials') as Json,
    builder: (context, data, reload) {
      final all = List<Json>.from(data['items'] as List).where((c) => c['is_active'] == true).toList();
      final missing = List<Json>.from(data['not_listed'] as List? ?? const []);
      final shown = all.where((c) => _status.isEmpty || c['verification_status'] == _status).toList();
      int count(String s) => all.where((c) => c['verification_status'] == s).length;
      return [
        Pills(
          value: _status,
          options: {
            '': 'All ${all.length}',
            for (final s in _order)
              if (count(s) > 0) s: '${word(s)} ${count(s)}',
          },
          onChanged: (v) => setState(() => _status = v),
        ),
        if (shown.isEmpty) const Blank('No credentials here.', icon: CupertinoIcons.checkmark_seal),
        Group(
          footer: 'New certificates are uploaded on the computer.',
          children: [
            for (final c in shown)
              RowTile(
                onTap: () async {
                  await push<void>(context, _CredentialPage(id: c['id'] as String));
                  await reload();
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${c['document_name']}', style: context.body),
                    Text('${c['category']}', style: context.small),
                    const SizedBox(height: 7),
                    Tag.of(c['verification_status']),
                  ],
                ),
              ),
          ],
        ),
        if (_status.isEmpty)
          Group(
            title: 'Often asked for, not in your list',
            children: [for (final m in missing) RowTile(child: Text('${m['label']}', style: context.body))],
          ),
      ];
    },
  );
}

class _CredentialPage extends StatelessWidget {
  const _CredentialPage({required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => DataPage<Json>(
    title: 'Credential',
    load: (api) async {
      final data = await api.get('/credentials') as Json;
      return List<Json>.from(data['items'] as List).firstWhere((c) => c['id'] == id, orElse: () => throw const ApiException('This credential no longer exists.', status: 404));
    },
    builder: (context, c, reload) {
      final session = SessionScope.of(context);
      final evidence = List<Json>.from(c['evidence'] as List? ?? const []);
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text('${c['document_name']}', style: context.headline), const SizedBox(height: 10), Tag.of(c['verification_status'])],
          ),
        ),
        if (evidence.isEmpty) const Note('No evidence has been uploaded for this credential.'),
        for (final e in evidence)
          Group(
            title: '${e['filename']}',
            footer: 'Uploaded by ${e['uploaded_by']}${e['verified_by'] == null ? '' : ', checked by ${e['verified_by']}'}',
            children: [
              Fact('Status', word(e['status'])),
              if (e['certificate_number'] != null) Fact('Number', '${e['certificate_number']}'),
              if (e['issuing_authority'] != null) Fact('Issued by', '${e['issuing_authority']}'),
              if (e['level'] != null) Fact('Level', '${e['level']}'),
              if (e['financial_year'] != null) Fact('Financial year', '${e['financial_year']}'),
              if (e['amount_inr'] is num) Fact('Amount', '₹${((e['amount_inr'] as num) / 1e7).toStringAsFixed(2)} crore'),
              if (e['scope'] != null) Fact('Scope', '${e['scope']}'),
              Fact('Valid to', when(e['valid_to'], time: false)),
              if (session.canSeeEvidence && e['restricted'] != true) ActionRow('Open the file', onPressed: () => shareFile(context, '/evidence/${e['id']}/file')),
              if (session.isVerifier && e['status'] == 'PENDING')
                ActionRow(
                  'Verify',
                  onPressed: () async {
                    final yes = await confirm(context, title: 'Verify this evidence?', text: 'Open tenders are then compared with it again.', action: 'Verify');
                    if (!yes || !context.mounted) return;
                    await act(context, () async {
                      await session.api.post('/evidence/${e['id']}/decision', {'decision': 'VERIFIED'});
                      await reload();
                    }, done: 'Verified');
                  },
                ),
              if (session.isVerifier && e['status'] == 'PENDING')
                ActionRow(
                  'Reject',
                  destructive: true,
                  onPressed: () async {
                    if (await pushTask(context, _RejectForm(id: e['id'] as String))) await reload();
                  },
                ),
            ],
          ),
      ];
    },
  );
}

class _RejectForm extends StatefulWidget {
  const _RejectForm({required this.id});

  final String id;

  @override
  State<_RejectForm> createState() => _RejectFormState();
}

class _RejectFormState extends State<_RejectForm> {
  final TextEditingController _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Reject evidence',
    save: 'Reject',
    done: 'Rejected',
    onSave: () async {
      await SessionScope.read(context).api.post('/evidence/${widget.id}/decision', {'decision': 'REJECTED', 'reason': _reason.text.trim()});
    },
    children: [Field(label: 'Reason', controller: _reason, lines: 3)],
  );
}
