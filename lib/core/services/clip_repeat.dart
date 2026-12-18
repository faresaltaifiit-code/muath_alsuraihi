import '../constants/adhkar_audio.dart';
import '../../data/models/surah_model.dart';

/// How many times a short recitation is heard, and which of them is playing.
/// [times] is 1 without a repetition, and 0 when it goes on until it is stopped.
typedef ClipRepeat = ({int times, int time});

const noClipRepeat = (times: 1, time: 1);

/// What follows the end of a hearing, or null when that was the last one.
ClipRepeat? nextClipHearing(ClipRepeat now) =>
    now.times == 0 || now.time < now.times
        ? (times: now.times, time: now.time + 1)
        : null;

bool repeatsAsClip(SurahModel? audio) => audio?.id == kSakinahAudio.id;
