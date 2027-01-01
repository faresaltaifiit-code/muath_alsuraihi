import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/arabic_date.dart';
import '../../../core/utils/arabic_clock.dart';
import '../../../core/utils/contact_picker.dart';
import '../../../widgets/app_design_widgets.dart';
import '../data/dear.dart';
import 'siraj_keeper.dart';
import 'siraj_parts.dart';

/// The pages that stand open on someone who was deleted are closed with this.
const _gone = Object();

/// Opens the page that adds someone to [section], or changes [dear]. True
/// where [dear] was deleted.
Future<bool> openDearForm(BuildContext context, SirajSection section, {Dear? dear}) async {
  if (dear == null && sirajKeeper.value.isFull(section)) {
    showAppMessage(context, switch (section) {
      SirajSection.tree => 'امتلأت الشجرة: ${Siraj.most[section]} غصنًا',
      _ => 'وصلت إلى أكثر عدد: ${Siraj.most[section]}',
    });
    return false;
  }
  final done = await Navigator.of(context).push<Object>(
      MaterialPageRoute(builder: (_) => DearForm(section: section, dear: dear)));
  return identical(done, _gone);
}

class DearForm extends StatefulWidget {
  const DearForm({super.key, required this.section, this.dear});
  final SirajSection section;
  final Dear? dear;

  @override
  State<DearForm> createState() => _DearFormState();
}

class _DearFormState extends State<DearForm> {
  late Dear _dear = widget.dear ??
      Dear(
        slot: sirajKeeper.value.freeSlot,
        section: widget.section,
        name: '',
        since: sirajNow,
        bond: widget.section == SirajSection.tree ? Bond.mother : Bond.grandfather,
        wish: Wish.parents,
        every: widget.section == SirajSection.unseen ? Every.day : Every.week,
        minutes: widget.section == SirajSection.unseen ? 21 * 60 : 17 * 60,
      );
  late final _name = TextEditingController(text: _dear.name);
  late final _phone = TextEditingController(text: _dear.phone);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Dear get _written => _dear.copyWith(
      name: _dear.parents ? 'والداي' : _name.text.trim(),
      phone: () => _phone.text.trim().isEmpty ? null : _phone.text.trim());

  Future<void> _contact() async {
    try {
      final picked = await pickContact();
      if (picked == null || !mounted) return;
      setState(() {
        if (picked.name.isNotEmpty) _name.text = picked.name.characters.take(30).toString();
        _phone.text = picked.phone ?? '';
      });
    } on PlatformException {
      if (mounted) showAppMessage(context, 'تعذر فتح جهات الاتصال. اكتب الاسم بنفسك');
    } on MissingPluginException {
      if (mounted) showAppMessage(context, 'تعذر فتح جهات الاتصال. اكتب الاسم بنفسك');
    }
  }

  Future<void> _time() async {
    final time = await showTimePicker(context: context,
        initialTime: TimeOfDay(hour: _dear.minutes ~/ 60, minute: _dear.minutes % 60));
    if (time != null && mounted) {
      setState(() => _dear = _dear.copyWith(minutes: time.hour * 60 + time.minute));
    }
  }

  Future<void> _day() async {
    final day = await showAppChoice<int>(context, title: 'في أي يوم؟', selected: _dear.weekday, options: {
      for (final day in const [6, 7, 1, 2, 3, 4, 5]) day: arabicWeekdays[day - 1],
    });
    if (day != null && mounted) setState(() => _dear = _dear.copyWith(weekday: day));
  }

  Future<void> _words() async {
    final words = await askSirajWords(context, title: 'نص الدعاء', hint: 'اكتب دعاءك',
        words: _dear.words, without: 'ارجع للمقترح');
    if (words != null && mounted) {
      setState(() => _dear = _dear.copyWith(words: () => words.isEmpty ? null : words));
    }
  }

  void _save() {
    final dear = _written;
    sirajKeeper.save(context, sirajKeeper.value.withDear(dear), ask: widget.dear == null);
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        icon: Icons.delete_outline_rounded,
        title: 'حذف ${_dear.title}؟',
        content: const Text('يُحذف الاسم وتذكيره من هذا الجوال.'),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('احذف')),
          OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    sirajKeeper.save(context, sirajKeeper.value.without(_dear.slot));
    Navigator.of(context).pop(_gone);
  }

  @override
  Widget build(BuildContext context) {
    final tree = widget.section == SirajSection.tree, unseen = widget.section == SirajSection.unseen;
    final short = sirajShort(context), low = short ? 47.0 : 64.0, gap = SizedBox(height: short ? 6.0 : 10.0);
    final bonds = tree ? Bond.kin : Bond.values;
    final every = tree
        ? const [Every.day, Every.week, Every.month, Every.feasts]
        : unseen ? const [Every.day, Every.otherDay, Every.week] : const [Every.day, Every.week, Every.month];
    return SirajPage(
      title: switch ((widget.section, widget.dear)) {
        (_, final dear?) => dear.title,
        (SirajSection.tree, _) => 'اغرس غصنًا',
        (SirajSection.unseen, _) => 'أضف شخصًا',
        (SirajSection.departed, _) => 'أضف راحلًا',
      },
      actions: [
        if (widget.dear != null)
          IconButton(tooltip: 'حذف', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
      ],
      button: SirajButton(tree && widget.dear == null ? 'اغرس' : 'حفظ',
          tree && widget.dear == null ? Icons.eco_rounded : Icons.check_rounded, _written.named ? _save : null),
      children: [
        if (unseen) ...[
          const SirajLabel('لمن الدعاء؟'),
          AppTabs<Wish>(
            tabs: {for (final wish in Wish.values) wish: wish == Wish.any ? 'شخص آخر' : wish.word},
            selected: _dear.wish,
            onSelected: (wish) => setState(() => _dear = _dear.copyWith(wish: wish)),
          ),
        ],
        if (!_dear.parents) ...[
          const SirajLabel('الاسم'),
          SirajField(controller: _name, hint: unseen ? 'مثل: خالد' : 'مثل: أحمد', icon: Icons.person_outline_rounded,
              onChanged: () => setState(() {})),
        ],
        if (tree) ...[
          gap,
          SirajField(controller: _phone, hint: 'الجوال (اختياري)', icon: Icons.call_outlined,
              longest: 20, keyboard: TextInputType.phone),
          gap,
          AppListCard(children: [
            AppListRow(icon: Icons.contacts_rounded, title: 'اختره من جهات الاتصال',
                subtitle: 'شخص واحد تختاره أنت', height: low, oneLine: true, onTap: _contact),
          ]),
        ],
        if (!unseen && short) ...[
          gap,
          AppListCard(children: [
            AppListRow(icon: Icons.family_restroom_rounded, color: AppColors.goldAccent, title: 'صلته بك', height: low,
                trailing: _Value(_dear.bond.word), onTap: () async {
              final bond = await showAppChoice<Bond>(context, title: 'صلته بك', selected: _dear.bond,
                  options: {for (final bond in bonds) bond: bond.word});
              if (bond != null && mounted) setState(() => _dear = _dear.copyWith(bond: bond));
            }),
          ]),
        ] else if (!unseen) ...[
          const SirajLabel('صلته بك'),
          Wrap(spacing: 7, runSpacing: 7, children: [
            for (final bond in bonds)
              AppFilterChip(label: bond.word, selected: bond == _dear.bond,
                  onSelected: () => setState(() => _dear = _dear.copyWith(bond: bond))),
          ]),
        ],
        SirajLabel(tree ? 'كم مرة تصله؟' : 'متى أذكّرك؟'),
        AppTabs<Every>(
          tabs: {for (final every in every) every: every.word},
          selected: _dear.every,
          onSelected: (every) => setState(() => _dear = _dear.copyWith(every: every)),
        ),
        if (!tree) ...[
          gap,
          AppListCard(children: [
            if (_dear.every == Every.week)
              AppListRow(icon: Icons.event_rounded, title: 'اليوم', height: low, onTap: _day,
                  trailing: _Value(arabicWeekdays[_dear.weekday - 1])),
            AppListRow(sign: AppSign.clock, title: 'وقت التذكير', height: low, onTap: _time,
                trailing: _Value(arabicClock(_dear.minutes ~/ 60, _dear.minutes % 60))),
            AppListRow(sign: AppSign.hands, color: AppColors.goldAccent, title: 'نص الدعاء', height: low,
                trailing: _Value(_dear.words == null ? 'مقترح' : 'من كتابتك'), onTap: _words),
          ]),
        ],
        if (widget.dear == null) ...[gap, SirajLock(tree ? 'الأسماء والأرقام' : 'الأسماء')],
        const SizedBox(height: 4),
      ],
    );
  }
}

class _Value extends StatelessWidget {
  const _Value(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: Theme.of(context).textTheme.bodyLarge
      ?.copyWith(fontWeight: FontWeight.w700, color: sirajInk(context)));
}
