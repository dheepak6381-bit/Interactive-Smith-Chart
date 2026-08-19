# Smith.IO Architecture

This architecture is designed for a high-performance, AI-driven RF engineering tool. It prioritizes real-time visual feedback and seamless integration between traditional engineering solvers and modern LLMs.

## Architecture Flow Diagram

```mermaid
graph TD
    subgraph "User Interface Layer (Flutter)"
        UI[Main Dashboard]
        SC[Interactive Smith Chart]
        SCH[Real-time Schematic]
        AI_CH[AI Assistant Panel]
    end

    subgraph "State & Orchestration"
        CS[CircuitState - ChangeNotifier]
    end

    subgraph "Intelligence Layer"
        NLP[NLP Command Engine]
        LLM[LLM Services - Groq/Gemini]
    end

    subgraph "Engineering Core"
        SOLVER[RF Solver - Math Logic]
        MODELS[Circuit Element Models]
    end

    %% Interactions
    UI -->|Manual Input| CS
    AI_CH -->|NL Command| NLP
    NLP -->|Structured Data| CS
    AI_CH -->|Query| LLM
    
    CS <-->|Parameters| SOLVER
    SOLVER <-->|Impedance Calc| MODELS
    
    CS -->|Reactive Updates| SC
    CS -->|Reactive Updates| SCH
    CS -->|Reactive Updates| UI
    
    style CS fill:#f9f,stroke:#333,stroke-width:4px
    style LLM fill:#bbf,stroke:#333,stroke-width:2px
    style SOLVER fill:#bfb,stroke:#333,stroke-width:2px
```

## Layer Breakdown

### 1. Unified State Management (`CircuitState`)
- Acts as the **Single Source of Truth**.
- Uses the Observer pattern (`ChangeNotifier`) to trigger instant UI repaints when frequency, impedance, or components change.

### 2. Engineering Core (`RF Solver`)
- **Computational Engine**: Handles complex number math for impedance transformation.
- **Analytical Algorithms**: High-speed solvers for Single-Stub and Double-Stub matching problems.

### 3. Intelligence Layer
- **NL Command Engine**: A custom parser that converts phrases like *"Add load 50+j25"* into structured circuit elements.
- **Hybrid AI Integration**: Combines local deterministic parsing with remote LLM (Groq/Gemini) capabilities for educational explanations.

### 4. Reactive UI Rendering
- **Custom Graphics**: High-performance canvas painting for the Smith Chart with professional labeling.
- **Visual Feedback**: Real-time trajectory plotting and schematic updates for a "Live Tuning" experience.

---
**Pitch Highlight**: *"Smith.IO bridges the gap between complex RF engineering theory and modern, AI-assisted intuition, providing real-time feedback with laboratory-grade accuracy."*
