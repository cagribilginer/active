# active

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

------

### Running the Travel Companion (Ollama Local Agent)

This project uses a local Ollama agent for the AI-powered Travel Companion feature.

#### Requirements

* Ollama installed and running locally
* Python environment for the backend
* Flutter environment set up

#### Steps to run the project

Open **3 separate terminals**:

**1. Start Ollama service**

```bash
ollama serve
```

**2. Start the backend server**

```bash
cd ai-backend
./run_server.sh
```

**3. Run the Flutter app**

```bash
flutter clean
flutter pub get
flutter run -d macos
```

#### Notes

* The system relies on a locally running Ollama instance.
* It may not work on other machines unless:

  * Ollama is installed and running, or
  * The backend is hosted and accessible remotely.
