# Rapporti

Rapporti is a Flutter client with a FastAPI backend.

## Run the backend (Windows PowerShell)

Run these commands from the `project` directory. Python 3.12 is installed through the Python install manager:

```powershell
pymanager exec -V:PythonCore\3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
Copy-Item .env.example .env
python -m uvicorn app.main:app --app-dir backend --reload
```

The API uses SQLite by default. Add your own `GEMINI_API_KEY` to `.env` to enable AI generation, diagramming, revision, and assistant answers. Create the key in [Google AI Studio](https://aistudio.google.com/app/apikey). The app is configured for `gemini-3.8-flash`. The API docs are at `http://localhost:8000/docs`.

## Run the Flutter app

Open another terminal in `project`:

```powershell
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8080 --dart-define=API_URL=http://127.0.0.1:8000
```

Open `http://127.0.0.1:8080` in your browser. `flutter pub get` has already resolved the dependencies.

For an Android emulator, use:

```powershell
flutter run --dart-define=API_URL=http://10.0.2.2:8000
```

Desktop and web use `http://localhost:8000` by default.
