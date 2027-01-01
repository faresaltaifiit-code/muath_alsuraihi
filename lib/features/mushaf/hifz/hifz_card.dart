import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/hifz_repeat.dart';
import '../../../providers/player_provider.dart';
import '../../../widgets/audio_options.dart' as audio;

/// What is being repeated, with its controls. [compact] is one line, for a
/// page read without tools. Shows nothing when no repetition is running.
class HifzCard extends StatelessWidget {
  const HifzCard({super.key, this.compact = false, this.onSettings, this.onTap});
  final bool compact;
  final VoidCallback? onSettings, onTap;

  static String status(HifzPlan plan, HifzState state) {
    final ayah = [if (plan.lastSurah != plan.surah) 'سورة ${plan.nameOf(state.surah)}', 'الآية ${state.ayah}'].join(' · ');
    if (state.failed) return 'تعذر جلب الآية ${state.ayah}. تأكد من الإنترنت ثم أعد التشغيل.';
    if (state.done) return '${plan.flows ? 'اكتمل المقطع' : 'اكتمل التكرار'}. اضغط التشغيل لتعيده.';
    if (state.held) return '$ayah · تتكرر حتى توقفها';
    return [
      ayah,
      if (plan.each > 1) 'المرة ${state.time} من ${plan.each}',
      if (plan.rounds == HifzPlan.endless) 'الجولة ${state.round}'
      else if (plan.rounds > 1) 'الجولة ${state.round} من ${plan.rounds}',
    ].join(' · ');
  }

  static String speedLabel(double speed) =>
      '\u2066×${speed.toString().replaceFirst(RegExp(r'\.0$'), '')}\u2069';

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider?>();
    final state = player?.hifz.value;
    final plan = player?.hifzPlan;
    if (player == null || state == null || plan == null) return const SizedBox.shrink();
    final radius = BorderRadius.circular(compact ? 18 : 24);
    return Container(
      key: const ValueKey('hifz-card'),
      margin: EdgeInsets.fromLTRB(12, compact ? 4 : 8, 12, compact ? 4 : 10),
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: const LinearGradient(
          begin: AlignmentDirectional.centerStart, end: AlignmentDirectional.centerEnd,
          colors: [AppColors.emerald, AppColors.forestGreen])),
      child: Material(color: Colors.transparent, child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: compact ? _line(player, plan, state) : _full(player, plan, state))),
    );
  }

  Widget _play(PlayerProvider player, double size) {
    final playing = player.hifzPlaying;
    return IconButton(
      tooltip: playing ? 'إيقاف مؤقت' : 'تشغيل',
      style: IconButton.styleFrom(backgroundColor: AppColors.softGold, foregroundColor: AppColors.forestGreen,
          fixedSize: Size.square(size), minimumSize: Size.square(size), padding: EdgeInsets.zero, iconSize: size * .6),
      onPressed: player.toggleHifz,
      icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded));
  }

  Widget _close(PlayerProvider player, HifzPlan plan) => IconButton(tooltip: plan.flows ? 'إنهاء الاستماع' : 'إنهاء التكرار', color: Colors.white,
      onPressed: player.stopHifz, icon: const Icon(Icons.close_rounded));

  Widget _line(PlayerProvider player, HifzPlan plan, HifzState state) => SizedBox(height: 48, child: Row(children: [
    const SizedBox(width: 6),
    _play(player, 36),
    const SizedBox(width: 8),
    Expanded(child: Text('${plan.lastSurah != plan.surah ? '' : '${plan.name} · '}${status(plan, state)}', maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: AppText.body, color: Colors.white))),
    _close(player, plan),
  ]));

  Widget _full(PlayerProvider player, HifzPlan plan, HifzState state) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 6, 10),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(plan.title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontFamily: AppFonts.title, fontSize: AppText.card, height: 1.4, color: Colors.white)),
          Text(status(plan, state), maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: AppText.small, color: AppColors.softGold)),
        ])),
        if (onSettings != null) IconButton(tooltip: plan.flows ? 'تغيير النطاق' : 'تغيير التكرار', color: Colors.white,
            onPressed: onSettings, icon: const Icon(Icons.tune_rounded)),
        _close(player, plan),
      ]),
      const SizedBox(height: 4),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        IconButton(tooltip: 'السرعة', constraints: const BoxConstraints.tightFor(width: 56, height: 48), padding: EdgeInsets.zero,
          onPressed: () => player.changeSpeed(audio.nextSpeed(player.speed, audio.kRecitationSpeeds)),
          icon: FittedBox(child: Text(speedLabel(player.speed),
              style: const TextStyle(fontSize: AppText.row, fontWeight: FontWeight.w700, color: Colors.white)))),
        IconButton(tooltip: 'الآية السابقة', color: Colors.white, iconSize: 32,
            onPressed: () => player.stepHifz(-1), icon: const Icon(Icons.skip_previous_rounded)),
        _play(player, 52),
        IconButton(tooltip: 'الآية التالية', color: Colors.white, iconSize: 32,
            onPressed: () => player.stepHifz(1), icon: const Icon(Icons.skip_next_rounded)),
        IconButton(tooltip: state.held ? 'متابعة الآيات' : 'كرّر هذه الآية', iconSize: 26,
            color: state.held ? AppColors.softGold : Colors.white,
            onPressed: () => player.holdHifz(!state.held),
            icon: Icon(state.held ? Icons.repeat_one_rounded : Icons.repeat_rounded)),
      ]),
    ]));
}
