import 'dart:js_interop';
import 'dart:js_interop_unsafe';

JSObject? _sharedAudioContext;

JSObject? _ensureAudioContext() {
  if (_sharedAudioContext != null) return _sharedAudioContext;
  try {
    final ctor = (globalContext['AudioContext'] ??
            globalContext['webkitAudioContext'])
        as JSFunction?;
    if (ctor == null) return null;
    _sharedAudioContext = ctor.callAsConstructor<JSObject>();
    return _sharedAudioContext;
  } catch (_) {
    return null;
  }
}

void unlockWebAudio() {
  try {
    final ctx = _ensureAudioContext();
    if (ctx == null) return;
    final state = (ctx['state'] as JSString?)?.toDart;
    if (state == 'suspended') {
      ctx.callMethod<JSAny?>('resume'.toJS);
    }
  } catch (_) {}
}

void playWebTone({
  required double frequencyHz,
  required int durationMs,
  String waveType = 'sine',
  double volume = 0.2,
  int delayMs = 0,
}) {
  try {
    final ctx = _ensureAudioContext();
    if (ctx == null) return;
    final state = (ctx['state'] as JSString?)?.toDart;
    if (state == 'suspended') {
      ctx.callMethod<JSAny?>('resume'.toJS);
    }

    final currentTime = (ctx['currentTime'] as JSNumber?)?.toDartDouble ?? 0.0;
    final startTime = currentTime + (delayMs / 1000.0);
    final endTime = startTime + (durationMs / 1000.0);

    final osc = ctx.callMethod<JSObject>('createOscillator'.toJS);
    final gain = ctx.callMethod<JSObject>('createGain'.toJS);

    osc['type'] = waveType.toJS;
    final freqParam = osc['frequency'] as JSObject;
    freqParam['value'] = frequencyHz.toJS;

    final gainParam = gain['gain'] as JSObject;
    gainParam.callMethod<JSAny?>(
      'setValueAtTime'.toJS,
      volume.toJS,
      startTime.toJS,
    );
    gainParam.callMethod<JSAny?>(
      'exponentialRampToValueAtTime'.toJS,
      0.0001.toJS,
      endTime.toJS,
    );

    osc.callMethod<JSAny?>('connect'.toJS, gain);
    gain.callMethod<JSAny?>('connect'.toJS, ctx['destination']);
    osc.callMethod<JSAny?>('start'.toJS, startTime.toJS);
    osc.callMethod<JSAny?>('stop'.toJS, endTime.toJS);
  } catch (_) {}
}
