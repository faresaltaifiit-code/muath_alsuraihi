import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/constants/app_colors.dart';

/// Where the widgets of the app are placed: small phones that show the lock
/// screen, which only the iPhone has widgets on, and the home screen.
class WelcomeWidgetsPreview extends StatelessWidget {
  const WelcomeWidgetsPreview({super.key});

  static const _style = TextStyle(
      fontFamily: AppFonts.text, color: Colors.white, fontSize: 10, height: 1.3);

  @override
  Widget build(BuildContext context) {
    final lockScreen = Theme.of(context).platform == TargetPlatform.iOS;
    // A picture: it keeps its shape whatever the size of the text is.
    return MediaQuery.withNoTextScaling(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (lockScreen) ...[
            const _Phone(
              name: 'شاشة القفل',
              colors: [Color(0xFF1E5E4C), Color(0xFF0B2A20)],
              child: _LockScreen(),
            ),
            const SizedBox(width: 20),
          ],
          const _Phone(
            name: 'الشاشة الرئيسية',
            colors: [Color(0xFFCFE3DA), Color(0xFF8FB9AA)],
            child: _HomeScreen(),
          ),
        ],
      ),
    );
  }
}

class _Phone extends StatelessWidget {
  const _Phone({required this.name, required this.colors, required this.child});
  final String name;
  final List<Color> colors;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 156,
              height: 286,
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: AppColors.darkBorder, width: 5),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: colors,
                ),
              ),
              child: DefaultTextStyle(
                  style: WelcomeWidgetsPreview._style, child: child),
            ),
          ),
          const SizedBox(height: 8),
          Text(name,
              style: Theme.of(context)
                  .textTheme
                  .bodyLarge
                  ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700)),
        ],
      );
}

class _LockScreen extends StatelessWidget {
  const _LockScreen();

  static const _amiri = TextStyle(
      fontFamily: AppFonts.sacred, fontWeight: FontWeight.w700, fontSize: 14, height: 1.6);

  Widget _box(List<Widget> children) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .13),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(children: children),
      );

  @override
  Widget build(BuildContext context) => Column(children: [
        const SizedBox(height: 10),
        const Text('1:23',
            style: TextStyle(
                fontSize: 44, height: 1.2, fontWeight: FontWeight.w700)),
        _box([
          const Row(children: [
            Text('العصر', style: _amiri),
            SizedBox(width: 6),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: Text('الأذان 2:48'),
              ),
            ),
          ]),
          const SizedBox(height: 3),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: .62,
              minHeight: 4,
              color: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: .28),
            ),
          ),
          const SizedBox(height: 4),
          const Text('بقي 1:24:10',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        ]),
        _box(const [
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('﴿ إِنَّ مَعَ ٱلْعُسْرِ يُسْرًا ﴾', style: _amiri)),
          Text('الشرح: 6', style: TextStyle(fontSize: 9)),
        ]),
      ]);
}

class _HomeScreen extends StatelessWidget {
  const _HomeScreen();

  static const _icon = 25.0;
  static const _gap = 9.0;

  Widget _app() => Container(
        width: _icon,
        height: _icon,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .5),
          borderRadius: BorderRadius.circular(8),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(children: [
        const Text('1:23',
            style: TextStyle(
                color: AppColors.lightText,
                fontSize: 9,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Image.asset('assets/images/widget-prayer.png', width: 127),
        const SizedBox(height: _gap),
        SizedBox(
          width: 127,
          child: Wrap(spacing: _gap, runSpacing: _gap, children: [
            Image.asset('assets/images/widget-khatma.png',
                width: _icon * 2 + _gap, height: _icon * 2 + _gap),
            SizedBox(
              width: _icon * 2 + _gap,
              child: Wrap(spacing: _gap, runSpacing: _gap, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset('assets/images/app-icon.png',
                      width: _icon, height: _icon),
                ),
                for (var i = 0; i < 3; i++) _app(),
              ]),
            ),
            for (var i = 0; i < 8; i++) _app(),
          ]),
        ),
      ]);
}
