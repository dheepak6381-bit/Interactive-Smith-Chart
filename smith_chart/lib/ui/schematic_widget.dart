import 'package:flutter/material.dart';
import 'package:smith_chart/models/circuit_element.dart';

class SchematicWidget extends StatelessWidget {
  final List<CircuitElement> elements;

  const SchematicWidget({required this.elements, super.key});

  @override
  Widget build(BuildContext context) {
    // Horizontal list of components
    // [Source] -> [Elem N] -> ... -> [Elem 1] -> [Load]
    // Note: CircuitState.elements[0] is LOAD. elements[1..N] are added towards source.
    // So schematic flow: Source (Left) -> ... -> Load (Right).
    // Or Standard RF: Load (Right) -> Matching -> Source (Left).

    // We will render Right-to-Left essentially, or reverse the list for Left-to-Right display.
    // Standard Schematic: S (Source) ---- [ T-Line ] ---- [Load]

    final reversedElements = elements.reversed.toList(); // [Last, ..., Load]
    // If elements = [Load, Line], reversed = [Line, Load].
    // We want to draw: Source -> Line -> Load.
    // So reversed list order is correct for Left-to-Right drawing if we assume Source is at start of list?
    // Wait. components added "sequentially from Load toward Source".
    // [Load, Line1, Stub1].
    // Physical: Source -> Stub1 -> Line1 -> Load.
    // So `reversed` order [Stub1, Line1, Load] is correct for Left-to-Right schematic.

    return Container(
      height: 120,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey[300]!),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "REAL-TIME SCHEMATIC",
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: reversedElements.length + 1, // +1 for Source
              separatorBuilder: (ctx, i) => Container(
                width: 20,
                height: 2,
                color: Colors.black,
                margin: const EdgeInsets.symmetric(horizontal: 0),
              ),
              itemBuilder: (ctx, i) {
                if (i == 0) {
                  return _buildSource();
                }
                return _buildElement(reversedElements[i - 1]);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSource() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.black, width: 2),
          ),
          child: const Center(
            child: Text("S", style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
        const SizedBox(height: 4),
        const Text("Source", style: TextStyle(fontSize: 10)),
      ],
    );
  }

  Widget _buildElement(CircuitElement e) {
    if (e is TransmissionLine) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 60,
            height: 20,
            decoration: BoxDecoration(
              border: Border(
                top: const BorderSide(color: Colors.black, width: 2),
                bottom: const BorderSide(color: Colors.black, width: 2),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "TL: ${(e.value * 100).toStringAsFixed(1)}cm",
            style: const TextStyle(fontSize: 10),
          ),
        ],
      );
    } else if (e is ShortStub || e is OpenStub) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(width: 2, height: 20, color: Colors.black), // Tap
          Container(
            width: 20,
            height: 40,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.black),
              color: Colors.grey[200],
            ),
            child: Center(
              child: Text(
                e is ShortStub ? "S.C" : "O.C",
                style: const TextStyle(fontSize: 8),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "Stub: ${(e.value * 100).toStringAsFixed(1)}cm",
            style: const TextStyle(fontSize: 10),
          ),
        ],
      );
    } else if (e is LoadElement) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 30,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Center(
              child: Text(
                "ZL",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Text("Load", style: TextStyle(fontSize: 10)),
        ],
      );
    } else {
      // Series/Shunt Discrete
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 30,
            height: 20,
            decoration: BoxDecoration(border: Border.all(color: Colors.black)),
            child: const Center(
              child: Icon(Icons.electrical_services, size: 16),
            ),
          ),
          const SizedBox(height: 4),
          Text(e.displayName, style: const TextStyle(fontSize: 8)),
        ],
      );
    }
  }
}
