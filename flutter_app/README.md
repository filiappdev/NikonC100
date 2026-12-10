# Rilievo Disto — Flutter Port

Porting completo dell'applicazione **Rilievo Disto** in Flutter (Dart + Material 3).

## Funzionalità incluse

- **Header & Impostazioni**: Titolo cantiere, selettore modello (`DISTO Classic` / `DISTO D5`), tema chiaro/scuro persistito su `SharedPreferences` e login Google opzionale con sincronizzazione cloud Firebase Firestore.
- **Acquisizione Schermo & OCR**: Fotocamera live (`camera`) con guida rettangolare arancione o selettore galleria (`image_picker`), pre-elaborazione contrasto/scala di grigi (`package:image`) ed estrazione misura con `google_mlkit_text_recognition`.
- **Dettatura Vocale (`it-IT`)**: Riconoscimento vocale tramite `speech_to_text` per `Misura da punto`, `A punto` e `Note`, più copia rapida dell'ultimo `A punto`.
- **Mirino Collimato (`DA` / `A`)**: Sovrapposizione live su fotocamera ed editor interattivo (`CrosshairEditorScreen`) con trascinamento diretto e cursori `Posizione X`, `Posizione Y`, `Scala`, `Angolo`, salvataggio immagine collimata e conservazione dell'originale per modifiche future.
- **Database Locale & Esportazione**: Persistenza su SQLite (`sqflite`), tabella a 6 colonne con anteprima zoomabile (`InteractiveViewer`), modifica/eliminazione/svuotamento ed export/condivisione nativa (`share_plus`) di `.xlsx`, `.csv` e `_pacchetto_completo.zip` (`CSV + JSON + XLSX + foto/`).

## Avvio in locale

```bash
cd flutter_app
flutter pub get
flutter run
```

### Permessi nativi richiesti

- **Android (`android/app/src/main/AndroidManifest.xml`)**: `CAMERA`, `RECORD_AUDIO`, `INTERNET`.
- **iOS (`ios/Runner/Info.plist`)**: `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`.
- **Firebase nativo**: esegui `flutterfire configure` se vuoi generare `google-services.json` / `GoogleService-Info.plist` per le build mobile; l'app legge comunque `assets/firebase-applet-config.json` all'avvio.
