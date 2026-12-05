// Generates the app's sounds as 16-bit mono WAV files, so no audio needs to be
// downloaded or licensed:
//
//   android/app/src/main/res/raw/chime_bell.wav     end-of-session alarm (bell)
//   android/app/src/main/res/raw/chime_digital.wav  end-of-session alarm (beeps)
//   assets/sounds/noise_{white,pink,brown}.wav      seamless focus-noise loops
//
// Run from anywhere:  dart run tool/generate_sounds.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const int chimeRate = 22050;
const int noiseRate = 22050;
const double noiseSeconds = 12;
const double crossfadeSeconds = 0.75;

void main() {
  final root = File.fromUri(Platform.script).parent.parent.path;
  final raw = Directory('$root/android/app/src/main/res/raw')..createSync(recursive: true);
  final assets = Directory('$root/assets/sounds')..createSync(recursive: true);

  _writeWav('${raw.path}/chime_bell.wav', chimeRate, _normalize(_bell(), peak: 0.85));
  _writeWav('${raw.path}/chime_digital.wav', chimeRate, _normalize(_digital(), peak: 0.7));

  final rng = math.Random(42);
  _writeWav('${assets.path}/noise_white.wav', noiseRate, _loop(_white(rng), rms: 0.16));
  _writeWav('${assets.path}/noise_pink.wav', noiseRate, _loop(_pink(rng), rms: 0.18));
  _writeWav('${assets.path}/noise_brown.wav', noiseRate, _loop(_brown(rng), rms: 0.2));
  stdout.writeln('Sounds written to ${raw.path} and ${assets.path}');
}

// ---------------------------------------------------------------------------
// Chimes

/// Two "ding-dong" pairs of a soft bell (inharmonic partials, exponential decay).
Float64List _bell() {
  final out = Float64List((chimeRate * 3.8).round());
  const strikes = <(double, double)>[(0.0, 880.0), (0.45, 659.25), (1.5, 880.0), (1.95, 659.25)];
  const partials = <(double, double, double)>[
    // (frequency ratio, amplitude, decay time constant in seconds)
    (1.0, 1.0, 1.1),
    (2.0, 0.45, 0.7),
    (2.76, 0.3, 0.45),
    (4.07, 0.16, 0.3),
  ];
  for (final (start, freq) in strikes) {
    final s0 = (start * chimeRate).round();
    for (var i = s0; i < out.length; i++) {
      final t = (i - s0) / chimeRate;
      final attack = math.min(1.0, t / 0.004);
      var v = 0.0;
      for (final (ratio, amp, decay) in partials) {
        v += amp * math.exp(-t / decay) * math.sin(2 * math.pi * freq * ratio * t);
      }
      out[i] += v * attack;
    }
  }
  return out;
}

/// Two groups of four short beeps, like a kitchen timer.
Float64List _digital() {
  final out = Float64List((chimeRate * 2.1).round());
  const freq = 1046.5;
  const beep = 0.11, gap = 0.07, groupGap = 0.45;
  var t0 = 0.0;
  for (var group = 0; group < 2; group++) {
    for (var b = 0; b < 4; b++) {
      final s0 = (t0 * chimeRate).round();
      final n = (beep * chimeRate).round();
      for (var k = 0; k < n && s0 + k < out.length; k++) {
        final t = k / chimeRate;
        final fade = math.min(1.0, math.min(t, beep - t) / 0.005);
        final v = math.sin(2 * math.pi * freq * t) + 0.25 * math.sin(4 * math.pi * freq * t);
        out[s0 + k] += v * fade;
      }
      t0 += beep + gap;
    }
    t0 += groupGap;
  }
  return out;
}

// ---------------------------------------------------------------------------
// Noise (generated a little longer than needed; the extra tail is crossfaded
// into the start so the loop point is inaudible).

int get _noiseLength => (noiseRate * (noiseSeconds + crossfadeSeconds)).round();

Float64List _white(math.Random rng) =>
    Float64List.fromList(List.generate(_noiseLength, (_) => rng.nextDouble() * 2 - 1));

/// Paul Kellet's refined pink-noise filter.
Float64List _pink(math.Random rng) {
  final out = Float64List(_noiseLength);
  var b0 = 0.0, b1 = 0.0, b2 = 0.0, b3 = 0.0, b4 = 0.0, b5 = 0.0, b6 = 0.0;
  for (var i = 0; i < out.length; i++) {
    final w = rng.nextDouble() * 2 - 1;
    b0 = 0.99886 * b0 + w * 0.0555179;
    b1 = 0.99332 * b1 + w * 0.0750759;
    b2 = 0.96900 * b2 + w * 0.1538520;
    b3 = 0.86650 * b3 + w * 0.3104856;
    b4 = 0.55000 * b4 + w * 0.5329522;
    b5 = -0.7616 * b5 - w * 0.0168980;
    out[i] = b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362;
    b6 = w * 0.115926;
  }
  return out;
}

/// Leaky-integrated white noise (deep, rumbly "brown" noise).
Float64List _brown(math.Random rng) {
  final out = Float64List(_noiseLength);
  var last = 0.0;
  for (var i = 0; i < out.length; i++) {
    final w = rng.nextDouble() * 2 - 1;
    last = (last + 0.02 * w) / 1.02;
    out[i] = last;
  }
  return out;
}

Float64List _loop(Float64List x, {required double rms}) {
  final n = (noiseRate * noiseSeconds).round();
  final f = x.length - n;
  // Remove DC offset.
  final mean = x.reduce((a, b) => a + b) / x.length;
  for (var i = 0; i < x.length; i++) {
    x[i] -= mean;
  }
  final out = Float64List(n);
  for (var i = 0; i < n; i++) {
    if (i < f) {
      // Equal-power crossfade: the tail (which continues seamlessly from the
      // end of the loop) fades out while the head fades in.
      final a = i / f;
      out[i] = x[i] * math.sqrt(a) + x[n + i] * math.sqrt(1 - a);
    } else {
      out[i] = x[i];
    }
  }
  var sum = 0.0;
  for (final v in out) {
    sum += v * v;
  }
  final gain = rms / math.sqrt(sum / n);
  for (var i = 0; i < n; i++) {
    out[i] = (out[i] * gain).clamp(-0.95, 0.95);
  }
  return out;
}

// ---------------------------------------------------------------------------
// Helpers

Float64List _normalize(Float64List x, {required double peak}) {
  var max = 0.0;
  for (final v in x) {
    max = math.max(max, v.abs());
  }
  final gain = max == 0 ? 0.0 : peak / max;
  // Short fade-out so the file never ends on a click.
  final fade = (0.02 * chimeRate).round();
  for (var i = 0; i < x.length; i++) {
    final tail = x.length - 1 - i;
    x[i] *= gain * (tail < fade ? tail / fade : 1.0);
  }
  return x;
}

void _writeWav(String path, int rate, Float64List samples) {
  final data = ByteData(44 + samples.length * 2);
  void ascii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  data.setUint32(4, 36 + samples.length * 2, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  data.setUint32(16, 16, Endian.little); // PCM chunk size
  data.setUint16(20, 1, Endian.little); // PCM format
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little); // byte rate
  data.setUint16(32, 2, Endian.little); // block align
  data.setUint16(34, 16, Endian.little); // bits per sample
  ascii(36, 'data');
  data.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(44 + i * 2, (samples[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
  }
  File(path).writeAsBytesSync(data.buffer.asUint8List());
  stdout.writeln('  ${path.split(RegExp(r'[\\/]')).last}  ${(samples.length / rate).toStringAsFixed(1)} s');
}
