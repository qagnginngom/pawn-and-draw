Pawn & Draw — 3-Role Custom Vietnamese Font Setup (res://assets/fonts/)
========================================================================
Configured directly in res://scripts/game_fonts.gd:

1. font_accent  -> res://assets/fonts/BarlowCondensed-BlackItalic.ttf
   Used for: Lobby menu items (01..06 QUIT), PAWN & DRAW logo, Turn Banner,
   CHECKMATE! / VICTORY! banners, Cut-Ins, comic pop texts.
   (Already bold & italic — keep extra skew/rotation subtle!)

2. font_display -> res://assets/fonts/BarlowCondensed-Bold.ttf
   Used for: Panel headers, Card names & Energy cost numbers, Energy counters,
   PersonaButton labels, Radial Menu choices, board coordinates & deck badges.

3. font_body    -> res://assets/fonts/ChakraPetch-SemiBold.ttf
   Global Theme default for Label, RichTextLabel, LineEdit, OptionButton, TextEdit.
   Used for: Card descriptions & tags, Settings menu, IP input, tooltips,
   Dealer comments, Quit confirmation dialog, and bottom Lobby tip.

Fallback safety:
- If any file is missing, it falls back cleanly to another loaded font or
  ThemeDB.fallback_font without crashing.
- Unicode symbols (♔ ♕ ♖ ♗ ♘ ♙ → ↔ ▶ ⚠ 🔒) automatically fall back to Godot's
  built-in font so they never render as missing squares.
- Startup logs print 3 lines `[FONTS] accent / display / body : OK|MISSING`.
