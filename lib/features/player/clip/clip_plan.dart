import '../../../data/models/surah_model.dart';
import '../../tasmee/ayah_audio.dart';

/// Ayahs that are heard, and so shown, together: one, or a few that the
/// recording does not tell apart.
typedef ClipPiece = ({int first, int last, AyahClip clip});

/// What of a recitation can be shared as a clip, and how much at once.
class ClipPlan {
  ClipPlan(AyahTimes times, this.surah, int ayahs) : pieces = _pieces(times, surah, ayahs);

  final SurahModel surah;
  final List<ClipPiece> pieces;

  /// Every ayah of the Quran is shorter; a longer clip is slow to make.
  static const longest = Duration(minutes: 3);

  static List<ClipPiece> _pieces(AyahTimes times, SurahModel surah, int ayahs) {
    final flow = times.flow(surah);
    return [
      for (final (index, piece) in flow.indexed)
        (
          first: piece.ayah,
          last: index + 1 < flow.length ? flow[index + 1].ayah - 1 : ayahs,
          // What is said before the first ayah is not part of it.
          clip: index == 0 ? times.clipFor(surah, piece.ayah) ?? piece.clip : piece.clip,
        ),
    ];
  }

  Duration length(int from, int to) =>
      pieces.sublist(from, to + 1).fold(Duration.zero, (sum, piece) => sum + piece.clip.duration);

  /// The last piece a clip that begins with [from] has room for.
  int furthest(int from) {
    var to = from;
    while (to + 1 < pieces.length && length(from, to + 1) <= longest) {
      to++;
    }
    return to;
  }

  /// The bytes of the recording from one piece to another, as one clip.
  AyahClip cut(int from, int to) {
    final first = pieces[from].clip;
    return (
      asset: first.asset,
      sha256: first.sha256,
      size: first.size,
      start: first.start,
      end: pieces[to].clip.end,
      duration: length(from, to),
    );
  }
}
