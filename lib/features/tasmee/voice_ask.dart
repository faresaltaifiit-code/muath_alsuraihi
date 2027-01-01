import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/constants/app_colors.dart';
import '../../widgets/app_design_widgets.dart';
import 'voice_share.dart';

/// Asks once, before the first Tasmee, whether recitations may be sent to us.
Future<void> askForVoice(BuildContext context) async {
  final agreed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    builder: (_) => const _VoiceAsk(),
  );
  await VoiceShare.answer(agreed ?? false);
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

class _VoiceAsk extends StatelessWidget {
  const _VoiceAsk();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : AppColors.forestGreen;
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          TintedIconTile(
            icon: icon,
            color: dark ? AppColors.softGold : AppColors.emerald,
            size: 38,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: AppText.row, height: 1.4, color: ink),
            ),
          ),
        ],
      ),
    );
    const label = TextStyle(
      fontFamily: AppFonts.text,
      fontSize: AppText.row,
      fontWeight: FontWeight.w700,
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (MediaQuery.sizeOf(context).height >= 700) ...[
              const Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.forestGreen,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(
                    dimension: 76,
                    child: Icon(
                      Icons.mic_none_rounded,
                      color: AppColors.softGold,
                      size: 40,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            Text(
              'ساهم في تحسين التسميع',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.title,
                fontSize: AppText.page,
                height: 1.5,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'بموافقتك يُرسل إلينا تسجيل تسميعك كاملًا، لنجعله أدق لك ولغيرك.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppText.row,
                height: 1.6,
                color: ink.withValues(alpha: .8),
              ),
            ),
            const SizedBox(height: 14),
            point(Icons.person_off_outlined, 'بدون اسمك ولا موقعك'),
            point(Icons.lock_outline_rounded, 'للتحسين فقط، ولا ننشر صوتك'),
            point(Icons.toggle_off_outlined, 'يمكنك إيقافها في أي وقت'),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.forestGreen,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 54),
                shape: const StadiumBorder(),
                textStyle: label,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('أوافق'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: ink,
                minimumSize: const Size(0, 54),
                shape: const StadiumBorder(),
                textStyle: label,
              ),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('ليس الآن'),
            ),
          ],
        ),
      ),
    );
  }
}
