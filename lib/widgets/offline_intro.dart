import 'package:flutter/material.dart';
import 'package:muath_alsuraihi/core/utils/ready_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OfflineIntro extends StatefulWidget {
  const OfflineIntro({
    super.key,
    required this.storageKey,
    required this.message,
    this.foregroundColor,
  });

  final String storageKey;
  final String message;
  final Color? foregroundColor;

  @override
  State<OfflineIntro> createState() => _OfflineIntroState();
}

class _OfflineIntroState extends State<OfflineIntro> {
  late final _preferences = SharedPreferences.getInstance();
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SharedPreferences>(
      initialData: readyPreferences,
      future: _preferences,
      builder: (context, snapshot) {
        final prefs = snapshot.data;

        if (prefs == null ||
            _dismissed ||
            prefs.getBool(widget.storageKey) == true) {
          return const SizedBox.shrink();
        }

        final theme = Theme.of(context);
        final color = widget.foregroundColor ?? theme.colorScheme.primary;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Icon(Icons.info_outline, color: color, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: widget.foregroundColor,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: color),
                onPressed: () async {
                  final saved = await prefs.setBool(
                    widget.storageKey, true,
                  );

                  if (mounted && saved) {
                    setState(() => _dismissed = true);
                  }
                },
                child: const Text('فهمت'),
              ),
            ],
          ),
        );
      },
    );
  }
}