# SleepiTalk components

Colours: `tokens.json` → `python3 tools/generate_palette.py` → `Shared/Palette.swift`.
Views use `Palette.<role>`, never raw colours. Icons are SF Symbols, type is the
system serif (New York) for headlines and SF Pro for the rest. Dark only: the app
is used in a dark bedroom, so no large bright areas and no saturated colours. All building blocks on one screen: launch argument `-gallery`.

```
SpeechBubble            the signature shape, taken from the app icon
  variants  filled (surface-raised) on the start screen, outlined (surface) while recording
  states    waiting: 1 pt accent outline / listening: outline grows with loudness,
            takes the colour of the detected sound
  rule      at most one per screen

PrimaryButtonStyle      full width, min height 56
  states    default, pressed (80 %), disabled (surface-raised, text-muted)
  tokens    bg accent-fill, text on-accent
  rule      one per screen

Chip                    min height 44
  states    off (surface-raised, text) / on (accent-fill, on-accent, 1 pt accent outline)
  a11y      real button, selected trait
  used in   factors, event filter

SettingRow              icon, title, control; min height 56
  states    at accessibility text sizes the control moves below the title
  a11y      controls keep their own label

card                    surface, border 1, radius 20
  states    default / highlighted: 2 pt in the event colour while a clip plays

SectionTitle            serif title3, header trait
StatTile, KindCounts    number plus icon plus label; colour is never the only signal
FlowLayout              wraps chips onto as many rows as needed

Text field              surface-raised, border-input, radius 12, placeholder text-muted
Mood picker             5 emoji with labels / on: accent-fill, on-accent label
Charts                  flat colour per sound: talking, snoring, coughing; accent otherwise;
                        gaps stay gaps
Trend comparison        arrow plus text; success and warning only where better or worse is clear
Live Activity, alarm    same palette through Shared/Palette.swift
```

Empty states: a night without events, no trends yet, no factor comparison yet.
Each says what is missing in one sentence.
