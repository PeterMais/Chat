# AI Chat – Swift Playgrounds App

Chat-App für KI-APIs (OpenAI-kompatibel: Mistral, OpenAI, eigene Endpunkte) mit Datei-Uploads.

## Öffnen

- **iPad (Swift Playgrounds 4+)**: Das Projekt (`Package.swift` + `Sources/`) in iCloud Drive ablegen, dann in Swift Playgrounds öffnen. Playgrounds erstellt beim ersten Öffnen automatisch ein App-Paket.
- **Mac (Xcode 14+)**: Ordner öffnen, `AIChat`-Scheme auswählen und starten.

Im `Package.swift` ist `teamIdentifier: "XXXXXXXXXX"` als Platzhalter gesetzt. Swift Playgrounds ersetzt ihn beim ersten Speichern automatisch; in Xcode deine eigene Team-ID eintragen.

## API einrichten

1. Zahnrad oben rechts tippen.
2. Voreinstellung laden (Mistral oder OpenAI) oder eigene Base-URL eingeben.
3. API-Key eintragen (Mistral: console.mistral.ai, OpenAI: platform.openai.com).
4. Modellnamen anpassen, falls gewünscht.

Standard-Anbieter ist Mistral (`https://api.mistral.ai/v1`, Modell `mistral-large-latest`).

## Datei-Uploads

Über das 📎-Symbol im Chat öffnet sich der System-Dateipicker (auch iCloud Drive, Dateien-App). Mehrere Dateien pro Nachricht sind möglich. Je nach Dateityp:

- **Bilder** (PNG, JPEG, GIF, WebP, HEIC, BMP): werden als Base64-Bild direkt an die API gesendet (Vision-Modelle wie `pixtral-large-latest` oder `gpt-4o-mini` sehen sie).
- **Text- und Code-Dateien** (TXT, MD, CSV, JSON, Swift, Python, …): Inhalt wird als Text in die Nachricht eingebettet.
- **Alles andere** (PDF, ZIP, Office, Audio, …): Dateiname, Typ und Größe werden mitgesendet; der binäre Inhalt wird beschrieben, weil OpenAI-kompatible Chat-APIs dafür keinen reinen Text-Kanal haben.

## Hinweise

- Der API-Key wird über `@AppStorage` in den Geräte-Einstellungen gespeichert — für Swift Playgrounds okay, aber nur Test-Keys verwenden.
- Chatverlauf bleibt nur innerhalb der App-Sitzung erhalten; der Reset-Knopf (Pfeil) leert ihn.
- Kontextfenster: die letzten 20 Nachrichten gehen mit an die API (`historyLimit` in `Sources/AIChat/App.swift`).
