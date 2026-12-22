import 'package:flutter/material.dart';
import '../core/widgets.dart';

const privacySections = <(String, String)>[
  ('Last updated', 'December 22, 2026'),
  ('Data we collect', 'Your records, including transactions, budgets and settings, are stored in a database on your device. We do not keep a copy. If you use the assistant, the information described below is sent to answer you.'),
  ('Accounts and network', 'The app has no accounts. It uses the internet to load the website and for the assistant. We do not use analytics, advertising or third-party tracking tools.'),
  ('Assistant', 'The assistant is optional. When you send it a message, that message, recent messages in the chat, your category names, budgets and spending totals go through our server on Cloudflare to Groq, the AI company whose service writes the answer. Notes on saved records and the names of people you split with are not sent unless you type them. Our server does not store them. Groq says it does not keep them by default, but may keep some for up to 30 days in the United States to fix errors or investigate misuse. The chat is erased from the app when you close it.'),
  ('Sharing', 'We do not sell your data. It leaves your device only when you use the assistant or share something yourself.'),
  ('Retention and deletion', 'Your data stays on your device until you delete it or uninstall the app. Uninstalling the app removes its stored data.'),
  ('Device backups', 'Your operating system may include app data in its own device backups. Those backups are governed by your device provider, not by this app.'),
  ('Changes', 'If this policy changes, the updated version will appear in the app with a new date.'),
  ('Contact', '[Add your contact email here before release]'),
];

const termsSections = <(String, String)>[
  ('Last updated', 'December 22, 2026'),
  ('Acceptance', 'By using Budget Tracker you agree to these terms. If you do not agree, do not use the app.'),
  ('What the app does', 'Budget Tracker is a personal tool for recording income and expenses and planning budgets. It is not financial, tax, legal or investment advice.'),
  ('Your data', 'Your records are stored only on your device. You are responsible for keeping your device secure. We cannot recover data if you delete it or lose your device.'),
  ('Accuracy', 'The app calculates results from the information you enter. The assistant is an AI and can make mistakes. You are responsible for checking that your entries are correct.'),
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
