import 'package:flutter/material.dart';

class QuestionTopologyView extends StatelessWidget {
  final List<String> labels;

  const QuestionTopologyView({super.key, required this.labels});

  @override
  Widget build(BuildContext context) {
    if (labels.length != 3) return const SizedBox.shrink();
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Chip(label: Text(labels.first)),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.remove, size: 14),
                Text(labels[1]),
                const Icon(Icons.remove, size: 14),
              ],
            ),
            Chip(label: Text(labels.last)),
          ],
        ),
      ),
    );
  }
}
