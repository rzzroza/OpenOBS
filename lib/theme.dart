import 'package:flutter/material.dart';

/// Design tokens — "On-Air Console": the rack gear of a broadcast control
/// room. Warm-black panels with hairline borders, VU-lamp amber accent and
/// monospace telemetry. Semantic colors (live red, success green) are
/// functional and stay as they are.
const Color kConsoleInk = Color(0xFF0B0D10); // rack black, background
const Color kConsolePanel = Color(0xFF15181D); // panel face: cards, app bar
const Color kConsoleRaised = Color(0xFF1D2127); // raised: inputs, HUD
const Color kConsoleLine = Color(0xFF2C313A); // hairline border
const Color kConsoleAmber = Color(0xFFFFB020); // VU-lamp accent
const Color kConsoleText = Color(0xFFE9ECEF);
const Color kConsoleMuted = Color(0xFF9AA3AC);

/// Daylight side of the same console: neutral greys, no blue cast.
const Color kDayPaper = Color(0xFFF2F3F5);
const Color kDayPanel = Color(0xFFFFFFFF);
const Color kDayRaised = Color(0xFFF7F8FA);
const Color kDayLine = Color(0xFFD9DCE0);
const Color kDayInk = Color(0xFF16181C);
const Color kDayMuted = Color(0xFF6E757D);

/// Type scale: one level per job, no ad-hoc sizes.
/// Page/section title.
const TextStyle kTextTitle =
    TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.3, height: 1.2);
/// Card or screen subtitle.
const TextStyle kTextSubtitle =
    TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.3);
/// Default body text.
const TextStyle kTextBody = TextStyle(fontSize: 14, height: 1.4);
/// Caption, helper and metadata text.
const TextStyle kTextDetail = TextStyle(fontSize: 12, height: 1.4);

/// Monospace telemetry: timecode, FPS, bitrate, dB, file sizes. Tabular
/// figures keep the numbers from dancing as they tick.
const TextStyle kTextMono = TextStyle(
  fontFamily: 'monospace',
  fontSize: 12,
  height: 1.4,
  fontFeatures: [FontFeature.tabularFigures()],
);
