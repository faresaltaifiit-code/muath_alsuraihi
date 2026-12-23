import 'package:flutter/material.dart';

import '../../widgets/app_ask_sheet.dart';
import '../../widgets/app_design_widgets.dart';
import 'voice_share.dart';

/// Asks once, before the first Tasmee, whether recitations may be sent to us.
Future<void> askForVoice(BuildContext context) async {
  final agreed = await showAppAskSheet(
    context,
    icon: Icons.mic_none_rounded,
    title: 'ساهم في تحسين التسميع',
    text: 'بموافقتك يُرسل إلينا تسجيل تسميعك كاملًا، لنجعله أدق لك ولغيرك.',
    points: const [
      (Icons.person_off_outlined, 'بدون اسمك ولا موقعك'),
      (Icons.lock_outline_rounded, 'للتحسين فقط، ولا ننشر صوتك'),
      (Icons.toggle_off_outlined, 'يمكنك إيقافها في أي وقت'),
    ],
    yes: 'أوافق',
    no: 'ليس الآن',
  );
  await VoiceShare.answer(agreed);
}

/// Turns sharing on, or off, which deletes what was sent before.
Future<void> changeVoice(BuildContext context, bool on) async {
  if (on) return askForVoice(context);
  final sent = await VoiceShare.hasSent();
  await VoiceShare.answer(false);
  if (!sent) return;
  final done = await VoiceShare.deleteSent();
  if (!context.mounted) return;
  showAppMessage(
    context,
    done
        ? 'توقف الإرسال، وحُذفت تسجيلاتك.'
        : 'توقف الإرسال، وتُحذف تسجيلاتك عند اتصالك بالإنترنت.',
    done: done,
  );
}
