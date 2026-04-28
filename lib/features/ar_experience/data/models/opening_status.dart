// lib/features/ar_experience/data/models/opening_status.dart
//
// Opening-status logic for venue hours.
//
// Parses Google Places `weekday_text` strings (e.g. "Monday: 9:00 AM – 10:00 PM")
// and produces a colour-coded [OpeningStatus] plus a display-ready hours string.
// Falls back to the plain `open_now` boolean when weekday text is unavailable.

import 'package:flutter/material.dart';

// ── Enum ──────────────────────────────────────────────────────────────────────

enum OpeningStatus { open, closingSoon, openingSoon, closed, unknown }

extension OpeningStatusX on OpeningStatus {
  /// Colour used in the dark AR overlay card.
  Color get arColor {
    return switch (this) {
      OpeningStatus.open        => const Color(0xFF4ADE80), // Green
      OpeningStatus.closingSoon => const Color(0xFFFBBF24), // Amber
      OpeningStatus.openingSoon => const Color(0xFF22D3EE), // Cyan
      OpeningStatus.closed      => const Color(0xFFFF5F5F), // Red
      OpeningStatus.unknown     => Colors.white54,
    };
  }

  /// Foreground colour used in light-background list tiles.
  Color get listColor {
    return switch (this) {
      OpeningStatus.open        => const Color(0xFF15803D),
      OpeningStatus.closingSoon => const Color(0xFFB45309),
      OpeningStatus.openingSoon => const Color(0xFF0369A1),
      OpeningStatus.closed      => const Color(0xFFB91C1C),
      OpeningStatus.unknown     => Colors.grey,
    };
  }

  /// Badge background colour (semi-transparent) for list tiles.
  Color get listBgColor {
    return switch (this) {
      OpeningStatus.open        => const Color(0x1A4ADE80),
      OpeningStatus.closingSoon => const Color(0x1AFBBF24),
      OpeningStatus.openingSoon => const Color(0x1A22D3EE),
      OpeningStatus.closed      => const Color(0x1AFF5F5F),
      OpeningStatus.unknown     => const Color(0x1A9E9E9E),
    };
  }

  String get label {
    return switch (this) {
      OpeningStatus.open        => 'Open',
      OpeningStatus.closingSoon => 'Closing Soon',
      OpeningStatus.openingSoon => 'Opening Soon',
      OpeningStatus.closed      => 'Closed',
      OpeningStatus.unknown     => '—',
    };
  }
}

// ── Result ────────────────────────────────────────────────────────────────────

/// Result of evaluating a venue's opening status at a given moment.
class OpeningEval {
  const OpeningEval({
    required this.status,
    this.todayHours,
    this.untilChange,
  });

  final OpeningStatus status;

  /// Human-readable hours string for today, e.g. "9:00 AM – 10:00 PM".
  /// Null when hours are unavailable or the venue is open 24 hours (then
  /// [todayHours] == "24 hours").
  final String? todayHours;

  /// Time remaining until the next status change (close or open).
  /// Null when the data is insufficient to compute it.
  final Duration? untilChange;

  /// Minutes until the venue opens (when closed/openingSoon), else null.
  Duration? get untilOpen =>
      (status == OpeningStatus.closed || status == OpeningStatus.openingSoon)
          ? untilChange
          : null;

  /// Sort weight for the Nearby Places list — lower = higher in list.
  ///
  ///   0  Open
  ///   1  Closing Soon
  ///   2  Opening Soon
  ///   3  Closed, opens in < 2 h
  ///   4  Closed, opens in ≥ 2 h  OR  status unknown
  int get sortWeight {
    return switch (status) {
      OpeningStatus.open        => 0,
      OpeningStatus.closingSoon => 1,
      OpeningStatus.openingSoon => 2,
      OpeningStatus.closed      => _closedWeight,
      OpeningStatus.unknown     => 4,
    };
  }

  int get _closedWeight {
    final t = untilOpen;
    if (t == null) return 4;
    return t < const Duration(hours: 2) ? 3 : 4;
  }

  /// Whether the venue icon should be dimmed (greyed out) in list tiles.
  bool get shouldDim => sortWeight == 4;
}

// ── Helper ────────────────────────────────────────────────────────────────────

/// Stateless helper that derives [OpeningEval] from Google Places data.
abstract final class OpeningStatusHelper {
  static const _closingSoonThreshold = Duration(minutes: 30);
  static const _openingSoonThreshold = Duration(minutes: 30);

  /// Evaluates the venue's current opening status.
  ///
  /// Prefers parsing [weekdayText] (e.g. `["Monday: 9:00 AM – 10:00 PM", …]`)
  /// for precise 30-minute close/open-soon logic.  Falls back to the [openNow]
  /// boolean when the weekday text is empty or cannot be parsed.
  ///
  /// [now] defaults to [DateTime.now]; override in tests.
  static OpeningEval evaluate({
    required List<String> weekdayText,
    bool? openNow,
    DateTime? now,
  }) {
    final time = now ?? DateTime.now();

    final parsed = _parseForToday(weekdayText, time);
    if (parsed != null) return parsed;

    if (openNow == null) return const OpeningEval(status: OpeningStatus.unknown);
    return OpeningEval(
      status: openNow ? OpeningStatus.open : OpeningStatus.closed,
    );
  }

  // ── Internals ─────────────────────────────────────────────────────────────

  static OpeningEval? _parseForToday(List<String> weekdayText, DateTime now) {
    if (weekdayText.isEmpty) return null;

    final dayName = _weekdayName(now.weekday);
    String? todayLine;
    for (final line in weekdayText) {
      if (line.startsWith(dayName)) {
        todayLine = line;
        break;
      }
    }
    if (todayLine == null) return null;

    final colonIdx = todayLine.indexOf(':');
    if (colonIdx < 0) return null;
    final hoursStr = todayLine.substring(colonIdx + 1).trim();

    if (hoursStr.toLowerCase() == 'open 24 hours') {
      return const OpeningEval(status: OpeningStatus.open, todayHours: '24 hours');
    }
    if (hoursStr.toLowerCase() == 'closed') {
      return const OpeningEval(status: OpeningStatus.closed);
    }

    // Try em-dash (Google's separator), then ASCII hyphen.
    final parts =
        hoursStr.contains('–') ? hoursStr.split('–') : hoursStr.split('-');
    if (parts.length != 2) return null;

    return _evaluateTimes(parts[0].trim(), parts[1].trim(), now);
  }

  static OpeningEval? _evaluateTimes(
    String openStr,
    String closeStr,
    DateTime now,
  ) {
    final openTime  = _parseAmPm(openStr, now);
    var   closeTime = _parseAmPm(closeStr, now);
    if (openTime == null || closeTime == null) return null;

    // Venues that close after midnight (e.g. "11:00 PM – 2:00 AM"):
    // close time < open time means it wraps to the next calendar day.
    if (closeTime.isBefore(openTime)) {
      closeTime = closeTime.add(const Duration(days: 1));
    }

    final displayHours = '$openStr – $closeStr';

    if (now.isBefore(openTime)) {
      final diff = openTime.difference(now);
      return OpeningEval(
        status: diff <= _openingSoonThreshold
            ? OpeningStatus.openingSoon
            : OpeningStatus.closed,
        todayHours: displayHours,
        untilChange: diff,
      );
    }

    if (now.isAfter(closeTime)) {
      // Already past closing — closed for the rest of today.
      return OpeningEval(status: OpeningStatus.closed, todayHours: displayHours);
    }

    final timeToClose = closeTime.difference(now);
    return OpeningEval(
      status: timeToClose <= _closingSoonThreshold
          ? OpeningStatus.closingSoon
          : OpeningStatus.open,
      todayHours: displayHours,
      untilChange: timeToClose,
    );
  }

  /// Parses "9:00 AM", "10:00 PM", "12:00 AM" into a [DateTime] anchored to
  /// the same calendar date as [now].
  static DateTime? _parseAmPm(String timeStr, DateTime now) {
    final match = RegExp(
      r'(\d{1,2}):(\d{2})\s*(AM|PM)',
      caseSensitive: false,
    ).firstMatch(timeStr.trim());
    if (match == null) return null;

    var    hour   = int.parse(match.group(1)!);
    final  minute = int.parse(match.group(2)!);
    final  period = match.group(3)!.toUpperCase();

    if (period == 'PM' && hour != 12) hour += 12;
    if (period == 'AM' && hour == 12) hour = 0;

    return DateTime(now.year, now.month, now.day, hour, minute);
  }

  static String _weekdayName(int weekday) {
    // DateTime.weekday: 1 = Monday … 7 = Sunday
    const names = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday',
      'Friday', 'Saturday', 'Sunday',
    ];
    return names[(weekday - 1).clamp(0, 6)];
  }
}

// ── Shared status chip widget ─────────────────────────────────────────────────

/// Colour-coded opening-status badge used in both the Nearby Places list tiles
/// and the POI detail sheet.  Renders identically on any light background.
class PoiStatusChip extends StatelessWidget {
  const PoiStatusChip({super.key, required this.eval});

  final OpeningEval eval;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: eval.status.listBgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        eval.status.label,
        style: TextStyle(
          color: eval.status.listColor,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
