import 'package:flutter/material.dart';

/// Covers the chapter editor while the server works on the audio files.
class ChapterJobOverlay extends StatelessWidget {
  final String text;

  /// 0 to 1, or null for a moving bar.
  final double? progress;

  const ChapterJobOverlay({super.key, required this.text, required this.progress});

  @override
  Widget build(BuildContext context) {
    final done = progress;
    return ColoredBox(
      color: const Color(0x88000000),
      child: Center(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SizedBox(
              width: 260,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(text, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  LinearProgressIndicator(value: done),
                  if (done != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${(done * 100).round()}%',
                      style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
