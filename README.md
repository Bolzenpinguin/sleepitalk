# SleepiTalk

iOS-App (iOS 26+), die nachts Reden, Schnarchen und Husten erkennt, kurze Clips speichert und morgens eine Zusammenfassung zeigt.

- **Erkennung:** Apples eingebauter Sound-Klassifikator (`SoundAnalysis`), nur erkannte Ereignisse werden als Clip (m4a, mit 2,5 s Vorlauf) gespeichert.
- **Verzögerter Start:** Mikrofon läuft ab Start, ausgewertet wird erst nach der gewählten Einschlafzeit.
- **Transkription:** `Speech`, ausschließlich on-device (Deutsch).
- **Zusammenfassung:** Apple Intelligence (`FoundationModels`), sonst Text nach Muster.
- **Nachtbericht:** Schnarchanteil, Geräuschpegel pro Minute (Skala 0–100, nicht geeicht), Clips teilen und löschen, Fehlerkennungen entfernen.
- **Tagebuch:** Faktoren wie Kaffee oder Stress, Stimmung beim Aufwachen, Notiz.
- **Trends:** Woche, Monat, Gesamt, Regelmäßigkeit und Vergleich der Nächte mit und ohne Faktor. Zählt Aufnahmen ab einer Stunde.
- **Wecker:** Systemwecker (`AlarmKit`) mit Schlummern; Ausschalten beendet die Aufnahme.
- Alles bleibt lokal auf dem iPhone, außer du teilst einen Clip.

## Bauen
`SleepiTalk.xcodeproj` in Xcode öffnen, unter *Signing & Capabilities* dein Team wählen, auf dem iPhone starten.

Icon neu erzeugen: `swift tools/render_icon.swift SleepiTalk/Assets.xcassets/AppIcon.appiconset && swift tools/strip_alpha.swift SleepiTalk/Assets.xcassets/AppIcon.appiconset/AppIcon.png`

Debug: Startargument `-demoNight` (oder Zauberstab-Button) erzeugt eine Demo-Nacht, `-demoHistory` fünf Wochen für die Trends.

## Design

Farben und Bausteine: `design/tokens.json` und `design/components.md`. Nach einer Farbänderung `python3 tools/generate_palette.py` ausführen. Debug: `-gallery` zeigt alle Bausteine.
