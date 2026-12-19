import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../../widgets/app_design_widgets.dart';

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});
  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  static const endpoint = String.fromEnvironment('FEEDBACK_ENDPOINT');
  static const _limit = 2000;
  final _message = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final message = _message.text.trim();
    if (message.isEmpty || message.length > _limit) {
      setState(() => _error = 'اكتب ملاحظتك، بحد أقصى $_limit حرف.');
      return;
    }
    if (endpoint.isEmpty) {
      setState(() => _error = 'خدمة الملاحظات غير متاحة حاليًا.');
      return;
    }
    setState(() { _sending = true; _error = null; });
    try {
      final result = await http.post(Uri.parse(endpoint),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'message': message})).timeout(const Duration(seconds: 20));
      final data = jsonDecode(result.body);
      if (result.statusCode != 200 || data is! Map || data['ok'] != true) {
        throw StateError('send failed');
      }
      if (!mounted) return;
      _message.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('شكرًا، تم إرسال ملاحظتك.')));
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر إرسال الملاحظة. تحقق من الاتصال وحاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('الملاحظات والاقتراحات')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
        children: [
          const GreenHeader(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'رأيك يهمّنا',
            subtitle: 'شاركنا اقتراحك أو المشكلة التي واجهتك',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _message,
            maxLength: _limit,
            minLines: 7,
            maxLines: 12,
            enabled: !_sending,
            textInputAction: TextInputAction.newline,
            buildCounter: (context, {required currentLength, required isFocused, required maxLength}) => null,
            decoration: InputDecoration(
              hintText: 'اكتب ملاحظتك هنا',
              fillColor: theme.colorScheme.surface,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 14),
            child: Row(children: [
              Expanded(child: Text('لا تكتب معلومات حساسة', style: theme.textTheme.bodyMedium)),
              ValueListenableBuilder(
                valueListenable: _message,
                builder: (context, value, _) => Text(
                  '${value.text.characters.length}/$_limit',
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ]),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_error!, textAlign: TextAlign.center,
                style: TextStyle(color: theme.colorScheme.error)),
            ),
          FilledButton(
            style: mainButtonStyle,
            onPressed: _sending ? null : _send,
            child: Text(_sending ? 'جارٍ الإرسال…' : 'إرسال'),
          ),
        ],
      ),
    );
  }
}
