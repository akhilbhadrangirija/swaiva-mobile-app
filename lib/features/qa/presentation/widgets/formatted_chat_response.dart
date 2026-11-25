import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';

/// Formats clinical chat responses with enhanced readability:
/// - Markdown bold (**text**) and italic (*text*)
/// - Structured bullet points with hanging indents and custom bullet dots
/// - Highlighting numbers with units (e.g. 98 mg/dL, 6.8%) in crisp mono styling
/// - Pill badges for [HIGH], [LOW] flags and [Ref: ...] reference ranges
/// - Source links [1], [2] as tappable pills (numbers of the sources list)
/// - Comfortable paragraph and section rhythm
class FormattedChatResponse extends StatelessWidget {
  final String text;
  final TextStyle? baseStyle;

  /// Called with n when the source link "[n]" is tapped.
  final ValueChanged<int>? onSourceLinkTap;

  const FormattedChatResponse({
    super.key,
    required this.text,
    this.baseStyle,
    this.onSourceLinkTap,
  });

  @override
  Widget build(BuildContext context) {
    final style = baseStyle ??
        const TextStyle(
          fontFamily: AppTypography.fontSans,
          fontSize: 14,
          height: 1.55,
          color: AppColors.paperStrong,
        );

    final blocks = _parseBlocks(text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: blocks.map((block) => _buildBlockWidget(block, style)).toList(),
    );
  }

  Widget _buildBlockWidget(_ContentBlock block, TextStyle baseStyle) {
    switch (block.type) {
      case _BlockType.heading:
        return Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            block.text,
            style: const TextStyle(
              fontFamily: AppTypography.fontSans,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: AppColors.paperStrong,
            ),
          ),
        );

      case _BlockType.bullet:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 7, right: 9),
                width: 5,
                height: 5,
                decoration: const BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
              ),
              Expanded(
                child: _buildRichText(block.text, baseStyle),
              ),
            ],
          ),
        );

      case _BlockType.note:
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: const Color(0x0F155E9F),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0x24155E9F)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2, right: 8),
                child: Icon(Icons.info_outline_rounded, size: 14, color: AppColors.accent),
              ),
              Expanded(
                child: _buildRichText(
                  block.text,
                  baseStyle.copyWith(
                    fontSize: 13,
                    color: const Color(0xFF324D63),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          ),
        );

      case _BlockType.paragraph:
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _buildRichText(block.text, baseStyle),
        );
    }
  }

  Widget _buildRichText(String rawText, TextStyle baseStyle) {
    final spans = _parseInlineSpans(rawText, baseStyle);
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: spans,
      ),
    );
  }

  List<InlineSpan> _parseInlineSpans(String rawText, TextStyle baseStyle) {
    final spans = <InlineSpan>[];

    // Regular expression matching:
    // 1. Markdown bold: **text**
    // 2. Markdown italic: *text*
    // 3. Flags: (HIGH), (LOW), (ABNORMAL) or [HIGH], [LOW]
    // 4. Reference range: [Ref: ...] or [Printed Range: ...]
    // 5. Value with unit: e.g. 98 mg/dL, 6.8%, 195 mg/dL, +10.0 mg/dL, -10.0%
    final pattern = RegExp(
      r'(\*\*[^*]+\*\*)|' // Group 1: Bold
      r'(\*[^*]+\*)|' // Group 2: Italic
      r'(\((?:HIGH|LOW|ABNORMAL)\)|\[(?:HIGH|LOW|ABNORMAL)\])|' // Group 3: Out-of-range flag
      r'(\[(?:Ref|Printed Range):[^\]]+\])|' // Group 4: Reference range
      // Group 5: Numeric measurement, a whole range included ("70-100 mg/dL")
      r'((?<![\w.])(?:\d+(?:\.\d+)?\s*[-–]\s*)?[+-]?\d+(?:\.\d+)?\s*(?:mg\/dL|mIU\/L|g\/dL|mmol\/L|mcg\/dL|pg\/mL|ng\/mL|cells\/mcL|%|fL|\/uL))|'
      r'(\[\d{1,2}\](?:\[\d{1,2}\])*)', // Group 6: Source links [1][2]
      caseSensitive: false,
    );

    int lastIndex = 0;
    for (final match in pattern.allMatches(rawText)) {
      if (match.start > lastIndex) {
        spans.add(TextSpan(text: rawText.substring(lastIndex, match.start)));
      }

      final matchedText = match.group(0)!;

      if (match.group(1) != null) {
        // Bold: **text**
        final content = matchedText.substring(2, matchedText.length - 2);
        spans.add(
          TextSpan(
            text: content,
            style: baseStyle.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.paperStrong,
            ),
          ),
        );
      } else if (match.group(2) != null) {
        // Italic: *text*
        final content = matchedText.substring(1, matchedText.length - 1);
        spans.add(
          TextSpan(
            text: content,
            style: baseStyle.copyWith(
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      } else if (match.group(3) != null) {
        // Flag: (HIGH), (LOW), (ABNORMAL)
        final isHigh = matchedText.toUpperCase().contains('HIGH');
        final isLow = matchedText.toUpperCase().contains('LOW');
        final bgColor = isHigh
            ? const Color(0x1FD9773F)
            : isLow
                ? const Color(0x1F8B7CF0)
                : const Color(0x1FD3A21C);
        final textColor = isHigh
            ? const Color(0xFFC04E18)
            : isLow
                ? const Color(0xFF5A48C8)
                : const Color(0xFF9A740C);

        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: textColor.withValues(alpha: 0.35)),
              ),
              child: Text(
                matchedText.replaceAll(RegExp(r'[\(\)\[\]]'), '').trim(),
                style: TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ),
          ),
        );
      } else if (match.group(4) != null) {
        // Reference range: [Ref: 70 - 100]
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              decoration: BoxDecoration(
                color: const Color(0x121F3447),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: const Color(0x2E1F3447)),
              ),
              child: Text(
                matchedText.replaceAll(RegExp(r'[\[\]]'), '').trim(),
                style: const TextStyle(
                  fontFamily: AppTypography.fontMono,
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF425A6C),
                ),
              ),
            ),
          ),
        );
      } else if (match.group(6) != null) {
        for (final m in RegExp(r'\d+').allMatches(matchedText)) {
          spans.add(_sourceLink(int.parse(m.group(0)!)));
        }
      } else if (match.group(5) != null) {
        // Numeric measurement: e.g. 98 mg/dL
        spans.add(
          TextSpan(
            text: matchedText,
            style: baseStyle.copyWith(
              fontFamily: AppTypography.fontMono,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0F3A60),
            ),
          ),
        );
      }

      lastIndex = match.end;
    }

    if (lastIndex < rawText.length) {
      spans.add(TextSpan(text: rawText.substring(lastIndex)));
    }

    return spans;
  }

  /// A small numbered pill, like the badges in the history card.
  InlineSpan _sourceLink(int n) => WidgetSpan(
    alignment: PlaceholderAlignment.middle,
    child: Semantics(
      button: onSourceLinkTap != null,
      label: 'Source $n',
      child: GestureDetector(
        key: ValueKey('source-link-$n'),
        behavior: HitTestBehavior.opaque,
        onTap: onSourceLinkTap == null ? null : () => onSourceLinkTap!(n),
        child: Container(
          margin: const EdgeInsets.only(left: 2, right: 1),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: const Color(0x1F155E9F),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            '$n',
            style: const TextStyle(
              fontFamily: AppTypography.fontMono,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.accent,
            ),
          ),
        ),
      ),
    ),
  );

  List<_ContentBlock> _parseBlocks(String input) {
    final blocks = <_ContentBlock>[];
    final lines = input.split('\n');

    final currentParagraph = StringBuffer();

    void flushParagraph() {
      if (currentParagraph.isNotEmpty) {
        final text = currentParagraph.toString().trim();
        if (text.isNotEmpty) {
          blocks.add(_ContentBlock(_BlockType.paragraph, text));
        }
        currentParagraph.clear();
      }
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();

      if (line.isEmpty) {
        flushParagraph();
        continue;
      }

      if (line.startsWith('#')) {
        flushParagraph();
        final text = line.replaceFirst(RegExp(r'^#+\s*'), '');
        blocks.add(_ContentBlock(_BlockType.heading, text));
      } else if (line.startsWith('•') ||
          line.startsWith('- ') ||
          line.startsWith('* ') ||
          RegExp(r'^\d+\.\s+').hasMatch(line)) {
        flushParagraph();
        final text = line.replaceFirst(RegExp(r'^(?:[•\-\*]|\d+\.)\s*'), '');
        blocks.add(_ContentBlock(_BlockType.bullet, text));
      } else if (line.startsWith('Note:') ||
          line.startsWith('Important:') ||
          line.startsWith('Remember:')) {
        flushParagraph();
        blocks.add(_ContentBlock(_BlockType.note, line));
      } else {
        if (currentParagraph.isNotEmpty) {
          currentParagraph.write(' ');
        }
        currentParagraph.write(line);
      }
    }

    flushParagraph();
    return blocks;
  }
}

enum _BlockType {
  paragraph,
  heading,
  bullet,
  note,
}

class _ContentBlock {
  final _BlockType type;
  final String text;

  _ContentBlock(this.type, this.text);
}
