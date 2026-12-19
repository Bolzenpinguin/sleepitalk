# Sleepitalk

iOS-App (iOS 26+), die nachts Reden, Schnarchen und Husten erkennt, kurze Clips speichert und morgens eine Zusammenfassung zeigt.

- **Erkennung:** Apples eingebauter Sound-Klassifikator (`SoundAnalysis`), nur erkannte Ereignisse werden als Clip (m4a, mit 2,5 s Vorlauf) gespeichert.
- **Verzögerter Start:** Mikrofon läuft ab Start, ausgewertet wird erst nach der gewählten Einschlafzeit.
- **Transkription:** `Speech`, ausschließlich on-device (Deutsch).
- **Zusammenfassung:** Apple Intelligence (`FoundationModels`), sonst Text nach Muster.
- Alles bleibt lokal auf dem iPhone.

## Bauen
`Sleepitalk.xcodeproj` in Xcode öffnen, unter *Signing & Capabilities* dein Team wählen, auf dem iPhone starten.

Debug: Startargument `-demoNight` (oder Zauberstab-Button) erzeugt eine Demo-Nacht.
