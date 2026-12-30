import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';

import '../api.dart';
import '../format.dart';
import '../session.dart';
import '../widgets.dart';
import 'tender_detail.dart';

const List<String> verdictOrder = ['NOT_ELIGIBLE', 'NEEDS_VERIFICATION', 'CRITERIA_MET', 'NOT_ASSESSED'];
const Map<String, String> _defaults = {'status': 'OPEN', 'min_relevance': '0.35'};

class TenderRow extends StatelessWidget {
  const TenderRow(this.tender, {super.key, required this.onTap});

  final Json tender;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = tender;
    final days = daysLeft(t['submission_deadline']);
    final urgent = days != null && days <= 3;
    final place = [t['organization'], t['state']].whereType<String>().where((x) => x.isNotEmpty).join(', ');
    return RowTile(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${t['title']}', style: context.strong, maxLines: 3, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Text(place.isEmpty ? '${t['tender_code']}' : '${t['tender_code']} · $place', style: context.small),
          const SizedBox(height: 4),
          Text(
            t['submission_deadline'] == null ? 'Closing date not stated' : '${when(t['submission_deadline'])} · ${closing(t['submission_deadline'])}',
            style: context.small.copyWith(color: urgent ? context.tone(Tone.bad) : null, fontWeight: urgent ? FontWeight.w600 : null),
          ),
          const SizedBox(height: 8),
          Tags([
            Tag.of(t['eligibility_verdict']),
            Tag('Relevance ${pct(t['relevance'])}', Tone.plain),
            if (t['is_synthetic'] == true) const Tag('Test data', Tone.warn),
            if (t['possible_duplicate_of_id'] != null) const Tag('Possible duplicate', Tone.warn),
          ]),
        ],
      ),
    );
  }
}

class TendersPage extends StatefulWidget {
  const TendersPage({super.key, this.initial = const {}, this.title});

  final Map<String, String> initial;

  /// Set when the page is opened from another page, which gives it a normal title and a back button.
  final String? title;

  @override
  State<TendersPage> createState() => _TendersPageState();
}

class _TendersPageState extends State<TendersPage> {
  static const int _pageSize = 40;

  late Map<String, String> _filters = {..._defaults, ...widget.initial};
  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();
  List<Json> _items = const [];
  int _total = 0;
  bool _ready = false;
  bool _loadingMore = false;
  String? _error;
  int _turn = 0;
  Timer? _typing;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_nearEnd);
    unawaited(_load());
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _path(int offset, [int limit = _pageSize]) =>
      Api.query('/tenders', {..._filters, 'q': _search.text.trim(), 'limit': '$limit', 'offset': '$offset'});

  /// [keep] loads as many rows as are shown now, so the list does not jump after a tender was opened.
  Future<void> _load({bool keep = false}) async {
    final limit = keep ? _items.length.clamp(_pageSize, 400) : _pageSize;
    final turn = ++_turn;
    _loadingMore = false;
    try {
      final data = await SessionScope.read(context).api.get(_path(0, limit)) as Json;
      if (!mounted || turn != _turn) return;
      setState(() {
        _items = List<Json>.from(data['items'] as List);
        _total = data['total'] as int;
        _ready = true;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted && turn == _turn) setState(() => _error = e.message);
    }
  }

  void _nearEnd() {
    if (_scroll.position.extentAfter < 600) unawaited(_more());
  }

  Future<void> _more() async {
    if (_loadingMore || !_ready || _items.length >= _total) return;
    final turn = _turn;
    setState(() => _loadingMore = true);
    try {
      final data = await SessionScope.read(context).api.get(_path(_items.length)) as Json;
      if (!mounted || turn != _turn) return;
      final known = {for (final t in _items) t['id']};
      setState(() {
        _items = [..._items, ...List<Json>.from(data['items'] as List).where((t) => !known.contains(t['id']))];
        _total = (data['items'] as List).isEmpty ? _items.length : data['total'] as int;
      });
    } on ApiException catch (e) {
      if (mounted && turn == _turn) setState(() => _error = e.message);
    } finally {
      if (mounted && turn == _turn) setState(() => _loadingMore = false);
    }
  }

  void _typed(String _) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 400), _load);
  }

  int get _changed => {..._filters.keys, ..._defaults.keys}.where((k) => (_filters[k] ?? '') != (_defaults[k] ?? '')).length;

  Future<void> _openFilters() async {
    final picked = await Navigator.of(context, rootNavigator: true).push<Map<String, String>>(
      CupertinoPageRoute<Map<String, String>>(fullscreenDialog: true, builder: (_) => FiltersPage(filters: _filters)),
    );
    if (picked == null || !mounted) return;
    setState(() => _filters = picked);
    await _load();
  }

  Future<void> _open(Json tender) async {
    await push<void>(context, TenderDetailPage(id: tender['id'] as String));
    if (mounted) await _load(keep: true);
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    final title = widget.title;
    final filterButton = CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: _openFilters,
      child: Text(_changed == 0 ? 'Filters' : 'Filters ($_changed)'),
    );
    final scroll = CustomScrollView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (title == null) CupertinoSliverNavigationBar(largeTitle: const Text('Tenders'), trailing: filterButton),
        CupertinoSliverRefreshControl(onRefresh: _load),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: CupertinoSearchTextField(controller: _search, placeholder: 'Title, reference or ID', onChanged: _typed, onSubmitted: (_) => _load()),
          ),
        ),
        if (error != null && _ready) SliverToBoxAdapter(child: Note(error, tone: Tone.bad)),
        if (!_ready && error != null)
          SliverToBoxAdapter(child: Blank(error, icon: CupertinoIcons.wifi_exclamationmark, action: 'Try again', onAction: _load))
        else if (!_ready)
          const SliverFillRemaining(hasScrollBody: false, child: Center(child: CupertinoActivityIndicator(radius: 14)))
        else if (_items.isEmpty)
          SliverToBoxAdapter(
            child: Blank(
              'No tenders match.',
              icon: CupertinoIcons.doc_text_search,
              action: _changed == 0 ? 'Show everything found' : 'Clear filters',
              onAction: () {
                setState(() => _filters = _changed == 0 ? {'status': 'ALL', 'min_relevance': ''} : {..._defaults});
                unawaited(_load());
              },
            ),
          )
        else ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
            sliver: SliverToBoxAdapter(child: Text('${plural(_total, 'tender')}, most relevant first', style: context.small)),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.separated(
              itemCount: _items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) => ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ColoredBox(
                  color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context),
                  child: TenderRow(_items[i], onTap: () => _open(_items[i])),
                ),
              ),
            ),
          ),
        ],
        SliverSafeArea(
          top: false,
          sliver: SliverToBoxAdapter(child: SizedBox(height: 60, child: _loadingMore ? const Center(child: CupertinoActivityIndicator()) : null)),
        ),
      ],
    );
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      navigationBar: title == null ? null : CupertinoNavigationBar(middle: Text(title), trailing: filterButton),
      child: title == null ? scroll : SafeArea(bottom: false, child: scroll),
    );
  }
}

class FiltersPage extends StatefulWidget {
  const FiltersPage({super.key, required this.filters});

  final Map<String, String> filters;

  @override
  State<FiltersPage> createState() => _FiltersPageState();
}

class _FiltersPageState extends State<FiltersPage> {
  late Map<String, String> _values = {...widget.filters};
  Json _lists = const {};
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final data = await SessionScope.read(context).api.get('/tenders/filters') as Json;
      if (mounted) setState(() => _lists = data);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Map<String, String> _same(String key) => {for (final v in _lists[key] as List? ?? const []) '$v': '$v'};

  Widget _pick(String key, String label, Map<String, String> options, {String all = 'All', String allValue = ''}) => PickRow(
    label: label,
    value: _values[key] ?? '',
    options: {allValue: all, ...options},
    onChanged: (v) => setState(() => _values = {..._values, key: v}),
  );

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    backgroundColor: CupertinoColors.systemGroupedBackground,
    navigationBar: CupertinoNavigationBar(
      transitionBetweenRoutes: false,
      automaticallyImplyLeading: false,
      leading: CupertinoButton(padding: EdgeInsets.zero, onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      middle: const Text('Filters'),
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: () => Navigator.of(context).pop(_values),
        child: Text('Show', style: context.strong.copyWith(fontSize: 17, color: context.accentColor)),
      ),
    ),
    child: SafeArea(
      child: ListView(
        children: [
          if (_error != null) Note(_error!, tone: Tone.bad, action: 'Try again', onAction: _load),
          Group(
            children: [
              _pick('status', 'Status', const {'OPEN': 'Open', 'CLOSED': 'Closed', 'BID': 'Bid', 'NO_BID': 'No bid'}, allValue: 'ALL'),
              _pick('min_relevance', 'Relevance', const {'0.7': 'High (70%+)', '0.55': 'Alerts (55%+)', '0.35': 'Digest (35%+)'}, all: 'Everything found'),
              _pick('closing_within', 'Closes within', const {'3': '3 days', '7': '7 days', '15': '15 days', '30': '30 days'}, all: 'Any time'),
              _pick('verdict', 'Eligibility', {for (final v in verdictOrder) v: word(v)}),
              _pick('needs_review', 'Check needed', const {'true': 'Needs a person'}),
            ],
          ),
          Group(
            children: [
              _pick('state', 'State', _same('states')),
              _pick('organization', 'Department', _same('organizations')),
              _pick('source_id', 'Portal', {for (final s in _lists['sources'] as List? ?? const []) '${s['id']}': '${s['name']}'}),
              _pick('group', 'Keyword category', groups),
              _pick('assigned_to', 'Assigned to', _same('assignees')),
            ],
          ),
          Group(
            children: [ActionRow('Reset filters', onPressed: () async => setState(() => _values = {..._defaults}))],
          ),
          const SizedBox(height: 24),
        ],
      ),
    ),
  );
}
