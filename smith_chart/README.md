# SMITH CHART.IO

**SMITH CHART.IO** is a Next-Gen RF Engineering platform designed to democratize electromagnetic education. It moves beyond static paper charts by providing a **live engineering playground** with real-time trajectory plotting, "Digital Twin" wave simulations, and local AI assistance.

## 🚀 Key Features

*   **Interactive Smith Chart:** Real-time impedance plotting with "Neon-Glow" path tracing and dynamic admittance mapping.
*   **Wave Visualizer:** A physics-accurate EM Wave simulator that renders standing waves ($V_{max}/V_{min}$) based on transmission line reflection coefficients.
*   **AI Access Gateway:** Dual-portal login system (Student/Faculty) with a randomized RF key-concept proficiency assessment to unlock the lab.
*   **NLP Intent Engine:** Natural Language command interface (e.g., *"Add a 50 ohm load"*) that treats the AI as a "Pair Engineer".
*   **Local Neural Network:** Built-in multi-layer perceptron (MLP) for offline matching network predictions.
*   **Smart Tutor:** Integrated with **Groq (Llama 3)** and **Google Gemini** for high-level conceptual explanations and problem solving.

## 🛠 Tech Stack

### App Engine (Frontend/Logic)
*   **Framework:** Flutter (Dart 3.0+)
*   **Styling:** Glassmorphism UI + Custom Paint (Canvas)
*   **Visualization:** Interactive Viewer (Zoom/Pan), Custom Shaders
*   **State Management:** Provider / ChangeNotifier

### AI Core (Backend/Hybrid)
*   **Local Inference:** Custom Dart MLP (3-Layer Perceptron) for $Z_{in} \to \Gamma$ predictions.
*   **Cloud Inference:** Groq API (Llama 3 8B) for ultra-fast chat, Google Gemini for reasoning.
*   **Data Factory:** Synthetic dataset generator (10,000+ RF scenarios) for model training.

## ⚙️ Setup & Installation

### Prerequisites
1.  **Flutter SDK** (3.0 or higher) installed.
2.  **Dart SDK** installed.
3.  **API Keys** for Groq and Gemini (Optional for UI, required for AI Chat).

### 1. Project Setup
Clone :
```bash

cd smith_chart
```

Install dependencies:
```bash
flutter pub get
```


### 2. Configuration
You can run the app without keys, but for full AI functionality, you should pass them at runtime or set them in your environment.

### 3. Run the Application
**Web (Recommended for demos):**
```bash
flutter run -d chrome --web-renderer canvaskit \
  --dart-define=GROQ_KEY=your_groq_key \
  --dart-define=GEMINI_KEY=your_gemini_key
```

**Local Mobile/Desktop:**
```bash
flutter run
```

## 📂 Project Structure

```
├── lib/
│   ├── ai/               # AI Logic (nlp_engine.dart, data_factory.dart, mlp.dart)
│   ├── ui/               # Glassmorphism UI (tuning_knob.dart, glass_panel.dart)
│   ├── smith_chart_widget.dart  # Core Chart Rendering Logic
│   ├── main.dart         # Entry point & App Routing
│
├── android/              # Native Android config
├── ios/                  # Native iOS config
├── web/                  # Web entry point
├── pubspec.yaml          # Dependencies
└── README.md             # Project Documentation
```

## 🧠 AI Excellence Overview
*   **Local MLP:** A completely offline neural network written in pure Dart that predicts matching stub lengths.
*   **Data Factory:** A procedural generation engine that creates thousands of random load/source combinations to train the local model.
*   **Intent Parser:** Regex and keyword-based NLP system to convert text commands into simulation state changes.

## 🤝 Contribution
1.  Fork the repository.
2.  Create a feature branch (`git checkout -b feature/NewFeature`).
3.  Commit your changes.
4.  Push to the branch and open a Pull Request.

---
**Publisher:** Akatsuki | RF Excellence
Refer this link for presentation video: https://drive.google.com/file/d/1p7vVOliyrKjreuE18YjIdy7J5dthekgs/view?usp=drive_link

The file below is the zip file's drive link: https://drive.google.com/file/d/1W9dNDBywywMRMwrXQ7Zl4a7HqSJdjSkf/view?usp=sharing
version 1 App link : https://smithchartakatsuki.netlify.app/
version 2 App link: https://smithchartpro.netlify.app/