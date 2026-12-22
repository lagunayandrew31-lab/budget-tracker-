import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/assistant_api.dart';
import '../data/db.dart';
import '../models/models.dart';
import '../providers.dart';
import 'categories.dart';

final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// A record the assistant saved.
class SavedTx {
  final int id;
  final Tx tx;
  final bool undone;
  const SavedTx(this.id, this.tx, {this.undone = false});
}

class ChatEntry {
  final bool mine;
  final String text;
  final List<SavedTx> saved;
  const ChatEntry({required this.mine, required this.text, this.saved = const []});

  /// Reminds the assistant what it already saved, so it is not recorded twice.
  String get forAssistant => [
        text,
        for (final s in saved)
          '[${s.undone ? 'Undone by the user' : 'Saved'}: ${s.tx.type} ${s.tx.amount / 100} ${s.tx.category}]',
      ].join('\n');
}

class ChatState {
  final List<ChatEntry> entries;
  final bool busy;
  final String? passcode, error;
  const ChatState({this.entries = const [], this.busy = false, this.passcode, this.error});
}

/// The conversation. Kept in memory only, so it is gone when the app closes.
class ChatNotifier extends Notifier<ChatState> {
  static const _key = 'assistant_passcode';
  int _chat = 0; // goes up when the chat is cleared, so a late answer is dropped

  @override
  ChatState build() => ChatState(passcode: ref.read(prefsProvider).getString(_key));

  void setPasscode(String code) {
    ref.read(prefsProvider).setString(_key, code);
    state = ChatState(entries: state.entries, passcode: code);
  }

  void clear() {
    _chat++;
    state = ChatState(passcode: state.passcode);
  }

  /// Returns false when the message was not answered, so the user can send it again.
  Future<bool> send(String text) async {
    if (state.busy) return false;
    final chat = _chat, before = state.entries, passcode = state.passcode!;
    final entries = [...before, ChatEntry(mine: true, text: text)];
    state = ChatState(entries: entries, busy: true, passcode: passcode);
    try {
      final now = DateTime.now();
      final recent = entries.length > 11 ? entries.sublist(entries.length - 11) : entries;
      final reply = await askAssistant(ref.read(httpClientProvider),
          passcode: passcode,
          messages: [
            for (final e in recent.skipWhile((e) => !e.mine)) (mine: e.mine, text: e.forAssistant),
          ],
          data: assistantData(
            now: now,
            currency: ref.read(currencyProvider).symbol,
            totals: await AppDb.dayTotals(),
            budgets: await AppDb.budgets(now),
            categories: {for (final t in const ['expense', 'income']) t: ref.read(categoriesProvider(t))},
            methods: paymentMethods,
          ));
      if (chat != _chat) return true;
      final saved = <SavedTx>[];
      for (final m in reply.transactions) {
        final tx = _read(m, now);
        if (tx == null) continue;
        try {
          saved.add(SavedTx(await AppDb.insertTx(tx), tx));
        } catch (_) {
          // Counted as missing below.
        }
      }
      if (saved.isNotEmpty) refreshTxFrom(ref);
      final missing = reply.transactions.length - saved.length;
      state = ChatState(
        entries: [...entries, ChatEntry(mine: false, text: reply.text, saved: saved)],
        passcode: passcode,
        error: missing == 0 ? null : 'Not saved: $missing ${missing == 1 ? 'record' : 'records'}. Please add it yourself.',
      );
      return true;
    } catch (e) {
      if (chat != _chat) return true;
      final error = e is AssistantException ? e : const AssistantException('ai_error');
      if (error.wrongPasscode) ref.read(prefsProvider).remove(_key);
      state = ChatState(
          entries: before, passcode: error.wrongPasscode ? null : passcode, error: error.message);
      return false;
    }
  }

  /// Checks what the assistant wants to save. Null when any part is unusable.
  Tx? _read(Map<String, dynamic> m, DateTime now) {
    final type = m['type'], amount = m['amount'], name = m['category'], date = m['date'];
    if (type != 'expense' && type != 'income') return null;
    if (amount is! num || name is! String || date is! String) return null;
    final cents = parseCentavos('$amount');
    final day = DateTime.tryParse(date);
    if (cents == null || day == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)) return null;
    if (day.day != int.parse(date.substring(8)) || day.year < 2000 || day.isAfter(now)) return null;

    var category = CustomCategoriesNotifier.clean(name);
    final known = ref.read(categoriesProvider(type)).where((c) => c.toLowerCase() == category.toLowerCase());
    if (known.isNotEmpty) {
      category = known.first;
    } else {
      final custom = ref.read(customCategoriesProvider.notifier);
      if (custom.validate(type, category) != null) return null;
      custom.add(type, category);
    }
    return Tx(
      type: type,
      amount: cents,
      category: category,
      method: paymentMethods.firstWhere((p) => p == m['method'], orElse: () => paymentMethods.first),
      note: m['note'] is String ? (m['note'] as String).trim() : '',
      date: DateTime(day.year, day.month, day.day, now.hour, now.minute),
    );
  }

  Future<void> undo(SavedTx s) async {
    await AppDb.deleteTx(s.id);
    refreshTxFrom(ref);
    state = ChatState(
      busy: state.busy,
      passcode: state.passcode,
      entries: [
        for (final e in state.entries)
          ChatEntry(mine: e.mine, text: e.text, saved: [
            for (final x in e.saved) x.id == s.id ? SavedTx(x.id, x.tx, undone: true) : x,
          ]),
      ],
    );
  }
}

final chatProvider = NotifierProvider<ChatNotifier, ChatState>(ChatNotifier.new);

void openAssistant(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const AssistantScreen()));

/// Opens the assistant from Home.
class AssistantButton extends StatelessWidget {
  const AssistantButton({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: FilledButton.tonalIcon(
          onPressed: () => openAssistant(context),
          icon: const Icon(Icons.auto_awesome),
          label: const Text('Tell me what you spent'),
        ),
      );
}

class AssistantScreen extends ConsumerWidget {
  const AssistantScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = ref.watch(chatProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Assistant'), actions: [
        if (chat.entries.isNotEmpty)
          IconButton(
            tooltip: 'Clear chat',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: ref.read(chatProvider.notifier).clear,
          ),
      ]),
      body: chat.passcode == null ? _Setup(error: chat.error) : const _Chat(),
    );
  }
}

class _Setup extends ConsumerStatefulWidget {
  final String? error;
  const _Setup({this.error});
  @override
  ConsumerState<_Setup> createState() => _SetupState();
}

class _SetupState extends ConsumerState<_Setup> {
  final _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _start() {
    final code = _code.text.trim();
    if (code.isEmpty) return setState(() => _error = 'Enter the passcode');
    ref.read(chatProvider.notifier).setPasscode(code);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PageList(children: [
      Text('Say what you spent, or ask for a summary', style: text.titleMedium),
      const SizedBox(height: 8),
      Text(
          'The assistant is an AI service by Groq. Your messages, category names, budgets and spending totals '
          'are sent to it to get an answer. Notes on your saved records and people\u2019s names are not.',
          style: text.bodyMedium),
      const SizedBox(height: 24),
      TextField(
        controller: _code,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: 'Passcode',
          helperText: 'The one you set in Cloudflare',
          errorText: _error ?? widget.error,
        ),
        onSubmitted: (_) => _start(),
      ),
      const SizedBox(height: 16),
      SizedBox(width: double.infinity, child: FilledButton(onPressed: _start, child: const Text('Start'))),
    ]);
  }
}

class _Chat extends ConsumerStatefulWidget {
  const _Chat();
  @override
  ConsumerState<_Chat> createState() => _ChatViewState();
}

class _ChatViewState extends ConsumerState<_Chat> {
  final _input = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send(String message) async {
    final text = message.trim();
    if (text.isEmpty || ref.read(chatProvider).busy) return;
    _input.clear();
    final answered = await ref.read(chatProvider.notifier).send(text);
    if (!answered && mounted && _input.text.isEmpty) _input.text = text;
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(chatProvider);
    final scheme = Theme.of(context).colorScheme;
    final rows = <Widget>[
      if (chat.entries.isEmpty) _Examples(onSend: _send, onFill: (t) {
        _input.text = t;
        _focus.requestFocus();
      }),
      for (final e in chat.entries) _Bubble(e),
      if (chat.busy)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Semantics(
            liveRegion: true,
            child: Text('Thinking\u2026', style: TextStyle(color: scheme.onSurfaceVariant)),
          ),
        ),
      if (chat.error != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Semantics(liveRegion: true, child: Text(chat.error!, style: TextStyle(color: scheme.error))),
        ),
    ];
    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(children: [
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ListView.builder(
                  reverse: true, // stays at the newest message
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: rows.length,
                  itemBuilder: (_, i) => rows[rows.length - 1 - i],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: TextField(
                    controller: _input,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 1000,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.send,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Message', counterText: ''),
                    onEditingComplete: () {}, // keep the keyboard open
                    onSubmitted: _send,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Send',
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: chat.busy ? null : () => _send(_input.text),
                  icon: const Icon(Icons.send),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Examples extends StatelessWidget {
  final ValueChanged<String> onSend, onFill;
  const _Examples({required this.onSend, required this.onFill});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget chip(String label, ValueChanged<String> tap) =>
        ActionChip(label: Text(label), onPressed: () => tap(label));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('What did you spend today?', style: text.titleMedium),
      const SizedBox(height: 4),
      Text('Type it like a message and I will save it, or ask for a summary.', style: text.bodyMedium),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        chip('I spent 250 on food today', onFill), // an example, so it is not sent right away
        chip('Summary for this month', onSend),
        chip('Summary for everything', onSend),
      ]),
    ]);
  }
}

class _Bubble extends StatelessWidget {
  final ChatEntry entry;
  const _Bubble(this.entry);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: entry.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            margin: entry.mine ? const EdgeInsets.only(left: 48) : const EdgeInsets.only(right: 48),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: entry.mine ? scheme.primaryContainer : scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(controlRadius),
            ),
            child: Semantics(
              liveRegion: !entry.mine,
              child: SelectableText(entry.text,
                  style: TextStyle(color: entry.mine ? scheme.onPrimaryContainer : scheme.onSurface)),
            ),
          ),
          for (final s in entry.saved) _SavedRow(s),
        ],
      ),
    );
  }
}

class _SavedRow extends ConsumerWidget {
  final SavedTx saved;
  const _SavedRow(this.saved);

  Future<void> _undo(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(chatProvider.notifier).undo(saved);
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Not removed. Please try again.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tx = saved.tx;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        CategoryBadge(tx.category, color: tx.type == 'income' ? income : expense),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${tx.category}, ${money(tx.amount)}', style: theme.textTheme.titleSmall),
            Text('${saved.undone ? 'Removed' : 'Saved'} \u00B7 ${dayLabel(tx.date)} \u00B7 ${tx.method}',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ]),
        ),
        if (!saved.undone) TextButton(onPressed: () => _undo(context, ref), child: const Text('Undo')),
      ]),
    );
  }
}
