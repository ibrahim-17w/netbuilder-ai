part of 'networking_calculators.dart';

/// Principal / CCIE-level deterministic network engineering calculators:
/// - IPv6 EUI-64, prefix division (`/48 -> /64`), and expand/compress
/// - Optical fiber link budget (SMF/MMF dB/km, connectors, splices, Tx/Rx margin)
/// - Wireless RF conversions (`dBm <-> mW`, `EIRP`)
/// - QoS token-bucket burst (`Bc/Be`) and serialization delay
/// - TCP Mathis packet-loss throughput ceiling & Ethernet wire-rate PPS
/// - CLOS Spine-Leaf oversubscription ratio (normal + N-1 spine failure)
extension _PrincipalCalculators on NetworkingCalculators {
  static CalcAnswer? answerPrincipal(String t) {
    return _ipv6Calc(t) ??
        _opticalLinkBudget(t) ??
        _rfPowerCalc(t) ??
        _qosBurstAndSerialization(t) ??
        _mathisAndWireRatePps(t) ??
        _closOversubscription(t);
  }

  // --- 1. IPv6 EUI-64, subnet counts, expand/compress ----------------------

  static CalcAnswer? _ipv6Calc(String t) {
    final eui = _eui64Calc(t);
    if (eui != null) return eui;
    final sub = _ipv6SubnetCount(t);
    if (sub != null) return sub;
    return _ipv6FormatCalc(t);
  }

  static CalcAnswer? _eui64Calc(String t) {
    if (!RegExp(r'\beui[\s-]?64\b').hasMatch(t)) return null;
    final macBytes = _parseMacBytes(t);
    if (macBytes == null) return null;
    final flipped0 = macBytes[0] ^ 0x02;
    final iid = <int>[
      (flipped0 << 8) | macBytes[1],
      (macBytes[2] << 8) | 0xff,
      (0xfe << 8) | macBytes[3],
      (macBytes[4] << 8) | macBytes[5],
    ];
    final iidColon = [for (final w in iid) _hex4(w)].join(':');
    final linkLocalFull = [0xfe80, 0, 0, 0, ...iid];
    final linkLocal = _compressIpv6(linkLocalFull);
    final solNode = _compressIpv6([
      0xff02,
      0,
      0,
      0,
      0,
      1,
      0xff00 | (iid[2] & 0x00ff),
      iid[3],
    ]);

    final prefixMatch = RegExp(
      r'([0-9a-f:]{2,39})/\s*(\d{1,3})\b',
    ).firstMatch(t);
    String? globalAddr;
    if (prefixMatch != null) {
      final parsedPrefix = _parseIpv6Words(prefixMatch.group(1)!);
      final pLen = int.tryParse(prefixMatch.group(2)!);
      if (parsedPrefix != null && pLen == 64) {
        globalAddr = _compressIpv6([...parsedPrefix.take(4), ...iid]);
      }
    }

    final macStr = [
      for (final b in macBytes) b.toRadixString(16).padLeft(2, '0'),
    ].join(':');
    final b = StringBuffer()
      ..writeln('Modified EUI-64 calculation for MAC `$macStr`:')
      ..writeln()
      ..writeln('- Original MAC: `$macStr` (6 bytes / 48 bits).')
      ..writeln(
        '- Split in half and insert `ff:fe`: `'
        '${macBytes[0].toRadixString(16).padLeft(2, '0')}'
        '${macBytes[1].toRadixString(16).padLeft(2, '0')}:'
        '${macBytes[2].toRadixString(16).padLeft(2, '0')}ff:fe'
        '${macBytes[3].toRadixString(16).padLeft(2, '0')}:'
        '${macBytes[4].toRadixString(16).padLeft(2, '0')}'
        '${macBytes[5].toRadixString(16).padLeft(2, '0')}`.',
      )
      ..writeln(
        '- Flip the 7th U/L bit (byte 0 `0x${macBytes[0].toRadixString(16).padLeft(2, '0')}` XOR `0x02` = '
        '`0x${flipped0.toRadixString(16).padLeft(2, '0')}`).',
      )
      ..writeln('- 64-bit Interface ID: `$iidColon`.')
      ..writeln('- Link-local address: `$linkLocal/64`.');
    if (globalAddr != null) {
      b.writeln('- Global /64 address: `$globalAddr/64`.');
    }
    b.writeln('- Solicited-node multicast (for DAD & NS): `$solNode`.');
    return CalcAnswer(b.toString().trim(), topic: 'ipv6-eui64');
  }

  static CalcAnswer? _ipv6SubnetCount(String t) {
    if (!RegExp(r'\bhow\s+many\b|\bcount\b').hasMatch(t)) return null;
    final slashMatches = [
      for (final m in RegExp(r'/\s*(\d{1,3})s?(?!\d)').allMatches(t))
        int.tryParse(m.group(1)!),
    ].whereType<int>().where((p) => p >= 1 && p <= 128).toList();
    if (slashMatches.length < 2) return null;
    slashMatches.sort();
    final parent = slashMatches.first;
    final child = slashMatches.last;
    if (child <= 32) return null; // handled by IPv4 _prefixesInside
    if (child <= parent) return null;
    final bits = child - parent;
    final count = BigInt.one << bits;
    final formatted = _bigIntThousands(count);
    final nibbleNote = bits % 4 == 0
        ? 'Clean nibble boundary (${bits ~/ 4} hex digit${bits == 4 ? '' : 's'}).'
        : 'Not on a 4-bit nibble boundary ($bits borrowed bits); aligning to a nibble (/44, /48, /52, /56, /64) makes filters human-readable.';
    final b = StringBuffer()
      ..writeln(
        'A `/$parent` IPv6 block holds **$formatted** `/$child` subnets (`2^$bits`).',
      )
      ..writeln()
      ..writeln(
        '- Borrowed bits: `$child - $parent = $bits`, giving `2^$bits = $formatted`.',
      )
      ..writeln('- Hex readability: $nibbleNote')
      ..writeln(
        '- Enterprise rule: keep every user/server VLAN at `/64` (mandatory for SLAAC & RFC 8981 privacy extensions) and allocate `/48` per site (`65,536` `/64`s per site) or `/56` per small branch (`256` `/64`s).',
      );
    return CalcAnswer(b.toString().trim(), topic: 'ipv6-subnets');
  }

  static CalcAnswer? _ipv6FormatCalc(String t) {
    if (!RegExp(
      r'\b(?:expand|full\s+form|compress|shorten|canonical)\b',
    ).hasMatch(t)) {
      return null;
    }
    final candidate = RegExp(
      r'(?:^|\s)([0-9a-f:]{2,39})(?=$|\s|[?,!])',
    ).allMatches(t);
    List<int>? words;
    var rawToken = '';
    for (final m in candidate) {
      final tok = (m.group(1) ?? '').trim();
      if (!tok.contains(':') ||
          (!tok.contains('::') && tok.split(':').length < 4)) {
        continue;
      }
      final parsed = _parseIpv6Words(tok);
      if (parsed != null) {
        words = parsed;
        rawToken = tok;
        break;
      }
    }
    if (words == null) return null;
    final expanded = [for (final w in words) _hex4(w)].join(':');
    final compressed = _compressIpv6(words);
    final b = StringBuffer()
      ..writeln('IPv6 normalization for `$rawToken`:')
      ..writeln()
      ..writeln('- Expanded (full 128-bit): `$expanded`')
      ..writeln('- Canonical RFC 5952 compressed: `$compressed`')
      ..writeln(
        '- Rules: strip leading zeroes inside every 16-bit hextet, compress the leftmost longest run of two or more `:0:` groups into `::`, and always use lowercase hex.',
      );
    return CalcAnswer(b.toString().trim(), topic: 'ipv6-format');
  }

  // --- 2. Optical fiber link budget ----------------------------------------

  static CalcAnswer? _opticalLinkBudget(String t) {
    if (RegExp(
      r'\b(?:which\s+is\s+better|recommend\w*|buy|purchase)\b',
    ).hasMatch(t)) {
      return null;
    }
    if (!RegExp(
      r'\b(?:optical|fiber|fibre|link\s+budget|attenuation|splice)\b',
    ).hasMatch(t)) {
      return null;
    }
    if (!RegExp(
      r'\b(?:link\s+budget|attenuation|loss|budget|margin|db|dbm|rx|tx|splice)\b',
    ).hasMatch(t)) {
      return null;
    }
    double? km;
    final kmMatch = RegExp(r'(\d+(?:\.\d+)?)\s*km\b').firstMatch(t);
    if (kmMatch != null) {
      km = double.tryParse(kmMatch.group(1)!);
    } else {
      final mMatch = RegExp(
        r'(\d+(?:\.\d+)?)\s*m(?:eters?|etres?)?\b',
      ).firstMatch(t);
      if (mMatch != null) {
        final meters = double.tryParse(mMatch.group(1)!);
        if (meters != null) km = meters / 1000.0;
      }
    }
    if (km == null || km <= 0 || km > 5000) return null;

    final isMmf = RegExp(
      r'\b(?:mmf|multimode|multi-mode|om3|om4|om5|850)\b',
    ).hasMatch(t);
    final is1550 = RegExp(r'\b(?:1550|er|zr)\b').hasMatch(t);
    final dbPerKm = isMmf ? 3.0 : (is1550 ? 0.25 : 0.35);
    final fiberLabel = isMmf
        ? 'Multimode (850 nm OM3/OM4 @ 3.0 dB/km)'
        : is1550
        ? 'Single-mode (1550 nm SMF @ 0.25 dB/km)'
        : 'Single-mode (1310 nm SMF @ 0.35 dB/km)';

    final connMatch = RegExp(r'(\d{1,2})\s*connectors?\b').firstMatch(t);
    final connectors = connMatch != null ? int.parse(connMatch.group(1)!) : 2;
    final spliceMatch = RegExp(r'(\d{1,2})\s*splices?\b').firstMatch(t);
    final splices = spliceMatch != null ? int.parse(spliceMatch.group(1)!) : 0;

    final fiberLoss = km * dbPerKm;
    final connLoss = connectors * 0.5;
    final spliceLoss = splices * 0.1;
    final totalLoss = fiberLoss + connLoss + spliceLoss;

    final txMatch = RegExp(
      r'\btx\s*(?:power)?\s*(?:is|of|=|:)?\s*(-?\d+(?:\.\d+)?)\s*dbm\b',
    ).firstMatch(t);
    final rxSensMatch = RegExp(
      r'\b(?:rx|sensitivity|min\s*rx)\s*(?:of|is|=|:)?\s*(-?\d+(?:\.\d+)?)\s*dbm\b',
    ).firstMatch(t);

    final b = StringBuffer()
      ..writeln(
        'Optical link budget for **${NetworkingCalculators._num(km)} km** ($fiberLabel):',
      )
      ..writeln()
      ..writeln(
        '- Fiber attenuation: `${NetworkingCalculators._num(km)} km x $dbPerKm dB/km = ${NetworkingCalculators._num(fiberLoss)} dB`.',
      )
      ..writeln(
        '- Connectors ($connectors mated pairs x 0.5 dB): `${NetworkingCalculators._num(connLoss)} dB`.',
      )
      ..writeln(
        '- Fusion splices ($splices x 0.1 dB): `${NetworkingCalculators._num(spliceLoss)} dB`.',
      )
      ..writeln(
        '- **Total span loss: ${NetworkingCalculators._num(totalLoss)} dB** (plan +3 dB aging/repair safety margin = **${NetworkingCalculators._num(totalLoss + 3)} dB**).',
      );

    if (txMatch != null) {
      final tx = double.tryParse(txMatch.group(1)!);
      if (tx != null) {
        final expectedRx = tx - totalLoss;
        b.writeln(
          '- Expected Rx power (`${NetworkingCalculators._num(tx)} dBm - ${NetworkingCalculators._num(totalLoss)} dB`): **${NetworkingCalculators._num(expectedRx)} dBm**.',
        );
        if (rxSensMatch != null) {
          final sens = double.tryParse(rxSensMatch.group(1)!);
          if (sens != null) {
            final margin = expectedRx - sens;
            final verdict = margin >= 3.0
                ? 'PASS with healthy headroom (> 3 dB safety margin)'
                : margin >= 0
                ? 'MARGINAL (< 3 dB aging margin; clean ferrules and watch pre-FEC BER)'
                : 'FAIL — link loss exceeds receiver sensitivity budget';
            b.writeln(
              '- Optical power margin vs `${NetworkingCalculators._num(sens)} dBm` sensitivity: **${NetworkingCalculators._num(margin)} dB** ($verdict).',
            );
          }
        }
      }
    }
    b.writeln(
      '- Prove in hardware with `show interfaces transceiver details` and an OTDR/OLTS sweep.',
    );
    return CalcAnswer(b.toString().trim(), topic: 'optical-link-budget');
  }

  // --- 3. RF power conversions (dBm <-> mW, EIRP) --------------------------

  static CalcAnswer? _rfPowerCalc(String t) {
    final eirpAsk = RegExp(r'\beirp\b').hasMatch(t);
    if (eirpAsk) {
      final txMatch = RegExp(r'(-?\d+(?:\.\d+)?)\s*dbm\b').firstMatch(t);
      final gainMatch = RegExp(r'(-?\d+(?:\.\d+)?)\s*dbi\b').firstMatch(t);
      if (txMatch != null && gainMatch != null) {
        final tx = double.tryParse(txMatch.group(1)!);
        final gain = double.tryParse(gainMatch.group(1)!);
        final lossMatch = RegExp(
          r'(\d+(?:\.\d+)?)\s*db\s*(?:loss|cable|attenuation)?\b',
        ).firstMatch(t);
        final loss = lossMatch != null
            ? (double.tryParse(lossMatch.group(1)!) ?? 0.0)
            : 0.0;
        if (tx != null && gain != null) {
          final eirpDbm = tx + gain - loss;
          final eirpMw = math.pow(10.0, eirpDbm / 10.0).toDouble();
          final b = StringBuffer()
            ..writeln(
              'EIRP calculation (`Tx dBm + Antenna dBi - Cable loss dB`):',
            )
            ..writeln()
            ..writeln(
              '- `${NetworkingCalculators._num(tx)} dBm + ${NetworkingCalculators._num(gain)} dBi - ${NetworkingCalculators._num(loss)} dB =` **${NetworkingCalculators._num(eirpDbm)} dBm** (**${_mwLabel(eirpMw)}**).',
            )
            ..writeln(
              '- Rule: +3 dB doubles mW power; +10 dB multiplies power by 10. Keep AP Tx power balanced to client Tx capability (~14-17 dBm) rather than maxing EIRP.',
            );
          return CalcAnswer(b.toString().trim(), topic: 'rf-eirp');
        }
      }
    }

    final asksConvert = RegExp(
      r'\b(?:convert|to|in|equal|much|many|what\s+is)\b',
    ).hasMatch(t);
    if (!asksConvert) return null;
    final dbmMatch = RegExp(r'(-?\d+(?:\.\d+)?)\s*dbm\b').firstMatch(t);
    if (dbmMatch != null &&
        RegExp(r'\bmw\b|\bmilliwatt|\bwatt|\bw\b').hasMatch(t)) {
      final dbm = double.tryParse(dbmMatch.group(1)!);
      if (dbm != null && dbm >= -120 && dbm <= 80) {
        final mw = math.pow(10.0, dbm / 10.0).toDouble();
        return CalcAnswer(
          '**${NetworkingCalculators._num(dbm)} dBm = ${_mwLabel(mw)}**\n\n'
          '- Formula: `P(mW) = 10^(dBm / 10)` (`10^(${NetworkingCalculators._num(dbm)} / 10)`).\n'
          '- Anchor points: `0 dBm = 1 mW`, `10 dBm = 10 mW`, `20 dBm = 100 mW`, `30 dBm = 1,000 mW (1 W)`.',
          topic: 'rf-power',
        );
      }
    }
    final mwMatch = RegExp(r'(\d+(?:\.\d+)?)\s*mw\b').firstMatch(t);
    if (mwMatch != null && RegExp(r'\bdbm\b').hasMatch(t)) {
      final mw = double.tryParse(mwMatch.group(1)!);
      if (mw != null && mw > 0) {
        final dbm = 10.0 * math.log(mw) / math.ln10;
        return CalcAnswer(
          '**${NetworkingCalculators._num(mw)} mW = ${NetworkingCalculators._num(dbm)} dBm**\n\n'
          '- Formula: `P(dBm) = 10 * log10(P_mW)`.\n'
          '- Rule of 3s and 10s: +/-3 dB = x2 or /2 power; +/-10 dB = x10 or /10 power.',
          topic: 'rf-power',
        );
      }
    }
    return null;
  }

  // --- 4. QoS token-bucket burst & serialization delay ---------------------

  static CalcAnswer? _qosBurstAndSerialization(String t) {
    if (RegExp(r'\bserialization\s+(?:delay|time|latency)\b').hasMatch(t)) {
      final bps = NetworkingCalculators._rateBits(t);
      if (bps == null || bps <= 0) return null;
      final sizeMatch = RegExp(r'(\d{2,5})\s*(?:bytes?|b)\b').firstMatch(t);
      final bytes = sizeMatch != null ? int.parse(sizeMatch.group(1)!) : 1500;
      final bits = bytes * 8.0;
      final seconds = bits / bps;
      final ms = seconds * 1000.0;
      final us = ms * 1000.0;
      final timingText = ms >= 1.0
          ? '**${NetworkingCalculators._num(ms)} ms**'
          : '**${NetworkingCalculators._num(ms)} ms** (${NetworkingCalculators._num(us)} microseconds)';
      final b = StringBuffer()
        ..writeln(
          'Serialization delay for a **$bytes-byte** packet at **${NetworkingCalculators._rateLabel(bps)}**: $timingText',
        )
        ..writeln()
        ..writeln(
          '- Formula: `($bytes bytes x 8 bits) / ${NetworkingCalculators._thousands(bps)} bps = $ms ms`.',
        )
        ..writeln(
          bps <= 1544000
              ? '- WAN impact: at this slow link rate a 1500B data frame blocks the wire significantly vs VoIP\'s 10 ms per-hop jitter target — keep VoIP payloads <= 200B and use strict LLQ.'
              : '- High-speed link: serialization is negligible; congestion delay comes from queueing/microbursts rather than wire transmission time.',
        );
      return CalcAnswer(b.toString().trim(), topic: 'serialization-delay');
    }

    if (RegExp(
      r'\b(?:bc|be|burst\s+size|token\s+bucket|policer\s+burst)\b',
    ).hasMatch(t)) {
      final bps = NetworkingCalculators._rateBits(t);
      if (bps == null || bps <= 0) return null;
      // Cisco IOS policing formula: Bc = (CIR_bps / 8) * 1.5s, Be = 2 * Bc.
      // Shaping comparison: Bc = (CIR_bps / 8) * 0.004s (4 ms Tc for voice/real-time).
      final policeBc = math.max(8000, ((bps / 8.0) * 1.5).round());
      final policeBe = policeBc * 2;
      final shapeBc4ms = math.max(8000, ((bps / 8.0) * 0.004).round());
      final b = StringBuffer()
        ..writeln(
          'QoS Token-Bucket Burst sizing for **${NetworkingCalculators._rateLabel(bps)}** CIR:',
        )
        ..writeln()
        ..writeln(
          '- **Policer (Cisco 1.5s RTT rule, avoids TCP sawtooth starvation):** `Bc = (CIR / 8) x 1.5 = ${NetworkingCalculators._thousands(policeBc)} bytes`, `Be = 2 x Bc = ${NetworkingCalculators._thousands(policeBe)} bytes`.',
        )
        ..writeln(
          '- **Shaper (`Tc = 4 ms` voice-friendly pacing):** `Bc = (CIR / 8) x 0.004 = ${NetworkingCalculators._thousands(shapeBc4ms)} bytes` (sent every 4 ms interval).',
        )
        ..writeln(
          '- Policer CLI: `police cir $bps bc $policeBc be $policeBe conform-action transmit exceed-action drop`.',
        );
      return CalcAnswer(b.toString().trim(), topic: 'qos-burst');
    }
    return null;
  }

  // --- 5. TCP Mathis equation & Ethernet wire-rate PPS ---------------------

  static CalcAnswer? _mathisAndWireRatePps(String t) {
    final wantsMathis =
        RegExp(r'\bmathis\b').hasMatch(t) ||
        (RegExp(r'\btcp\b').hasMatch(t) &&
            RegExp(r'\b(?:throughput|max|ceiling|limit)\b').hasMatch(t) &&
            RegExp(r'(\d+(?:\.\d+)?)\s*%').hasMatch(t) &&
            RegExp(r'(\d+(?:\.\d+)?)\s*(?:ms|milliseconds?)\b').hasMatch(t));
    if (wantsMathis) {
      final rttMatch = RegExp(
        r'(\d+(?:\.\d+)?)\s*(?:ms|milliseconds?)\b',
      ).firstMatch(t);
      final lossMatch = RegExp(r'(\d+(?:\.\d+)?)\s*%').firstMatch(t);
      if (rttMatch != null && lossMatch != null) {
        final rttMs = double.tryParse(rttMatch.group(1)!);
        final lossPct = double.tryParse(lossMatch.group(1)!);
        if (rttMs != null &&
            rttMs > 0 &&
            lossPct != null &&
            lossPct > 0 &&
            lossPct < 100) {
          final mssMatch = RegExp(
            r'\bmss\s*(?:of|is|=)?\s*(\d{3,4})\b',
          ).firstMatch(t);
          final mss = mssMatch != null ? int.parse(mssMatch.group(1)!) : 1460;
          final rttSec = rttMs / 1000.0;
          final p = lossPct / 100.0;
          final bps = ((mss * 8.0) / (rttSec * math.sqrt(p))) * 1.22;
          final mbps = bps / 1e6;
          return CalcAnswer(
            'TCP Mathis steady-state throughput ceiling (loss-based CC, e.g. Reno/CUBIC behavior):\n\n'
            '- Inputs: `MSS = $mss bytes`, `RTT = ${NetworkingCalculators._num(rttMs)} ms`, `Loss p = ${NetworkingCalculators._num(lossPct)}% ($p)`.\n'
            '- Formula: `Throughput <= (MSS x 8 / (RTT x sqrt(p))) x 1.22`.\n'
            '- Maximum single-stream TCP throughput: **${NetworkingCalculators._num(mbps)} Mbps**.\n'
            '- Operational lesson: you can buy a 10 Gbps circuit and it STILL caps a single TCP flow to **${NetworkingCalculators._num(mbps)} Mbps** at ${NetworkingCalculators._num(lossPct)}% packet loss unless you eliminate the loss or use BBR / parallel streams.',
            topic: 'tcp-mathis',
          );
        }
      }
    }

    final wantsPps =
        RegExp(
          r'\b(?:pps|packets\s+per\s+second|frames\s+per\s+second|wire\s+rate|line\s+rate)\b',
        ).hasMatch(t) &&
        !RegExp(r'\b(?:table|cheat\s+sheet)\b').hasMatch(t);
    if (wantsPps) {
      final bps = NetworkingCalculators._rateBits(t);
      if (bps != null && bps > 0) {
        final sizeMatch = RegExp(r'(\d{2,5})\s*(?:bytes?|b)\b').firstMatch(t);
        final frameBytes = sizeMatch != null
            ? int.parse(sizeMatch.group(1)!)
            : 64;
        if (frameBytes < 64 || frameBytes > 16000) return null;
        final wireBits = (frameBytes + 20) * 8;
        final pps = (bps / wireBits).round();
        final largeWireBits = (1518 + 20) * 8;
        final largePps = (bps / largeWireBits).round();
        final b = StringBuffer()
          ..writeln(
            'Ethernet wire-rate for **${NetworkingCalculators._rateLabel(bps)}** at **$frameBytes-byte** frames:',
          )
          ..writeln()
          ..writeln(
            '- Wire framing overhead: `+8B` Preamble/SFD + `+12B` Inter-Frame Gap = `20B` -> `$frameBytes + 20 = ${frameBytes + 20} bytes` (`$wireBits bits/frame`).',
          )
          ..writeln(
            '- Maximum wire rate: **${NetworkingCalculators._thousands(pps)} pps** (${pps >= 1000000 ? '${(pps / 1e6).toStringAsFixed(2)} Mpps' : '${(pps / 1e3).toStringAsFixed(1)} kpps'}).',
          );
        if (frameBytes != 1518) {
          b.writeln(
            '- Comparison at `1518-byte` MTU frames: **${NetworkingCalculators._thousands(largePps)} pps** (${(pps / math.max(1, largePps)).toStringAsFixed(1)}x fewer packets per second!).',
          );
        }
        b.writeln(
          '- Why it matters: forwarding engines and firewalls fail by PPS ceiling during small-packet floods long before Gbps bandwidth reaches 10%.',
        );
        return CalcAnswer(b.toString().trim(), topic: 'wire-rate-pps');
      }
    }
    return null;
  }

  // --- 6. Spine-Leaf CLOS oversubscription ---------------------------------

  static CalcAnswer? _closOversubscription(String t) {
    final hasCue =
        RegExp(r'\boversubscription\b').hasMatch(t) ||
        (RegExp(r'\bspine\b').hasMatch(t) && RegExp(r'\bleaf\b').hasMatch(t));
    if (!hasCue) return null;

    // Match explicit "48x25g", "48 x 25g", "48 ports of 25g", "48 25gbps"
    final matches = RegExp(
      r'\b(\d{1,3})\s*(?:x|ports?\s+(?:of|at)?\s*|\s+)(\d+(?:\.\d+)?)\s*(gbps|g|mbps|m)\b',
    ).allMatches(t).toList();
    if (matches.length < 2) return null;

    double toGbps(int count, double val, String unit) =>
        unit.startsWith('g') ? count * val : (count * val) / 1000.0;

    final c1 = int.parse(matches[0].group(1)!);
    final r1 = double.parse(matches[0].group(2)!);
    final g1 = toGbps(c1, r1, matches[0].group(3)!);

    final c2 = int.parse(matches[1].group(1)!);
    final r2 = double.parse(matches[1].group(2)!);
    final g2 = toGbps(c2, r2, matches[1].group(3)!);

    if (g1 <= 0 || g2 <= 0) return null;
    // Larger total or first larger-count side is typically server/downlinks,
    // second/fewer links is spine uplinks.
    final downIsFirst = c1 >= c2;
    final downCount = downIsFirst ? c1 : c2;
    final downRate = downIsFirst ? r1 : r2;
    final downGbps = downIsFirst ? g1 : g2;
    final upCount = downIsFirst ? c2 : c1;
    final upRate = downIsFirst ? r2 : r1;
    final upGbps = downIsFirst ? g2 : g1;

    final ratio = downGbps / upGbps;
    final status = ratio <= 1.01
        ? '1:1 (non-blocking)'
        : '${ratio.toStringAsFixed(2)}:1';
    final nMinus1Up = upCount > 1 ? (upCount - 1) * upRate : upGbps;
    final nMinus1Ratio = nMinus1Up > 0 ? (downGbps / nMinus1Up) : ratio;

    final b = StringBuffer()
      ..writeln('CLOS Leaf Oversubscription analysis:')
      ..writeln()
      ..writeln(
        '- Downlink (access/servers): `$downCount x ${NetworkingCalculators._num(downRate)}G` = **${NetworkingCalculators._num(downGbps)} Gbps**.',
      )
      ..writeln(
        '- Uplink (to spines): `$upCount x ${NetworkingCalculators._num(upRate)}G` = **${NetworkingCalculators._num(upGbps)} Gbps**.',
      )
      ..writeln('- Normal oversubscription ratio: **$status**.');
    if (upCount > 1) {
      b.writeln(
        '- **N-1 spine failure** (`${upCount - 1} x ${NetworkingCalculators._num(upRate)}G` = ${NetworkingCalculators._num(nMinus1Up)} Gbps): **${nMinus1Ratio.toStringAsFixed(2)}:1**.',
      );
    }
    b.writeln(
      '- Design guidance: AI/RDMA GPU fabrics target `1:1` non-blocking; enterprise VXLAN/web fabrics typically run `2:1` to `4:1` at top-of-rack, keeping N-1 within SLA.',
    );
    return CalcAnswer(b.toString().trim(), topic: 'clos-oversubscription');
  }

  // --- small pure-Dart helpers ---------------------------------------------

  static List<int>? _parseMacBytes(String t) {
    final colonOrDash = RegExp(
      r'\b([0-9a-f]{2}(?:[:-][0-9a-f]{2}){5})\b',
    ).firstMatch(t);
    if (colonOrDash != null) {
      final parts = colonOrDash.group(1)!.split(RegExp(r'[:-]'));
      return [for (final p in parts) int.parse(p, radix: 16)];
    }
    final ciscoDot = RegExp(
      r'\b([0-9a-f]{4}\.[0-9a-f]{4}\.[0-9a-f]{4})\b',
    ).firstMatch(t);
    if (ciscoDot != null) {
      final hex = ciscoDot.group(1)!.replaceAll('.', '');
      return [
        for (var i = 0; i < 12; i += 2)
          int.parse(hex.substring(i, i + 2), radix: 16),
      ];
    }
    return null;
  }

  static List<int>? _parseIpv6Words(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.isEmpty || s.contains(':::')) return null;
    final dbl = s.split('::');
    if (dbl.length > 2) return null;
    List<int>? parseSide(String part) {
      if (part.isEmpty) return <int>[];
      final tokens = part.split(':');
      final out = <int>[];
      for (final tok in tokens) {
        if (tok.isEmpty || tok.length > 4) return null;
        final val = int.tryParse(tok, radix: 16);
        if (val == null || val < 0 || val > 0xffff) return null;
        out.add(val);
      }
      return out;
    }

    if (dbl.length == 1) {
      final words = parseSide(dbl[0]);
      if (words == null || words.length != 8) return null;
      return words;
    }
    final left = parseSide(dbl[0]);
    final right = parseSide(dbl[1]);
    if (left == null || right == null) return null;
    final missing = 8 - (left.length + right.length);
    if (missing < 1) return null;
    return [...left, for (var i = 0; i < missing; i++) 0, ...right];
  }

  static String _hex4(int word) => word.toRadixString(16).padLeft(4, '0');

  static String _compressIpv6(List<int> words) {
    var bestStart = -1;
    var bestLen = 0;
    var curStart = -1;
    var curLen = 0;
    for (var i = 0; i < words.length; i++) {
      if (words[i] == 0) {
        if (curStart == -1) curStart = i;
        curLen++;
        if (curLen > bestLen) {
          bestStart = curStart;
          bestLen = curLen;
        }
      } else {
        curStart = -1;
        curLen = 0;
      }
    }
    if (bestLen < 2) {
      return [for (final w in words) w.toRadixString(16)].join(':');
    }
    final left = [
      for (var i = 0; i < bestStart; i++) words[i].toRadixString(16),
    ].join(':');
    final right = [
      for (var i = bestStart + bestLen; i < words.length; i++)
        words[i].toRadixString(16),
    ].join(':');
    return '$left::$right';
  }

  static String _bigIntThousands(BigInt value) {
    final s = value.toString();
    final out = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
      out.write(s[i]);
    }
    return out.toString();
  }

  static String _mwLabel(double mw) {
    if (mw >= 1000) {
      return '${NetworkingCalculators._num(mw)} mW (${NetworkingCalculators._num(mw / 1000)} W)';
    }
    if (mw >= 1) return '${NetworkingCalculators._num(mw)} mW';
    if (mw >= 0.001) return '${mw.toStringAsFixed(4)} mW';
    return '${mw.toStringAsExponential(2)} mW';
  }
}
