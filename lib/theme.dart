import 'package:flutter/material.dart';

/// Design tokens (obsidian dark) per docs/superpowers/specs/2026-12-21-master-ui-redesign-design.md.
const Color kObsidianBackground = Color(0xFF090D16);
const Color kObsidianCard = Color(0xFF1E293B);
/// Subtle border on top of the background.
const Color kObsidianBorder = Color(0xFF334155);
/// Spec accent default (#38BDF8); user accent setting still overrides.
const Color kObsidianAccent = Color(0xFF38BDF8);

/// Elevated surface above background (dashboard gradient, HUD background).
const Color kObsidianSurface = Color(0xFF0B1220);

/// Type scale: one level per job, no ad-hoc sizes.
/// Page/section title.
const TextStyle kTextTitle =
    TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.2, height: 1.2);
/// Card or screen subtitle.
const TextStyle kTextSubtitle =
    TextStyle(fontSize: 16, fontWeight: FontWeight.w600, height: 1.3);
/// Default body text.
const TextStyle kTextBody = TextStyle(fontSize: 14, height: 1.4);
/// Caption, helper and metadata text.
const TextStyle kTextDetail = TextStyle(fontSize: 12, height: 1.4);
