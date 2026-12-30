import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'format.dart';
import 'session.dart';

// ---------------------------------------------------------------- colours and text

const CupertinoDynamicColor accent = CupertinoDynamicColor.withBrightness(color: Color(0xFF1D5C4D), darkColor: Color(0xFF7CD0B6));
const CupertinoDynamicColor onAccent = CupertinoDynamicColor.withBrightness(color: Color(0xFFFFFFFF), darkColor: Color(0xFF06231B));

const Map<Tone, CupertinoDynamicColor> _toneText = {
  Tone.good: CupertinoDynamicColor.withBrightness(color: Color(0xFF1F6540), darkColor: Color(0xFF7FDCA6)),
  Tone.warn: CupertinoDynamicColor.withBrightness(color: Color(0xFF7A5000), darkColor: Color(0xFFFFCB66)),
  Tone.bad: CupertinoDynamicColor.withBrightness(color: Color(0xFFA32A1E), darkColor: Color(0xFFFF9C91)),
  Tone.plain: CupertinoDynamicColor.withBrightness(color: Color(0xFF4A5560), darkColor: Color(0xFFC3CCD4)),
};
const Map<Tone, CupertinoDynamicColor> _toneFill = {
  Tone.good: CupertinoDynamicColor.withBrightness(color: Color(0xFFDDF1E5), darkColor: Color(0xFF173A27)),
  Tone.warn: CupertinoDynamicColor.withBrightness(color: Color(0xFFFCEFCB), darkColor: Color(0xFF40310C)),
  Tone.bad: CupertinoDynamicColor.withBrightness(color: Color(0xFFFBE1DE), darkColor: Color(0xFF48201B)),
  Tone.plain: CupertinoDynamicColor.withBrightness(color: Color(0xFFE8ECEF), darkColor: Color(0xFF2E353B)),
};

extension AppText on BuildContext {
  Color tone(Tone tone) => _toneText[tone]!.resolveFrom(this);
  Color toneFill(Tone tone) => _toneFill[tone]!.resolveFrom(this);
  Color get accentColor => accent.resolveFrom(this);
  Color get quiet => CupertinoColors.secondaryLabel.resolveFrom(this);

  TextStyle get body => CupertinoTheme.of(this).textTheme.textStyle.copyWith(fontSize: 16, color: CupertinoColors.label.resolveFrom(this));
  TextStyle get strong => body.copyWith(fontWeight: FontWeight.w600);
  TextStyle get headline => body.copyWith(fontSize: 20, fontWeight: FontWeight.w700, height: 1.25);
  TextStyle get small => body.copyWith(fontSize: 14, color: quiet, height: 1.35);
}

// ---------------------------------------------------------------- going places and doing things

Future<T?> push<T>(BuildContext context, Widget page) => Navigator.of(context).push<T>(CupertinoPageRoute<T>(builder: (_) => page));

/// A focused task that covers the tab bar: Cancel on the left, the main action on the right.
Future<bool> pushTask(BuildContext context, Widget page) async =>
    await Navigator.of(context, rootNavigator: true).push<bool>(CupertinoPageRoute<bool>(fullscreenDialog: true, builder: (_) => page)) ?? false;

Future<void> showProblem(BuildContext context, String message) => showCupertinoDialog<void>(
  context: context,
  builder: (dialog) => CupertinoAlertDialog(
    title: const Text('That did not work'),
    content: Text(message),
    actions: [CupertinoDialogAction(isDefaultAction: true, onPressed: () => Navigator.of(dialog).pop(), child: const Text('OK'))],
  ),
);

Future<bool> confirm(BuildContext context, {required String title, String? text, required String action, bool destructive = false}) async =>
    await showCupertinoDialog<bool>(
      context: context,
      builder: (dialog) => CupertinoAlertDialog(
        title: Text(title),
        content: text == null ? null : Text(text),
        actions: [
          CupertinoDialogAction(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
          CupertinoDialogAction(
            isDefaultAction: !destructive,
            isDestructiveAction: destructive,
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

void showDone(BuildContext context, String message) {
  final overlay = Navigator.of(context, rootNavigator: true).overlay;
  if (overlay == null) return;
  final entry = OverlayEntry(builder: (_) => _Done(message));
  overlay.insert(entry);
  Timer(const Duration(milliseconds: 2400), () {
    entry.remove();
    entry.dispose();
  });
}

class _Done extends StatelessWidget {
  const _Done(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 24,
    right: 24,
    bottom: MediaQuery.viewPaddingOf(context).bottom + 74,
    child: IgnorePointer(
      child: Center(
        child: Semantics(
          liveRegion: true,
          child: DecoratedBox(
            decoration: BoxDecoration(color: context.accentColor, borderRadius: BorderRadius.circular(22)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              child: Text(message, textAlign: TextAlign.center, style: context.strong.copyWith(fontSize: 15, color: onAccent.resolveFrom(context))),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Runs an action, says when it worked, and explains when it did not.
Future<bool> act(BuildContext context, Future<void> Function() action, {String? done}) async {
  try {
    await action();
    unawaited(HapticFeedback.lightImpact());
    if (done != null && context.mounted) showDone(context, done);
    return true;
  } on ApiException catch (e) {
    // A session that ended already shows the sign-in page with its own message.
    if (context.mounted && e.status != 401) await showProblem(context, e.message);
    return false;
  }
}

/// Downloads a file and opens the iPhone share sheet: Save to Files, Mail, WhatsApp, Print.
Future<void> shareFile(BuildContext context, String path) async {
  final box = context.findRenderObject() as RenderBox?;
  final origin = box != null && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
  await act(context, () async {
    final file = await SessionScope.read(context).api.download(path);
    try {
      await SharePlus.instance.share(
        ShareParams(files: [XFile.fromData(file.bytes, mimeType: file.mime, name: file.name)], fileNameOverrides: [file.name], sharePositionOrigin: origin),
      );
    } on PlatformException {
      throw const ApiException('The file was downloaded, but the share sheet could not be opened.');
    }
  });
}

Future<void> openLink(BuildContext context, Object? address) async {
  final uri = Uri.tryParse('${address ?? ''}');
  var opened = false;
  if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on PlatformException {
      opened = false;
    }
  }
  if (!opened && context.mounted) await showProblem(context, 'This link can\'t be opened: ${address ?? 'no address'}');
}

/// One choice from a short list. Returns null when cancelled.
Future<T?> choose<T>(BuildContext context, {required String title, required Map<T, String> options}) => showCupertinoModalPopup<T>(
  context: context,
  builder: (sheet) => CupertinoActionSheet(
    title: Text(title),
    actions: [for (final e in options.entries) CupertinoActionSheetAction(onPressed: () => Navigator.of(sheet).pop(e.key), child: Text(e.value))],
    cancelButton: CupertinoActionSheetAction(isDefaultAction: true, onPressed: () => Navigator.of(sheet).pop(), child: const Text('Cancel')),
  ),
);

// ---------------------------------------------------------------- small pieces

class Tag extends StatelessWidget {
  const Tag(this.text, this.tone, {super.key});

  Tag.of(Object? value, {super.key}) : text = word(value), tone = toneOf(value);

  final String text;
  final Tone tone;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: context.toneFill(tone), borderRadius: BorderRadius.circular(6)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Text(text, style: context.small.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: context.tone(tone))),
    ),
  );
}

class Tags extends StatelessWidget {
  const Tags(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: children);
}

class Note extends StatelessWidget {
  const Note(this.text, {super.key, this.tone = Tone.warn, this.action, this.onAction});

  final String text;
  final Tone tone;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
    child: DecoratedBox(
      decoration: BoxDecoration(color: context.toneFill(tone), borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(text, style: context.body.copyWith(fontSize: 15, color: context.tone(tone))),
            if (action != null)
              CupertinoButton(
                padding: const EdgeInsets.only(top: 6),
                alignment: Alignment.centerLeft,
                onPressed: onAction,
                child: Text(action!, style: context.strong.copyWith(fontSize: 15, color: context.accentColor)),
              ),
          ],
        ),
      ),
    ),
  );
}

/// An inset group, as in the iPhone's Settings.
class Group extends StatelessWidget {
  const Group({super.key, this.title, this.footer, required this.children});

  final String? title;
  final String? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => children.isEmpty
      ? const SizedBox.shrink()
      : CupertinoListSection.insetGrouped(
          hasLeading: false,
          header: title == null ? null : Semantics(header: true, child: Text(title!, style: context.headline)),
          footer: footer == null ? null : Text(footer!, style: context.small),
          children: children,
        );
}

/// A row of any height. The whole row can be pressed when [onTap] is set.
class RowTile extends StatelessWidget {
  const RowTile({super.key, required this.child, this.onTap, this.chevron});

  final Widget child;
  final VoidCallback? onTap;
  final bool? chevron;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: [
          Expanded(child: child),
          if (chevron ?? onTap != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: ExcludeSemantics(child: Icon(CupertinoIcons.chevron_right, size: 16, color: CupertinoColors.tertiaryLabel.resolveFrom(context))),
            ),
        ],
      ),
    );
    if (onTap == null) return content;
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: const Size(0, 48),
      borderRadius: BorderRadius.zero,
      alignment: Alignment.centerLeft,
      onPressed: onTap,
      child: content,
    );
  }
}

/// Label on the left, value on the right. The value moves to its own line when both do not fit.
class Fact extends StatelessWidget {
  const Fact(this.label, this.value, {super.key, this.onTap});

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return RowTile(
      onTap: onTap,
      child: MergeSemantics(
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 14,
          runSpacing: 2,
          children: [
            Text(label, style: context.body.copyWith(color: context.quiet)),
            Text(value, style: context.body.copyWith(color: onTap == null ? null : context.accentColor)),
          ],
        ),
      ),
    );
  }
}

/// A full-width text button inside a group.
class ActionRow extends StatefulWidget {
  const ActionRow(this.label, {super.key, required this.onPressed, this.destructive = false});

  final String label;
  final Future<void> Function()? onPressed;
  final bool destructive;

  @override
  State<ActionRow> createState() => _ActionRowState();
}

class _ActionRowState extends State<ActionRow> {
  bool _busy = false;

  Future<void> _press() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final off = widget.onPressed == null || _busy;
    final color = off ? context.quiet : (widget.destructive ? context.tone(Tone.bad) : context.accentColor);
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      minimumSize: const Size(0, 48),
      borderRadius: BorderRadius.zero,
      alignment: Alignment.centerLeft,
      onPressed: off ? null : _press,
      child: Row(
        children: [
          Expanded(child: Text(widget.label, style: context.body.copyWith(color: color))),
          if (_busy) const CupertinoActivityIndicator(),
        ],
      ),
    );
  }
}

class Blank extends StatelessWidget {
  const Blank(this.text, {super.key, this.icon = CupertinoIcons.tray, this.action, this.onAction});

  final String text;
  final IconData icon;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(36, 56, 36, 24),
    child: Column(
      children: [
        ExcludeSemantics(child: Icon(icon, size: 40, color: context.quiet)),
        const SizedBox(height: 14),
        Text(text, textAlign: TextAlign.center, style: context.body.copyWith(color: context.quiet)),
        if (action != null) Padding(padding: const EdgeInsets.only(top: 16), child: CupertinoButton.tinted(onPressed: onAction, child: Text(action!))),
      ],
    ),
  );
}

// ---------------------------------------------------------------- pages

typedef Reload = Future<void> Function();

/// A page that loads something from the server: spinner, retry, pull to refresh.
class DataPage<T> extends StatefulWidget {
  const DataPage({super.key, required this.title, required this.load, required this.builder, this.large = false, this.trailing, this.poll});

  final String title;
  final bool large;
  final Future<T> Function(Api api) load;
  final List<Widget> Function(BuildContext context, T data, Reload reload) builder;
  final Widget? Function(BuildContext context, T data, Reload reload)? trailing;

  /// How long to wait before loading again while the page is open. Null means only when asked.
  final Duration? Function(T data)? poll;

  @override
  State<DataPage<T>> createState() => _DataPageState<T>();
}

class _DataPageState<T> extends State<DataPage<T>> {
  T? _data;
  String? _error;
  int _turn = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final turn = ++_turn;
    _timer?.cancel();
    try {
      final data = await widget.load(SessionScope.read(context).api);
      if (!mounted || turn != _turn) return;
      setState(() {
        _data = data;
        _error = null;
      });
      final wait = widget.poll?.call(data);
      if (wait != null) _timer = Timer(wait, _load);
    } on ApiException catch (e) {
      if (!mounted || turn != _turn) return;
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final error = _error;
    final trailing = data == null ? null : widget.trailing?.call(context, data, _load);
    final scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (widget.large) CupertinoSliverNavigationBar(largeTitle: Text(widget.title), trailing: trailing),
        CupertinoSliverRefreshControl(onRefresh: _load),
        if (error != null && data != null) SliverToBoxAdapter(child: Note(error, tone: Tone.bad)),
        if (data != null)
          SliverSafeArea(top: false, sliver: SliverList.list(children: [...widget.builder(context, data, _load), const SizedBox(height: 28)]))
        else if (error != null)
          SliverToBoxAdapter(child: Blank(error, icon: CupertinoIcons.wifi_exclamationmark, action: 'Try again', onAction: _load))
        else
          const SliverFillRemaining(hasScrollBody: false, child: Center(child: CupertinoActivityIndicator(radius: 14))),
      ],
    );
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      navigationBar: widget.large ? null : CupertinoNavigationBar(middle: Text(widget.title), trailing: trailing),
      child: widget.large ? scroll : SafeArea(bottom: false, child: scroll),
    );
  }
}

/// A form page. [onSave] returns after the server accepted it; the page then closes with `true`.
class FormPage extends StatefulWidget {
  const FormPage({super.key, required this.title, required this.save, required this.onSave, required this.children, this.done});

  final String title;
  final String save;
  final String? done;
  final Future<void> Function() onSave;
  final List<Widget> children;

  @override
  State<FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  bool _busy = false;

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    final ok = await act(context, widget.onSave, done: widget.done);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
    backgroundColor: CupertinoColors.systemGroupedBackground,
    navigationBar: CupertinoNavigationBar(
      transitionBetweenRoutes: false,
      automaticallyImplyLeading: false,
      leading: CupertinoButton(padding: EdgeInsets.zero, onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('Cancel')),
      middle: Text(widget.title),
      trailing: _busy
          ? const CupertinoActivityIndicator()
          : CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: _save,
              child: Text(widget.save, style: context.strong.copyWith(fontSize: 17, color: context.accentColor)),
            ),
    ),
    child: SafeArea(
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: 32),
        children: widget.children,
      ),
    ),
  );
}

/// A labelled text box for forms.
class Field extends StatelessWidget {
  const Field({
    super.key,
    required this.label,
    required this.controller,
    this.placeholder,
    this.lines = 1,
    this.keyboard,
    this.hints = const [],
    this.secret = false,
    this.capitals = TextCapitalization.sentences,
    this.action,
    this.onSubmitted,
    this.focus,
  });

  final String label;
  final TextEditingController controller;
  final String? placeholder;
  final int lines;
  final TextInputType? keyboard;
  final List<String> hints;
  final bool secret;
  final TextCapitalization capitals;
  final TextInputAction? action;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focus;

  @override
  Widget build(BuildContext context) {
    final plain = keyboard == TextInputType.url || keyboard == TextInputType.emailAddress || secret;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(child: Text(label, style: context.small)),
          const SizedBox(height: 6),
          Semantics(
            label: label,
            child: CupertinoTextField(
              controller: controller,
              focusNode: focus,
              placeholder: placeholder,
              minLines: lines,
              maxLines: secret || lines == 1 ? 1 : lines + 8,
              keyboardType: keyboard ?? (lines > 1 ? TextInputType.multiline : TextInputType.text),
              textInputAction: action,
              onSubmitted: onSubmitted,
              autofillHints: hints,
              obscureText: secret,
              autocorrect: !plain,
              enableSuggestions: !plain,
              textCapitalization: plain ? TextCapitalization.none : capitals,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              style: context.body,
              decoration: BoxDecoration(
                color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: CupertinoColors.separator.resolveFrom(context)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A row with the current choice; pressing it opens the full list.
class PickRow extends StatelessWidget {
  const PickRow({super.key, required this.label, required this.value, required this.options, required this.onChanged});

  final String label;
  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Fact(
    label,
    options[value] ?? value,
    onTap: () async {
      final picked = await Navigator.of(context).push<String>(CupertinoPageRoute<String>(builder: (_) => _OptionsPage(label: label, value: value, options: options)));
      if (picked != null) onChanged(picked);
    },
  );
}

class _OptionsPage extends StatefulWidget {
  const _OptionsPage({required this.label, required this.value, required this.options});

  final String label;
  final String value;
  final Map<String, String> options;

  @override
  State<_OptionsPage> createState() => _OptionsPageState();
}

class _OptionsPageState extends State<_OptionsPage> {
  String _find = '';

  @override
  Widget build(BuildContext context) {
    final shown = widget.options.entries.where((e) => e.value.toLowerCase().contains(_find.toLowerCase())).toList();
    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.systemGroupedBackground,
      navigationBar: CupertinoNavigationBar(middle: Text(widget.label)),
      child: SafeArea(
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            if (widget.options.length > 10)
              Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 0), child: CupertinoSearchTextField(onChanged: (v) => setState(() => _find = v))),
            Group(
              children: [
                for (final e in shown)
                  RowTile(
                    chevron: false,
                    onTap: () => Navigator.of(context).pop(e.key),
                    child: Row(
                      children: [
                        Expanded(child: Text(e.value, style: context.body)),
                        if (e.key == widget.value) Icon(CupertinoIcons.check_mark, size: 20, color: context.accentColor, semanticLabel: 'Selected'),
                      ],
                    ),
                  ),
              ],
            ),
            if (shown.isEmpty) const Blank('Nothing matches this search.', icon: CupertinoIcons.search),
          ],
        ),
      ),
    );
  }
}

/// Filters shown as a row of pills that scrolls sideways.
class Pills extends StatelessWidget {
  const Pills({super.key, required this.value, required this.options, required this.onChanged});

  final String value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    child: Row(
      children: [
        for (final e in options.entries)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Semantics(
              selected: e.key == value,
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                minimumSize: const Size(44, 44),
                borderRadius: BorderRadius.circular(22),
                color: e.key == value ? context.accentColor : CupertinoColors.secondarySystemGroupedBackground.resolveFrom(context),
                onPressed: () => onChanged(e.key),
                child: Text(e.value, style: context.strong.copyWith(fontSize: 15, color: e.key == value ? onAccent.resolveFrom(context) : null)),
              ),
            ),
          ),
      ],
    ),
  );
}
