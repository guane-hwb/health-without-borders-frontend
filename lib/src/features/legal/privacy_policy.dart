// lib/src/features/legal/privacy_policy.dart
//
// The privacy policy a guardian accepts when authorizing the processing of a
// minor's data, shown in full and offline in the consent step.
//
// The text is the policy published with the backend documentation, kept in
// privacy_policy_text.dart. A new version of the policy means new texts there
// and a new [kPrivacyPolicyVersion].

import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/i18n/app_strings.dart';
import '../../design/tokens/app_colors.dart';

import 'privacy_policy_text.dart';

export 'privacy_policy_version.dart';

/// The policy, as Markdown, in the app's language.
String privacyPolicyText({required bool isEs}) =>
    isEs ? kPrivacyPolicyEs : kPrivacyPolicyEn;

/// Kinds of block in the policy's Markdown.
enum PolicyBlockKind { title, heading, paragraph, table }

/// One block of the policy: a title, a section heading, a paragraph (which
/// may hold `**bold**` runs) or a table.
@immutable
class PolicyBlock {
  const PolicyBlock(this.kind, {this.text = '', this.rows = const []});

  final PolicyBlockKind kind;
  final String text;

  /// Table rows, the header first. Empty for other kinds.
  final List<List<String>> rows;
}

final RegExp _tableSeparator = RegExp(r'^\|[\s|:-]+\|$');

/// Splits the policy's Markdown into blocks. It reads only what the policy
/// uses: `#` and `##` headings, one-line paragraphs and pipe tables.
List<PolicyBlock> parsePrivacyPolicy(String markdown) {
  final List<PolicyBlock> blocks = <PolicyBlock>[];
  List<List<String>> table = <List<String>>[];

  void flushTable() {
    if (table.isNotEmpty) {
      blocks.add(PolicyBlock(PolicyBlockKind.table, rows: table));
      table = <List<String>>[];
    }
  }

  for (final String raw in const LineSplitter().convert(markdown)) {
    final String line = raw.trim();
    if (line.startsWith('|')) {
      if (!_tableSeparator.hasMatch(line)) {
        table.add(
          line
              .substring(1, line.length - 1)
              .split('|')
              .map((String cell) => cell.trim())
              .toList(),
        );
      }
      continue;
    }
    flushTable();
    if (line.isEmpty) continue;
    if (line.startsWith('## ')) {
      blocks.add(PolicyBlock(PolicyBlockKind.heading, text: line.substring(3)));
    } else if (line.startsWith('# ')) {
      blocks.add(PolicyBlock(PolicyBlockKind.title, text: line.substring(2)));
    } else {
      blocks.add(PolicyBlock(PolicyBlockKind.paragraph, text: line));
    }
  }
  flushTable();
  return blocks;
}

/// [text] as spans, with the `**bold**` runs in bold.
List<TextSpan> policySpans(String text) {
  final List<String> parts = text.split('**');
  return <TextSpan>[
    for (int i = 0; i < parts.length; i++)
      if (parts[i].isNotEmpty)
        TextSpan(
          text: parts[i],
          style: i.isOdd
              ? const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                )
              : null,
        ),
  ];
}

/// Opens the privacy policy in a dialog.
Future<void> showPrivacyPolicyDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => const PrivacyPolicyDialog(),
  );
}

/// The privacy policy, in full, in the app's language.
class PrivacyPolicyDialog extends StatelessWidget {
  const PrivacyPolicyDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final bool isEs = s.isEs;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 12, 0),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    isEs ? 'Política de privacidad' : 'Privacy Policy',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 22),
                  onPressed: () => Navigator.of(context).pop(),
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
          const Divider(height: 16),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final PolicyBlock block in parsePrivacyPolicy(
                    privacyPolicyText(isEs: isEs),
                  ))
                    _PolicyBlockView(block),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  s.ok,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PolicyBlockView extends StatelessWidget {
  const _PolicyBlockView(this.block);

  final PolicyBlock block;

  static const TextStyle _body = TextStyle(
    fontSize: 13,
    color: AppColors.textSecondary,
    height: 1.5,
  );

  @override
  Widget build(BuildContext context) {
    switch (block.kind) {
      case PolicyBlockKind.title:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            block.text,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
              height: 1.4,
            ),
          ),
        );
      case PolicyBlockKind.heading:
        return Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            block.text,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        );
      case PolicyBlockKind.paragraph:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text.rich(
            TextSpan(style: _body, children: policySpans(block.text)),
          ),
        );
      case PolicyBlockKind.table:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Table(
            border: TableBorder.all(color: AppColors.textSecondary, width: 0.5),
            defaultVerticalAlignment: TableCellVerticalAlignment.top,
            children: <TableRow>[
              for (int r = 0; r < block.rows.length; r++)
                TableRow(
                  children: <Widget>[
                    for (final String cell in block.rows[r])
                      Padding(
                        padding: const EdgeInsets.all(6),
                        child: Text(
                          cell,
                          style: _body.copyWith(
                            fontSize: 12,
                            fontWeight: r == 0 ? FontWeight.w700 : null,
                            color: r == 0 ? AppColors.textPrimary : null,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        );
    }
  }
}
