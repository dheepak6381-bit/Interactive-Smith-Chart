import 'package:flutter/material.dart';

enum TutorialCategory {
  basics,
  theory,
  realWorld,
}

class Tutorial {
  final String id;
  final String title;
  final TutorialCategory category;
  final String description;
  final String? problemStatement;
  final String detailedMarkdown;
  final double frequency; // in Hz
  final double loadR;
  final double loadX;
  final double targetZ;
  final IconData icon;
  final String? imagePath;

  const Tutorial({
    required this.id,
    required this.title,
    required this.category,
    required this.description,
    this.problemStatement,
    required this.detailedMarkdown,
    required this.frequency,
    required this.loadR,
    required this.loadX,
    this.targetZ = 50.0,
    required this.icon,
    this.imagePath,
  });
}

final List<Tutorial> allTutorials = [
  // --- BASICS ---
  const Tutorial(
    id: 'basics_intro',
    title: '1. Introduction to the Smith Chart',
    category: TutorialCategory.basics,
    description: 'Understand the fundamental layout of the Smith Chart and the Reflection Coefficient (Gamma) plane.',
    frequency: 1e9,
    loadR: 50.0,
    loadX: 0.0,
    icon: Icons.explore,
    detailedMarkdown: '''
# Introduction to the Smith Chart

The Smith Chart is essentially a polar plot of the complex **Reflection Coefficient (Γ)**. 

Every point on the chart represents a specific complex impedance (Z = R + jX), normalized to the characteristic impedance of the system (Z₀, usually 50 Ω).

### Key Basics:
1. **The Center (Prime Center):** This is the holy grail. It represents a perfectly matched load (Z = Z₀, or normalized z = 1 + j0). Here, the reflection coefficient is 0, meaning all power is transferred and none is reflected back.
2. **The Horizontal Axis:** This is the pure resistance line. Any point on this line has zero reactance (X = 0). The far left is a short circuit (0 Ω), and the far right is an open circuit (∞ Ω).
3. **Upper Hemisphere:** Inductive reactance (+jX).
4. **Lower Hemisphere:** Capacitive reactance (-jX).

### Normalization
To use the chart universally, we divide our actual impedance by Z₀.
z = Z / Z₀ = (R + jX) / Z₀

Try moving the load point around the center to see how the Reflection Coefficient magnitude (|Γ|) and Voltage Standing Wave Ratio (VSWR) change!
''',
  ),
  const Tutorial(
    id: 'basics_rx',
    title: '2. Plotting Impedance (R & X Circles)',
    category: TutorialCategory.basics,
    description: 'Learn how the Resistance and Reactance circles are formed and how to locate a load.',
    problemStatement: 'Locate a load of Z = 25 + j50 Ω on a 50 Ω system.',
    frequency: 1e9,
    loadR: 25.0,
    loadX: 50.0,
    icon: Icons.radar,
    detailedMarkdown: '''
# Plotting Impedance

The Smith Chart is constructed from two sets of overlapping circles: **Constant Resistance (R) Circles** and **Constant Reactance (X) Arcs**.

### Problem Breakdown
* **Z_L = 25 + j50 Ω**
* **Z₀ = 50 Ω**

**Step 1: Normalize the Impedance**
z_n = (25 + j50) / 50 = 0.5 + j1.0

**Step 2: Find the R Circle**
Locate the circle that passes through 0.5 on the main horizontal axis. All points on this circle have a normalized resistance of 0.5.

**Step 3: Find the X Arc**
Because the reactance is positive (+j1.0), we look in the upper half of the chart. Follow the outer edge until you find the arc labeled 1.0.

**Step 4: Intersect**
The point where the R=0.5 circle and the X=1.0 arc intersect is your load point!

In physical terms, this means adding a series component will move you along the Constant Resistance circle, while adding a shunt component will require us to look at the Admittance (Y) chart.
''',
  ),

  // --- THEORY ---
  const Tutorial(
    id: 'theory_quarter_wave',
    title: 'Transmission Line Matching (λ/4)',
    category: TutorialCategory.theory,
    description: 'A fundamental matching technique using a quarter-wave (λ/4) transformer.',
    problemStatement: 'Transform Z_L = 100 Ω to 25 Ω using a Z₀ = 50 Ω system.',
    frequency: 1e9,
    loadR: 100.0,
    loadX: 0.0,
    targetZ: 25.0,
    icon: Icons.linear_scale,
    detailedMarkdown: '''
# Quarter-Wave Transformer

The λ/4 transformer is a simple way to match two real impedances using a piece of transmission line.

### Theory
A transmission line of length l = λ/4 (or 90° electrical length) has a unique property: it inverts the normalized impedance.
The input impedance Z_in looking into a quarter-wave line terminated by Z_L is:
Z_in = (Z_T)² / Z_L
Where Z_T is the characteristic impedance of the quarter-wave line itself.

### Solution
1. We have f = 1000 MHz, λ = 0.3 m.
2. We want Z_in = 25 Ω and we have Z_L = 100 Ω.
3. We need a special transmission line with impedance:
   Z_T = √(Z_in × Z_L) = √(25 × 100) = √(2500) = 50 Ω
4. Physical length: l = λ/4 = 0.3 / 4 = 0.075 m (7.5 cm).

**Apply this to the lab:** Add a Series Transmission Line, set its Z₀ to 50 Ω, and its length to 0.25λ. Notice how it rotates exactly 180 degrees around the center of the Smith Chart!
''',
  ),
  const Tutorial(
    id: 'theory_single_stub',
    title: 'Single Stub Matching',
    category: TutorialCategory.theory,
    description: 'Matching using a series transmission line plus a shunt stub.',
    problemStatement: 'Match Z_L = 60 - j80 Ω to a 50 Ω system.',
    frequency: 1e9,
    loadR: 60.0,
    loadX: -80.0,
    icon: Icons.call_split,
    detailedMarkdown: '''
# Single Stub Matching

Single stub matching is highly practical because we can place a stub (a short piece of transmission line, either open or short-circuited) at a specific distance d from the load to cancel out reactive mismatches.

### Problem Breakdown
* Z_L = 60 - j80 Ω
* Z₀ = 50 Ω

### Solution Steps
1. **Normalize Load:** z_L = 1.2 - j1.6. Plot this point.
2. **Convert to Admittance:** Draw a line through the center to the opposite side to find y_L. (Or use the Admittance Y-chart).
3. **Move along the line (Distance d):** We rotate *Towards Generator* (clockwise) along the constant VSWR circle until we hit the g = 1 circle (the unity conductance circle).
   - At this point, the admittance is y_in = 1 + jb. 
   - Let's say we hit y_in = 1 + j1.45.
   - The distance rotated is our line length d.
4. **Cancel Susceptance (Stub Length l):** We now need to add a shunt stub that provides a susceptance of -j1.45 to cancel the +j1.45, leaving us with exactly y_in = 1 + j0 (Matched!).
   - If using a shorted stub, we start at y = ∞ (right side) and rotate clockwise until we hit -j1.45. The distance rotated is our stub length l.

**Check the visual preview panel to see the exact rotations!**
''',
  ),
  const Tutorial(
    id: 'theory_double_stub',
    title: 'Double Stub Matching',
    category: TutorialCategory.theory,
    description: 'Advanced matching using two shunt stubs separated by a fixed distance.',
    problemStatement: 'Match a highly mismatched load using two fixed-position stubs.',
    frequency: 1e9,
    loadR: 20.0,
    loadX: 60.0,
    icon: Icons.alt_route,
    detailedMarkdown: '''
# Double Stub Matching

While a single stub requires you to place the stub at an exact, variable distance from the load, **Double Stub Matching** allows you to place two stubs at fixed locations (e.g., d₁=0 and d₂=λ/8) and only tune their lengths. This is much easier to manufacture and adjust in real life!

### Problem Setup
* We have two shunt stubs separated by a distance d (often λ/8 or 3λ/8).
* First stub is placed directly at the load (d₁ = 0).

### Solution Steps
1. **Rotate the 1+jb Circle:** Since the second stub can only add susceptance, it must lie on the g=1 circle. We rotate the g=1 circle *Towards Load* by the distance d between the stubs to create the "Forbidden Region" limit circle.
2. **First Stub:** We add susceptance via the first stub to move our admittance point until it intersects this rotated g=1 circle.
3. **Transmission Line:** We travel along the transmission line distance d. Since we deliberately intersected the rotated circle, this travel guarantees we will perfectly land on the actual g=1 circle!
4. **Second Stub:** We add susceptance via the second stub to travel along the g=1 circle directly into the matched center.

Double stub matchers are common in laboratory waveguide tuners!
''',
  ),

  // --- REAL WORLD ---
  const Tutorial(
    id: 'rw_wifi_24ghz',
    title: '2.4 GHz Wi-Fi Router Antenna',
    category: TutorialCategory.realWorld,
    description: 'A PCB trace antenna for a standard 802.11 b/g/n Wi-Fi router. The antenna is slightly detuned due to the plastic enclosure surrounding it.',
    problemStatement: 'The antenna impedance was measured as Z = 35 - j15 Ω at 2.4 GHz. Design a matching network to achieve a perfect 50 Ω match to maximize signal strength.',
    frequency: 2.4e9,
    loadR: 35.0,
    loadX: -15.0,
    icon: Icons.wifi,
    imagePath: 'assets/images/wifi.png',
    detailedMarkdown: '''
# 2.4 GHz Wi-Fi Router Antenna

In consumer electronics, antennas are often printed directly onto the PCB (trace antennas). However, when you put the PCB inside a plastic router casing, the dielectric properties of the plastic *detune* the antenna, shifting its resonant frequency and impedance.

### The Physical Setup
* **Frequency:** 2.4 GHz (Standard Wi-Fi band).
* **Target:** 50 Ω (Standard impedance for RF transceiver chips).
* **Measured Load:** 35 - j15 Ω. 
  - The real part (35 Ω) is the radiation resistance.
  - The imaginary part (-j15 Ω) means the antenna is acting slightly capacitive.

### Real-World Matching Components
To match this on a PCB, we don't use transmission line stubs because they would be too large. Instead, we use **Lumped Elements** (Surface Mount Device - SMD capacitors and inductors).

1. **Move to the Conductance Circle:** Add a **Series Inductor** to cancel some capacitance and move the impedance up the constant resistance circle until it intersects the g=1 admittance circle.
2. **Move to the Center:** Once on the g=1 circle, add a **Shunt Capacitor** (placed parallel to ground on the PCB) to ride the conductance circle perfectly into the 50 Ω center.
''',
  ),
  const Tutorial(
    id: 'rw_rfid_915mhz',
    title: 'UHF RFID Tag Tuning',
    category: TutorialCategory.realWorld,
    description: 'A passive UHF RFID chip has an inherently high capacitive input impedance. It must be matched to a half-wave dipole antenna printed on the shipping label.',
    problemStatement: 'The RFID IC has an impedance of Z = 10 - j150 Ω at 915 MHz. Match this highly capacitive load to a 50 Ω system.',
    frequency: 915e6,
    loadR: 10.0,
    loadX: -150.0,
    icon: Icons.qr_code_scanner,
    imagePath: 'assets/images/rfid.png',
    detailedMarkdown: '''
# UHF RFID Tag Tuning

Passive RFID tags don't have batteries. They harvest power from the radio waves sent by the reader. To do this efficiently, the tiny microchip inside the tag has an internal diode rectifier, creating a highly capacitive input impedance.

### The Physical Setup
* **Frequency:** 915 MHz (UHF RFID band).
* **Target:** 50 Ω.
* **Measured Load:** 10 - j150 Ω (Severely capacitive).

### Real-World Matching
Printed on a flexible sticker, we cannot use SMD components. We use **distributed matching** directly in the antenna geometry!

The antenna is designed as an inductively coupled loop. On the Smith Chart, this is modeled as adding a **Shunt Inductor** (the loop itself) to bring the admittance up, followed by a **Series Transmission Line** (the dipole arms).
''',
  ),
  const Tutorial(
    id: 'rw_mri_64mhz',
    title: 'Medical 1.5T MRI RF Coil',
    category: TutorialCategory.realWorld,
    description: 'A surface RF coil used in a 1.5 Tesla MRI scanner. The coil acts mostly as an inductor and must be tuned exactly to the Larmor frequency of hydrogen.',
    problemStatement: 'The coil measures Z = 5 + j200 Ω at 64 MHz. Match this highly inductive, low-resistance coil to a 50 Ω amplifier.',
    frequency: 64e6,
    loadR: 5.0,
    loadX: 200.0,
    icon: Icons.medical_services,
    imagePath: 'assets/images/mri.png',
    detailedMarkdown: '''
# Medical 1.5T MRI RF Coil

In MRI scanners, massive RF coils blast the patient's body with RF pulses. These coils are massive loops of copper tubing.

### The Physical Setup
* **Frequency:** ~64 MHz (The exact Larmor frequency of Hydrogen at 1.5 Tesla).
* **Measured Load:** 5 + j200 Ω.
  - The copper loop has very low resistance (5 Ω).
  - It acts as a massive inductor (+j200 Ω).

### Real-World Matching Components
Because MRI uses thousands of watts of RF power, we use giant, high-voltage, non-magnetic **Variable Capacitors**.

1. **Tuning Capacitor (Series C):** A large capacitor placed in series cancels the massive +j200 Ω inductance. This moves the impedance straight down the R=5 circle.
2. **Matching Capacitor (Shunt C):** A second capacitor is placed in parallel to transform the 5 Ω real resistance up to 50 Ω.
''',
  ),
  const Tutorial(
    id: 'rw_5g_base_station',
    title: '5G Base Station Power Amp',
    category: TutorialCategory.realWorld,
    description: 'A GaN (Gallium Nitride) power amplifier transistor used in a 5G macro cell tower requires specific load-pull matching.',
    problemStatement: 'The required optimal load for the transistor is Z = 15 - j10 Ω at 3.5 GHz. Design an output matching network.',
    frequency: 3.5e9,
    loadR: 15.0,
    loadX: -10.0,
    icon: Icons.cell_tower,
    imagePath: 'assets/images/5g.png',
    detailedMarkdown: '''
# 5G Base Station Power Amplifier

Modern 5G towers use Gallium Nitride (GaN) transistors because they handle massive power. Transistors do not have a 50 Ω output. They must be explicitly matched to a specific impedance to deliver maximum power (Load-Pull).

### The Physical Setup
* **Frequency:** 3.5 GHz (Sub-6 GHz 5G band).
* **Target:** 50 Ω Antenna.
* **Optimal Transistor Load:** 15 - j10 Ω.

### Real-World Matching Components
At 3.5 GHz, lumped SMD components act unpredictably. The matching network is designed using **Microstrip Transmission Lines** printed on high-frequency PCB substrate.

The PCB designer uses **Stepped Impedance Lines** and **Radial Stubs**. On the Smith Chart, this is:
1. A **Series Transmission Line** of a specific width.
2. An **Open-Circuited Shunt Stub** to add precise capacitance.
''',
  ),
];
