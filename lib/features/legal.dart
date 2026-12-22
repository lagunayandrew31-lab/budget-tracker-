import 'package:flutter/material.dart';
import '../core/widgets.dart';

const privacySections = <(String, String)>[
  ('Last updated', 'October 19, 2026'),
  ('Data we collect', 'Budget Tracker does not collect any data. Everything you enter, including transactions, budgets and settings, is stored only in a database on your device.'),
  ('Accounts and network', 'The app has no accounts and does not connect to the internet. We do not use analytics, advertising or third-party tracking tools.'),
  ('Sharing', 'We do not receive, sell or share your data, because it never leaves your device.'),
  ('Retention and deletion', 'Your data stays on your device until you delete it or uninstall the app. Uninstalling the app removes its stored data.'),
  ('Device backups', 'Your operating system may include app data in its own device backups. Those backups are governed by your device provider, not by this app.'),
  ('Changes', 'If this policy changes, the updated version will appear in the app with a new date.'),
  ('Contact', '[Add your contact email here before release]'),
];

const termsSections = <(String, String)>[
  ('Last updated', 'October 19, 2026'),
  ('Acceptance', 'By using Budget Tracker you agree to these terms. If you do not agree, do not use the app.'),
  ('What the app does', 'Budget Tracker is a personal tool for recording income and expenses and planning budgets. It is not financial, tax, legal or investment advice.'),
  ('Your data', 'Your data is stored only on your device. You are responsible for keeping your device secure. We cannot recover data if you delete it or lose your device.'),
  ('Accuracy', 'The app calculates results from the information you enter. You are responsible for checking that your entries are correct.'),
  ('Acceptable use', 'Use the app for lawful personal purposes. Do not attempt to copy, modify or reverse engineer it except where the law allows.'),
  ('No warranty', 'The app is provided as is, without warranties of any kind, to the extent allowed by law.'),
  ('Limitation of liability', 'To the extent allowed by law, we are not liable for losses arising from your use of the app or from lost data.'),
  ('Changes', 'We may update these terms. Continued use after an update means you accept the new terms.'),
  ('Contact', '[Add your contact email here before release]'),
];

class LegalScreen extends StatelessWidget {
  final String title;
  final List<(String, String)> sections;
  const LegalScreen({super.key, required this.title, required this.sections});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: PageList(children: [
        for (final s in sections) ...[
          Text(s.$1, style: t.titleSmall),
          const SizedBox(height: 4),
          Text(s.$2, style: t.bodyMedium),
          const SizedBox(height: 16),
        ],
      ]),
    );
  }
}
