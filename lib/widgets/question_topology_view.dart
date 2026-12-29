import 'package:flutter/material.dart';

class QuestionTopologyView extends StatelessWidget {
  final List<String> labels;
  final bool arabic;

  const QuestionTopologyView({
    super.key,
    required this.labels,
    this.arabic = false,
  });

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) return const SizedBox.shrink();
    final text = labels.join(' → ');
    final title = arabic ? 'مسار الشبكة' : 'Network path';
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$title: $text',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          text,
          textDirection: TextDirection.ltr,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    );
  }
}
