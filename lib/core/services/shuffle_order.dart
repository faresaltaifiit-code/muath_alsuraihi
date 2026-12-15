import 'dart:math';

/// The random listening order shared by the phone and the car.
///
/// Every item is heard once before any item repeats, and going back follows
/// what was actually heard instead of picking another random item.
class RecitationShuffle {
  RecitationShuffle({Random? random}) : _random = random ?? Random();

  final Random _random;
  List<String> _items = const [];
  final List<String> _order = [];
  int _cursor = 0;

  bool covers(List<String> items) {
    final unique = items.toSet();
    return _order.isNotEmpty &&
        unique.length == _items.length &&
        unique.containsAll(_items);
  }

  void start(List<String> items, String current) {
    _items = items.toSet().toList();
    _cursor = 0;
    _order
      ..clear()
      ..add(current)
      ..addAll(_items.where((item) => item != current).toList()
        ..shuffle(_random));
    _addRoundIfFinished();
  }

  List<String> get upcoming =>
      _order.isEmpty ? const [] : _order.sublist(_cursor + 1);

  String? get previous => _cursor > 0 ? _order[_cursor - 1] : null;

  void stepBack() {
    if (_cursor > 0) _cursor--;
  }

  /// Marks [item] as the one playing now, whether it came from this order or
  /// was chosen by the listener.
  void moveTo(String item) {
    if (_order.isEmpty || !_items.contains(item) || _order[_cursor] == item) {
      return;
    }
    final next = _order.indexOf(item, _cursor + 1);
    if (next >= 0) _order.removeAt(next);
    _order.insert(++_cursor, item);
    _addRoundIfFinished();
  }

  void _addRoundIfFinished() {
    if (_cursor < _order.length - 1 || _items.length < 2) return;
    final round = [..._items]..shuffle(_random);
    if (round.first == _order.last) round.add(round.removeAt(0));
    _order.addAll(round);
  }
}
