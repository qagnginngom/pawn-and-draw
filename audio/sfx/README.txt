Pawn & Draw — Custom SFX Directory (res://audio/sfx/)
======================================================
Drop any .ogg, .wav, or .mp3 file here. The game automatically prioritizes real
audio files over the built-in synthesized fallbacks (and scans this folder on startup).

--- UI, Lobby & Interactive Arena Props ---
- pop         (Lobby empty click / floating chess piece pop)
- chip        (Poker Chip Stack bounce & spill)
- bell        (Chess Bell ring)
- clink       (Neon Cocktail ice clink & sip)
- switch      (Arena Mood Switch click)
- boing       (Mini Bobble Pawn wobble)
- hover       (Menu / button / card hover)
- select      (Menu / button / piece click)
- error       (Invalid action / locked End Turn)

--- Card Draw Animations (Master Duel Style) ---
- card_draw   (Card leaving deck — ascending pitch 0.95 -> 1.23 in opening cascade!)
- card_flip   (Mid-air fake-3D card flip)
- card_snap   (Card landing snap into hand)
- draw        (Fallback draw sound)

--- Combat, Finishers & Cut-In ---
- cutin       (Persona-style Cut-In slash banner)
- shoot       (Buckshot blast fire)
- shell       (Brass shotgun shells ejecting/bouncing)
- slash       (Iaijutsu katana dash & cut)
- slam        (Meteor Slam ground impact — alias: execute)
- crack       (Floor crack / split / piece break)
- snipe       (Railgun laser fire)
- charge      (Railgun laser charge-up)
- shatter     (Victim/debris shatter & rare lobby piece explosion)
- checkmate   (King capture / victory finisher — alias: finisher)

--- Chess & Tactical Card Events ---
- piece_move          (Piece landing "clack" — pitch 0.93-1.07, skipped during Finishers; alias: move)
- piece_select        (Clicking your own chess piece on board; fallback: select)
- piece_capture_move  (Optional non-finisher capture landing sound; fallback: piece_move)
- move                (Fallback normal chess move)
- capture             (Fallback capture)
- swap        (Twin Swap card)
- trap_place  (Bear Trap / Landmine placed)
- trap_snap   (Bear Trap triggered)
- mine_boom   (Landmine exploded)
- wall        (Decoy Wall placed)
- bribe       (Bribe lock applied)
- promote     (Pawn promotion awakening)
- overdrive   (Overdrive +2 plays)
- check       (King in check alert)
- win         (Victory fanfare)

Diagnostics: Check Godot's Output window after pressing F5 for `[SFX] ...` logs.
