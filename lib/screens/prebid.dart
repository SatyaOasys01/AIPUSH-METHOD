import 'package:cupertino_ui/cupertino_ui.dart';

import '../api.dart';
import '../format.dart';
import '../session.dart';
import '../widgets.dart';
import 'tender_detail.dart';

const Map<String, String> _states = {
  '': 'All',
  'DRAFT': 'Draft',
  'VERIFIED': 'Waiting for approval',
  'APPROVED': 'Approved',
  'SUBMITTED': 'Submitted',
  'RESPONDED': 'Reply received',
  'REJECTED': 'Rejected',
};

Widget _stateTag(Object? status) => status == 'VERIFIED' ? const Tag('Waiting for approval', Tone.warn) : Tag.of(status);

class PrebidPage extends StatefulWidget {
  const PrebidPage({super.key, this.large = true});

  final bool large;

  @override
  State<PrebidPage> createState() => _PrebidPageState();
}

class _PrebidPageState extends State<PrebidPage> {
  String _filter = '';

  @override
  Widget build(BuildContext context) => DataPage<List<Json>>(
    title: widget.large ? 'Pre-bid' : 'Pre-bid requests',
    large: widget.large,
    load: (api) async => List<Json>.from(await api.get('/prebid') as List),
    builder: (context, all, reload) {
      final shown = all.where((x) => _filter.isEmpty || x['status'] == _filter).toList();
      return [
        Pills(
          value: _filter,
          options: {for (final s in _states.entries) s.key: '${s.value} ${s.key.isEmpty ? all.length : all.where((x) => x['status'] == s.key).length}'},
          onChanged: (v) => setState(() => _filter = v),
        ),
        if (shown.isEmpty) const Blank('Nothing here. Drafts appear when a tender asks for more than your verified evidence shows.', icon: CupertinoIcons.envelope),
        Group(
          children: [
            for (final x in shown)
              RowTile(
                onTap: () async {
                  await push<void>(context, PrebidDetailPage(id: x['id'] as String));
                  await reload();
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${x['subject']}', style: context.strong),
                    const SizedBox(height: 3),
                    Text('${x['tender_title']}', style: context.small, maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Text('Clarifications close: ${when(x['clarification_deadline'])}', style: context.small),
                    const SizedBox(height: 7),
                    Tags([
                      _stateTag(x['status']),
                      if (isPast(x['clarification_deadline']) && const ['DRAFT', 'VERIFIED', 'APPROVED'].contains(x['status'])) const Tag('Clarifications closed', Tone.bad),
                    ]),
                  ],
                ),
              ),
          ],
        ),
      ];
    },
  );
}

/// One request, with the same steps and role checks as the website.
class PrebidDetailPage extends StatelessWidget {
  const PrebidDetailPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) => DataPage<Json>(
    title: 'Pre-bid request',
    load: (api) async {
      final all = List<Json>.from(await api.get('/prebid') as List);
      return all.firstWhere((x) => x['id'] == id, orElse: () => throw const ApiException('This request no longer exists.', status: 404));
    },
    builder: (context, x, reload) {
      final session = SessionScope.of(context);
      final status = x['status'];
      final open = const ['DRAFT', 'VERIFIED', 'APPROVED'].contains(status);
      final own = x['verified_by'] == session.userEmail;
      Future<void> step(String action, String done) async {
        await act(context, () async {
          await session.api.post('/prebid/$id/$action');
          await reload();
        }, done: done);
      }

      Future<void> form(Widget page) async {
        if (await pushTask(context, page)) await reload();
      }

      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text('${x['subject']}', style: context.headline), const SizedBox(height: 10), _stateTag(status)],
          ),
        ),
        if (status == 'VERIFIED' && own) const Note('You verified this request, so someone else must approve it.'),
        if (x['response_text'] != null) Note('${word(x['response_outcome'])}: ${x['response_text']}', tone: Tone.good),
        Group(
          children: [
            if (status == 'DRAFT' && session.isExecutive) ActionRow('Verify', onPressed: () => step('verify', 'Verified. Waiting for the Bid Manager.')),
            if (status == 'VERIFIED' && session.isManager && !own) ActionRow('Approve', onPressed: () => step('approve', 'Approved. Ready to submit.')),
            if (status == 'APPROVED' && session.isBidder) ActionRow('Submit', onPressed: () => form(_SubmitForm(id: id))),
            if (status == 'SUBMITTED' && session.isBidder) ActionRow('Record the reply', onPressed: () => form(_ReplyForm(id: id))),
            if (open && session.isBidder) ActionRow('Edit', onPressed: () => form(_EditForm(request: x))),
            if (open && session.isBidder) ActionRow('Reject', destructive: true, onPressed: () => form(_RejectForm(id: id))),
          ],
        ),
        Group(
          title: 'Tender',
          children: [
            RowTile(
              onTap: () => push<void>(context, TenderDetailPage(id: x['tender_id'] as String)),
              child: Text('${x['tender_title']}', style: context.body),
            ),
            Fact('Clarifications', when(x['clarification_deadline'])),
            Fact('Submission', when(x['submission_deadline'])),
          ],
        ),
        Group(
          title: 'Letter',
          footer: 'Drafted by ${x['drafted_by']}',
          children: [RowTile(child: Text('${x['body']}', style: context.body))],
        ),
        Group(title: 'Proposed amendment', children: [RowTile(child: Text('${x['proposed_amendment']}', style: context.body))]),
        Group(
          title: 'History',
          children: [
            for (final h in List<Json>.from(x['history'] as List? ?? const []))
              RowTile(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(word(h['action']), style: context.strong),
                    Text('${when(h['at'])}, ${h['by']}${h['note'] == null ? '' : '. ${h['note']}'}', style: context.small),
                  ],
                ),
              ),
          ],
        ),
      ];
    },
  );
}

class _EditForm extends StatefulWidget {
  const _EditForm({required this.request});

  final Json request;

  @override
  State<_EditForm> createState() => _EditFormState();
}

class _EditFormState extends State<_EditForm> {
  late final TextEditingController _subject = TextEditingController(text: '${widget.request['subject']}');
  late final TextEditingController _body = TextEditingController(text: '${widget.request['body']}');
  late final TextEditingController _amendment = TextEditingController(text: '${widget.request['proposed_amendment']}');

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    _amendment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Edit request',
    save: 'Save',
    done: 'Saved as a draft',
    onSave: () async {
      await SessionScope.read(context).api.send('PUT', '/prebid/${widget.request['id']}', {
        'subject': _subject.text.trim(),
        'body': _body.text.trim(),
        'proposed_amendment': _amendment.text.trim(),
      });
    },
    children: [
      const Note('After a change, the request needs to be verified and approved again.', tone: Tone.plain),
      Field(label: 'Subject', controller: _subject, lines: 2),
      Field(label: 'Letter', controller: _body, lines: 12),
      Field(label: 'Proposed amendment', controller: _amendment, lines: 3),
    ],
  );
}

class _SubmitForm extends StatefulWidget {
  const _SubmitForm({required this.id});

  final String id;

  @override
  State<_SubmitForm> createState() => _SubmitFormState();
}

class _SubmitFormState extends State<_SubmitForm> {
  String _channel = 'PORTAL';
  bool _confirmed = false;
  final TextEditingController _reference = TextEditingController();
  final TextEditingController _recipient = TextEditingController();

  @override
  void dispose() {
    _reference.dispose();
    _recipient.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final email = _channel == 'EMAIL';
    return FormPage(
      title: 'Submit',
      save: email ? 'Send' : 'Save',
      done: email ? 'Sent' : 'Submission recorded',
      onSave: () async {
        if (!_confirmed) throw const ApiException('Switch on the confirmation first.', status: 422);
        await SessionScope.read(context).api.post('/prebid/${widget.id}/submit', {
          'channel': _channel,
          'reference': _reference.text.trim(),
          'recipient': email ? _recipient.text.trim() : null,
          'confirmed': true,
        });
      },
      children: [
        Group(
          children: [
            PickRow(
              label: 'How',
              value: _channel,
              options: const {'PORTAL': 'I submitted it on the portal', 'EMAIL': 'Send the approved text by email'},
              onChanged: (v) => setState(() {
                _channel = v;
                _confirmed = false;
              }),
            ),
          ],
        ),
        if (email) Field(label: 'Tender authority\'s email address', controller: _recipient, keyboard: TextInputType.emailAddress),
        Field(label: email ? 'Note (optional)' : 'Portal acknowledgement or query number', controller: _reference),
        Group(
          children: [
            RowTile(
              child: MergeSemantics(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(email ? 'I have read the letter and want it sent to this address' : 'I submitted exactly the approved text', style: context.body),
                    ),
                    CupertinoSwitch(value: _confirmed, onChanged: (v) => setState(() => _confirmed = v)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ReplyForm extends StatefulWidget {
  const _ReplyForm({required this.id});

  final String id;

  @override
  State<_ReplyForm> createState() => _ReplyFormState();
}

class _ReplyFormState extends State<_ReplyForm> {
  String _outcome = 'ACCEPTED';
  final TextEditingController _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Reply',
    save: 'Save',
    done: 'Reply saved',
    onSave: () async {
      await SessionScope.read(context).api.post('/prebid/${widget.id}/response', {'outcome': _outcome, 'text': _text.text.trim()});
    },
    children: [
      Group(
        footer: 'Eligibility stays the same until the official corrigendum is added to the tender.',
        children: [
          PickRow(
            label: 'Outcome',
            value: _outcome,
            options: const {'ACCEPTED': 'Accepted', 'REJECTED': 'Rejected', 'CLARIFIED': 'Clarified'},
            onChanged: (v) => setState(() => _outcome = v),
          ),
        ],
      ),
      Field(label: 'What the authority said', controller: _text, lines: 5),
    ],
  );
}

class _RejectForm extends StatefulWidget {
  const _RejectForm({required this.id});

  final String id;

  @override
  State<_RejectForm> createState() => _RejectFormState();
}

class _RejectFormState extends State<_RejectForm> {
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPage(
    title: 'Reject request',
    save: 'Reject',
    done: 'Rejected',
    onSave: () async {
      await SessionScope.read(context).api.post('/prebid/${widget.id}/reject', {'note': _note.text.trim()});
    },
    children: [Field(label: 'Reason', controller: _note, lines: 3)],
  );
}
