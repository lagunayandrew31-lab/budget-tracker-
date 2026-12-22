import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../providers.dart';
import 'transactions.dart';

void openSearch(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen()));

class SearchButton extends StatelessWidget {
  const SearchButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
      tooltip: 'Search transactions', icon: const Icon(Icons.search), onPressed: () => openSearch(context));
}

/// Looks like a search field, opens the search page.
class SearchBarButton extends StatelessWidget {
  const SearchBarButton({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(controlRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(controlRadius),
        onTap: () => openSearch(context),
        child: Semantics(
          button: true,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Icon(Icons.search, color: scheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(child: Text('Search transactions', style: TextStyle(color: scheme.onSurfaceVariant))),
            ]),
          ),
        ),
      ),
    );
  }
}

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchState();
}

class _SearchState extends ConsumerState<SearchScreen> {
  final _text = TextEditingController();
  Timer? _wait;
  String _query = '';

  @override
  void dispose() {
    _wait?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 250), () => setState(() => _query = v.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _text,
          autofocus: true,
          onChanged: _changed,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search transactions',
            isDense: true,
            fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
            enabledBorder:
                OutlineInputBorder(borderRadius: BorderRadius.circular(controlRadius), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Clear search',
            icon: const Icon(Icons.close),
            onPressed: () {
              _text.clear();
              _changed('');
            },
          ),
        ],
      ),
      body: _query.isEmpty
          ? const EmptyState(
              icon: Icons.search,
              title: 'Search every month',
              message: 'Type a category, a note or a payment method.',
            )
          : ref.watch(searchProvider(_query)).when(
                loading: () => const SizedBox(),
                error: (_, __) => EmptyState(
                  icon: Icons.error_outline,
                  title: 'Search did not work',
                  message: 'Please try again.',
                  action: FilledButton(
                      onPressed: () => ref.invalidate(searchProvider), child: const Text('Try again')),
                ),
                data: (list) => list.isEmpty
                    ? EmptyState(
                        icon: Icons.search_off,
                        title: 'Nothing matches "$_query"',
                        message: 'Check the spelling or try a shorter word.',
                      )
                    : PageList(children: [for (final t in list) TxTile(t, showDate: true)]),
              ),
    );
  }
}
