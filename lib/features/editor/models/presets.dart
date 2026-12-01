import 'package:flutter/material.dart';

List<double> _sat(double s) {
  final inv = 1 - s;
  final r = 0.2126 * inv, g = 0.7152 * inv, b = 0.0722 * inv;
  return [r + s, g, b, 0, 0, r, g + s, b, 0, 0, r, g, b + s, 0, 0, 0, 0, 0, 1, 0];
}

class VisualPreset {
  final String id, name, ffmpeg;
  final bool premium;
  final List<double> matrix;
  const VisualPreset(this.id, this.name, this.ffmpeg, this.matrix, {this.premium = false});
  ColorFilter get colorFilter => ColorFilter.matrix(matrix);
}

final kFilters = <VisualPreset>[
  const VisualPreset('warm', 'Warm', 'colorbalance=rs=0.08:bs=-0.08',
      [1.1, 0, 0, 0, 10, 0, 1, 0, 0, 0, 0, 0, 0.88, 0, -8, 0, 0, 0, 1, 0]),
  const VisualPreset('cool', 'Cool', 'colorbalance=rs=-0.08:bs=0.1',
      [0.92, 0, 0, 0, -6, 0, 1, 0, 0, 0, 0, 0, 1.12, 0, 10, 0, 0, 0, 1, 0]),
  const VisualPreset('mono', 'Mono', 'hue=s=0',
      [0.2126, 0.7152, 0.0722, 0, 0, 0.2126, 0.7152, 0.0722, 0, 0, 0.2126, 0.7152, 0.0722, 0, 0, 0, 0, 0, 1, 0]),
  VisualPreset('vivid', 'Vivid', 'eq=saturation=1.4:contrast=1.05', _sat(1.4)),
  const VisualPreset('fade', 'Fade', 'eq=contrast=0.85:brightness=0.06:saturation=0.8',
      [0.85, 0, 0, 0, 28, 0, 0.85, 0, 0, 28, 0, 0, 0.85, 0, 28, 0, 0, 0, 1, 0]),
  const VisualPreset('noir', 'Noir', 'hue=s=0,eq=contrast=1.3:brightness=-0.05',
      [0.28, 0.93, 0.09, 0, -35, 0.28, 0.93, 0.09, 0, -35, 0.28, 0.93, 0.09, 0, -35, 0, 0, 0, 1, 0],
      premium: true),
  const VisualPreset('cinema', 'Cinema',
      'eq=contrast=1.15:saturation=1.1,colorbalance=rs=0.06:bs=-0.04:rh=0.05:bh=-0.03',
      [1.12, 0, 0, 0, 4, 0, 1.05, 0, 0, 0, 0, 0, 0.96, 0, -4, 0, 0, 0, 1, 0],
      premium: true),
];

VisualPreset? visualPresetById(String? id) {
  for (final p in kFilters) {
    if (p.id == id) return p;
  }
  return null;
}

/// Time-ranged effects on the Effects track. Each maps to an FFmpeg filter that
/// supports timeline editing (`enable=between(t,a,b)`).
class EffectPreset {
  final String id, name, filter;
  final List<String> opts;
  final bool premium;
  const EffectPreset(this.id, this.name, this.filter, this.opts, {this.premium = false});

  String ffmpegFor(String startSec, String endSec) {
    final all = [...opts, "enable='between(t,$startSec,$endSec)'"];
    return '$filter=${all.join(':')}';
  }
}

const kEffects = <EffectPreset>[
  EffectPreset('blur', 'Blur', 'gblur', ['sigma=12']),
  EffectPreset('flash', 'Flash', 'eq', ['brightness=0.35']),
  EffectPreset('grain', 'Film grain', 'noise', ['alls=25', 'allf=t']),
  EffectPreset('invert', 'Invert', 'negate', [], premium: true),
];

EffectPreset? effectPresetById(String? id) {
  for (final p in kEffects) {
    if (p.id == id) return p;
  }
  return null;
}
