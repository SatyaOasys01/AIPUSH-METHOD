import 'package:cupertino_ui/cupertino_ui.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

/// For portals with no automatic feed. The server runs its usual duplicate checks.
class RecordTenderForm extends StatefulWidget {
  const RecordTenderForm({super.key, required this.sourceId, this.state, this.organization});

  final String sourceId;
  final String? state;
  final String? organization;

  @override
  State<RecordTenderForm> createState() => _RecordTenderFormState();
}

class _RecordTenderFormState extends State<RecordTenderForm> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _reference = TextEditingController();
  late final TextEditingController _department = TextEditingController(text: widget.organization ?? '');
  late final TextEditingController _state = TextEditingController(text: widget.state ?? '');
  final TextEditingController _url = TextEditingController();
  final TextEditingController _notice = TextEditingController();
  DateTime? _deadline;

  @override
  void dispose() {
    for (final c in [_title, _reference, _department, _state, _url, _notice]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// Without a time zone the server reads the time as Indian time, which is what notices state.
  static String _stamp(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}T${_two(d.hour)}:${_two(d.minute)}:00';

  static String _shown(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}, ${_two(d.hour)}:${_two(d.minute)}';

  Future<void> _pickDeadline() async {
    final today = DateTime.now();
    var chosen = _deadline ?? DateTime(today.year, today.month, today.day + 14, 15);
    final ok = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheet) => ColoredBox(
        color: CupertinoColors.systemBackground.resolveFrom(sheet),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CupertinoButton(onPressed: () => Navigator.of(sheet).pop(false), child: const Text('Cancel')),
                  CupertinoButton(onPressed: () => Navigator.of(sheet).pop(true), child: const Text('Done')),
                ],
              ),
              SizedBox(height: 216, child: CupertinoDatePicker(initialDateTime: chosen, use24hFormat: true, onDateTimeChanged: (d) => chosen = d)),
            ],
          ),
        ),
      ),
    );
    if (ok == true && mounted) setState(() => _deadline = chosen);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.length < 8) throw const ApiException('Enter the full title of the tender.', status: 422);
    final deadline = _deadline;
    final body = <String, dynamic>{'title': title};
    void add(String key, TextEditingController c) {
      if (c.text.trim().isNotEmpty) body[key] = c.text.trim();
    }

    add('reference_number', _reference);
    add('organization', _department);
    add('state', _state);
    add('url', _url);
    add('description', _notice);
    if (deadline != null) body['submission_deadline'] = _stamp(deadline);
    await SessionScope.read(context).api.post('/sources/${widget.sourceId}/tenders', body);
  }

  @override
  Widget build(BuildContext context) {
    final deadline = _deadline;
    return FormPage(
      title: 'Record a tender',
      save: 'Save',
      done: 'Recorded and checked for duplicates',
      onSave: _save,
      children: [
        Field(label: 'Title', controller: _title, lines: 2),
        Field(label: 'Reference number', controller: _reference, capitals: TextCapitalization.characters),
        Group(
          children: [Fact('Closing (IST)', deadline == null ? 'Not set' : _shown(deadline), onTap: _pickDeadline)],
        ),
        Field(label: 'Department', controller: _department, capitals: TextCapitalization.words),
        Field(label: 'State', controller: _state, capitals: TextCapitalization.words),
        Field(label: 'Official page', controller: _url, placeholder: 'https://', keyboard: TextInputType.url),
        Field(label: 'Notice text, including eligibility conditions', controller: _notice, lines: 6),
      ],
    );
  }
}
