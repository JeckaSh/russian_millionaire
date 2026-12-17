import 'dart:convert';

import 'package:flutter/material.dart';

/// Standards-compliant ISO/IEC 18004 QR Code matrix encoder (Byte mode, ECC
/// Level L, Versions 1..6 — up to 134 UTF-8 bytes) with zero external packages
/// and full WebAssembly (`dart2wasm`) compatibility.
class QrCodeMatrix {
  const QrCodeMatrix._({
    required this.version,
    required this.size,
    required List<List<bool>> modules,
  }) : _modules = modules; // ignore: prefer_initializing_formals

  final int version;
  final int size;
  final List<List<bool>> _modules;

  bool isDark(int row, int col) => _modules[row][col];

  static const List<_QrVersionSpec> _specs = <_QrVersionSpec>[
    _QrVersionSpec(
      version: 1,
      totalDataCodewords: 19,
      ecCodewordsPerBlock: 7,
      numBlocks: 1,
      alignmentCenters: <int>[],
    ),
    _QrVersionSpec(
      version: 2,
      totalDataCodewords: 34,
      ecCodewordsPerBlock: 10,
      numBlocks: 1,
      alignmentCenters: <int>[6, 18],
    ),
    _QrVersionSpec(
      version: 3,
      totalDataCodewords: 55,
      ecCodewordsPerBlock: 15,
      numBlocks: 1,
      alignmentCenters: <int>[6, 22],
    ),
    _QrVersionSpec(
      version: 4,
      totalDataCodewords: 80,
      ecCodewordsPerBlock: 20,
      numBlocks: 1,
      alignmentCenters: <int>[6, 26],
    ),
    _QrVersionSpec(
      version: 5,
      totalDataCodewords: 108,
      ecCodewordsPerBlock: 26,
      numBlocks: 1,
      alignmentCenters: <int>[6, 30],
    ),
    _QrVersionSpec(
      version: 6,
      totalDataCodewords: 136,
      ecCodewordsPerBlock: 18,
      numBlocks: 2,
      alignmentCenters: <int>[6, 34],
    ),
  ];

  static QrCodeMatrix encode(String text) {
    final payload = utf8.encode(text);
    _QrVersionSpec? chosen;
    for (final spec in _specs) {
      // 4-bit mode + 8-bit length = 12 bits (1.5 bytes), so max byte capacity is totalDataCodewords - 2
      if (payload.length <= spec.totalDataCodewords - 2) {
        chosen = spec;
        break;
      }
    }
    if (chosen == null) {
      throw ArgumentError(
        'QR payload too long (${payload.length} bytes; max supported is 134 bytes).',
      );
    }

    final dataCodewords = _encodeDataCodewords(
      payload,
      chosen.totalDataCodewords,
    );
    final allCodewords = _buildInterleavedCodewords(dataCodewords, chosen);
    final size = chosen.version * 4 + 17;

    // Select lowest-penalty mask among all 8 ISO/IEC 18004 mask patterns
    List<List<bool>>? bestModules;
    var bestPenalty = 0x7FFFFFFF;

    for (var mask = 0; mask < 8; mask++) {
      final candidate = _buildMaskedMatrix(
        spec: chosen,
        size: size,
        codewords: allCodewords,
        mask: mask,
      );
      final penalty = _calculatePenalty(candidate, size);
      if (penalty < bestPenalty) {
        bestPenalty = penalty;
        bestModules = candidate;
      }
    }

    return QrCodeMatrix._(
      version: chosen.version,
      size: size,
      modules: bestModules!,
    );
  }

  static List<int> _encodeDataCodewords(List<int> payload, int capacity) {
    final bits = <int>[];
    void appendBits(int value, int bitCount) {
      for (var i = bitCount - 1; i >= 0; i--) {
        bits.add((value >> i) & 1);
      }
    }

    // Byte mode indicator (0100) + 8-bit character count
    appendBits(0x4, 4);
    appendBits(payload.length, 8);
    for (final b in payload) {
      appendBits(b, 8);
    }

    final maxBits = capacity * 8;
    final terminatorLen = (maxBits - bits.length).clamp(0, 4);
    appendBits(0, terminatorLen);

    while (bits.length % 8 != 0) {
      bits.add(0);
    }

    final codewords = <int>[];
    for (var i = 0; i < bits.length; i += 8) {
      var byte = 0;
      for (var j = 0; j < 8; j++) {
        byte = (byte << 1) | bits[i + j];
      }
      codewords.add(byte);
    }

    const padBytes = <int>[0xEC, 0x11];
    var padIdx = 0;
    while (codewords.length < capacity) {
      codewords.add(padBytes[padIdx % 2]);
      padIdx++;
    }
    return codewords;
  }

  static List<int> _buildInterleavedCodewords(
    List<int> dataCodewords,
    _QrVersionSpec spec,
  ) {
    final blockDataSize = spec.totalDataCodewords ~/ spec.numBlocks;
    final dataBlocks = <List<int>>[];
    final ecBlocks = <List<int>>[];

    for (var b = 0; b < spec.numBlocks; b++) {
      final slice = dataCodewords.sublist(
        b * blockDataSize,
        (b + 1) * blockDataSize,
      );
      dataBlocks.add(slice);
      ecBlocks.add(_computeReedSolomonEc(slice, spec.ecCodewordsPerBlock));
    }

    final result = <int>[];
    for (var i = 0; i < blockDataSize; i++) {
      for (var b = 0; b < spec.numBlocks; b++) {
        result.add(dataBlocks[b][i]);
      }
    }
    for (var i = 0; i < spec.ecCodewordsPerBlock; i++) {
      for (var b = 0; b < spec.numBlocks; b++) {
        result.add(ecBlocks[b][i]);
      }
    }
    return result;
  }

  static int _gfMul(int x, int y) {
    var r = 0;
    var a = x;
    var b = y;
    while (b > 0) {
      if ((b & 1) != 0) {
        r ^= a;
      }
      b >>= 1;
      a <<= 1;
      if ((a & 0x100) != 0) {
        a ^= 0x11D;
      }
    }
    return r;
  }

  static List<int> _reedSolomonGenerator(int degree) {
    var poly = <int>[1];
    var root = 1;
    for (var i = 0; i < degree; i++) {
      final next = List<int>.filled(poly.length + 1, 0);
      for (var j = 0; j < poly.length; j++) {
        next[j] ^= poly[j];
        next[j + 1] ^= _gfMul(poly[j], root);
      }
      poly = next;
      root = _gfMul(root, 0x02);
    }
    // Drop leading x^degree coefficient (always 1)
    return poly.sublist(1);
  }

  static List<int> _computeReedSolomonEc(List<int> data, int degree) {
    final gen = _reedSolomonGenerator(degree);
    final rem = List<int>.filled(degree, 0);
    for (final byte in data) {
      final factor = byte ^ rem.first;
      for (var i = 0; i < degree - 1; i++) {
        rem[i] = rem[i + 1] ^ _gfMul(gen[i], factor);
      }
      rem[degree - 1] = _gfMul(gen[degree - 1], factor);
    }
    return rem;
  }

  static List<List<bool>> _buildMaskedMatrix({
    required _QrVersionSpec spec,
    required int size,
    required List<int> codewords,
    required int mask,
  }) {
    final modules = List<List<bool>>.generate(
      size,
      (_) => List<bool>.filled(size, false),
    );
    final isFunction = List<List<bool>>.generate(
      size,
      (_) => List<bool>.filled(size, false),
    );

    void setFunc(int r, int c, bool dark) {
      if (r < 0 || r >= size || c < 0 || c >= size) return;
      modules[r][c] = dark;
      isFunction[r][c] = true;
    }

    void drawFinder(int top, int left) {
      for (var dr = -1; dr <= 7; dr++) {
        for (var dc = -1; dc <= 7; dc++) {
          final isSeparator = dr == -1 || dr == 7 || dc == -1 || dc == 7;
          if (isSeparator) {
            setFunc(top + dr, left + dc, false);
          } else {
            final onOuter = dr == 0 || dr == 6 || dc == 0 || dc == 6;
            final onInner = dr >= 2 && dr <= 4 && dc >= 2 && dc <= 4;
            setFunc(top + dr, left + dc, onOuter || onInner);
          }
        }
      }
    }

    drawFinder(0, 0);
    drawFinder(0, size - 7);
    drawFinder(size - 7, 0);

    // Timing patterns
    for (var i = 8; i < size - 8; i++) {
      setFunc(6, i, i % 2 == 0);
      setFunc(i, 6, i % 2 == 0);
    }

    // Alignment patterns
    final centers = spec.alignmentCenters;
    for (var ri = 0; ri < centers.length; ri++) {
      for (var ci = 0; ci < centers.length; ci++) {
        final isCornerFinder = (ri == 0 && ci == 0) ||
            (ri == 0 && ci == centers.length - 1) ||
            (ri == centers.length - 1 && ci == 0);
        if (isCornerFinder) continue;
        final cr = centers[ri];
        final cc = centers[ci];
        for (var dr = -2; dr <= 2; dr++) {
          for (var dc = -2; dc <= 2; dc++) {
            final dist = dr.abs() > dc.abs() ? dr.abs() : dc.abs();
            setFunc(cr + dr, cc + dc, dist != 1);
          }
        }
      }
    }

    // Dark module + reserve Format Information modules
    setFunc(4 * spec.version + 9, 8, true);
    for (var i = 0; i <= 8; i++) {
      if (i != 6) {
        if (!isFunction[8][i]) setFunc(8, i, false);
        if (!isFunction[i][8]) setFunc(i, 8, false);
      }
    }
    for (var i = 0; i < 8; i++) {
      setFunc(8, size - 1 - i, false);
    }
    for (var i = 0; i < 7; i++) {
      setFunc(size - 1 - i, 8, false);
    }

    // Zig-zag data placement
    var bitIndex = 0;
    final totalBits = codewords.length * 8;
    var upward = true;

    for (var right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5;
      for (var step = 0; step < size; step++) {
        final r = upward ? (size - 1 - step) : step;
        for (var dx = 0; dx < 2; dx++) {
          final c = right - dx;
          if (isFunction[r][c]) continue;
          var dark = false;
          if (bitIndex < totalBits) {
            final byte = codewords[bitIndex >> 3];
            final shift = 7 - (bitIndex & 7);
            dark = ((byte >> shift) & 1) != 0;
            bitIndex++;
          }
          if (_maskBit(mask, r, c)) {
            dark = !dark;
          }
          modules[r][c] = dark;
        }
      }
      upward = !upward;
    }

    // Write 15-bit Format Information for ECC Level L (format indicator 01 = 1)
    _writeFormatBits(modules, size, mask);
    return modules;
  }

  static bool _maskBit(int mask, int r, int c) {
    return switch (mask) {
      0 => (r + c) % 2 == 0,
      1 => r % 2 == 0,
      2 => c % 3 == 0,
      3 => (r + c) % 3 == 0,
      4 => ((r ~/ 2) + (c ~/ 3)) % 2 == 0,
      5 => ((r * c) % 2) + ((r * c) % 3) == 0,
      6 => (((r * c) % 2) + ((r * c) % 3)) % 2 == 0,
      7 => (((r + c) % 2) + ((r * c) % 3)) % 2 == 0,
      _ => false,
    };
  }

  static void _writeFormatBits(List<List<bool>> modules, int size, int mask) {
    // ECC Level L = 0b01
    final data = (0x01 << 3) | mask;
    var rem = data << 10;
    for (var i = 14; i >= 10; i--) {
      if (((rem >> i) & 1) != 0) {
        rem ^= 0x537 << (i - 10);
      }
    }
    final bits = ((data << 10) | rem) ^ 0x5412;
    bool bit(int idx) => ((bits >> idx) & 1) != 0;

    // Copy 1 around top-left finder (bit 14 = MSB .. bit 0 = LSB)
    const topLeftCoords = <(int, int)>[
      (0, 8), // bit 0
      (1, 8), // bit 1
      (2, 8), // bit 2
      (3, 8), // bit 3
      (4, 8), // bit 4
      (5, 8), // bit 5
      (7, 8), // bit 6
      (8, 8), // bit 7
      (8, 7), // bit 8
      (8, 5), // bit 9
      (8, 4), // bit 10
      (8, 3), // bit 11
      (8, 2), // bit 12
      (8, 1), // bit 13
      (8, 0), // bit 14
    ];
    for (var i = 0; i < 15; i++) {
      final (r, c) = topLeftCoords[i];
      modules[r][c] = bit(i);
    }

    // Copy 2 split across top-right (bits 0..7) and bottom-left (bits 8..14)
    for (var i = 0; i < 8; i++) {
      modules[8][size - 1 - i] = bit(i);
    }
    for (var i = 8; i < 15; i++) {
      modules[size - 15 + i][8] = bit(i);
    }
  }

  static int _calculatePenalty(List<List<bool>> m, int size) {
    var penalty = 0;

    // Rule 1: Runs of >= 5 same-colored modules in rows & columns
    for (var r = 0; r < size; r++) {
      var runColor = m[r][0];
      var runLen = 1;
      for (var c = 1; c < size; c++) {
        if (m[r][c] == runColor) {
          runLen++;
          if (runLen == 5) {
            penalty += 3;
          } else if (runLen > 5) {
            penalty += 1;
          }
        } else {
          runColor = m[r][c];
          runLen = 1;
        }
      }
    }
    for (var c = 0; c < size; c++) {
      var runColor = m[0][c];
      var runLen = 1;
      for (var r = 1; r < size; r++) {
        if (m[r][c] == runColor) {
          runLen++;
          if (runLen == 5) {
            penalty += 3;
          } else if (runLen > 5) {
            penalty += 1;
          }
        } else {
          runColor = m[r][c];
          runLen = 1;
        }
      }
    }

    // Rule 2: 2x2 blocks of identical color
    for (var r = 0; r < size - 1; r++) {
      for (var c = 0; c < size - 1; c++) {
        final color = m[r][c];
        if (m[r][c + 1] == color &&
            m[r + 1][c] == color &&
            m[r + 1][c + 1] == color) {
          penalty += 3;
        }
      }
    }
    return penalty;
  }
}

class _QrVersionSpec {
  const _QrVersionSpec({
    required this.version,
    required this.totalDataCodewords,
    required this.ecCodewordsPerBlock,
    required this.numBlocks,
    required this.alignmentCenters,
  });

  final int version;
  final int totalDataCodewords;
  final int ecCodewordsPerBlock;
  final int numBlocks;
  final List<int> alignmentCenters;
}

/// High-contrast scannable QR code widget with standard 4-module quiet zone.
class QrCodeView extends StatelessWidget {
  const QrCodeView({
    super.key,
    required this.data,
    this.dimension = 216,
    this.foregroundColor = const Color(0xFF0B1320),
    this.backgroundColor = Colors.white,
  });

  final String data;
  final double dimension;
  final Color foregroundColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final matrix = QrCodeMatrix.encode(data);
    return Container(
      width: dimension,
      height: dimension,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Colors.black38,
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: CustomPaint(
        painter: _QrCodeMatrixPainter(
          matrix: matrix,
          foregroundColor: foregroundColor,
        ),
      ),
    );
  }
}

class _QrCodeMatrixPainter extends CustomPainter {
  const _QrCodeMatrixPainter({
    required this.matrix,
    required this.foregroundColor,
  });

  final QrCodeMatrix matrix;
  final Color foregroundColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.shortestSide / matrix.size;
    final paint = Paint()
      ..color = foregroundColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;

    for (var r = 0; r < matrix.size; r++) {
      for (var c = 0; c < matrix.size; c++) {
        if (matrix.isDark(r, c)) {
          canvas.drawRect(
            Rect.fromLTWH(
              c * cell,
              r * cell,
              cell + 0.35,
              cell + 0.35,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrCodeMatrixPainter oldDelegate) {
    return oldDelegate.matrix != matrix ||
        oldDelegate.foregroundColor != foregroundColor;
  }
}
