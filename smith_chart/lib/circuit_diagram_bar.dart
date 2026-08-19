import 'package:flutter/material.dart';
import 'package:smith_chart/models/circuit_element.dart';

class CircuitDiagramBar extends StatelessWidget {
  final List<CircuitElement> elements;

  const CircuitDiagramBar({required this.elements, super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 100,
      color:
          Colors.transparent, // Background handled by parent gradient if needed
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: elements.length + 1, // + Source
        itemBuilder: (context, index) {
          if (index == elements.length) {
            return _buildCard('SOURCE', Icons.input, const Color(0xFF00FF00));
          }
          final el = elements[index];
          return _buildElementCard(el);
        },
      ),
    );
  }

  Widget _buildElementCard(CircuitElement el) {
    IconData icon;
    Color color = const Color(0xFF00F0FF); // Cyan

    switch (el.type) {
      case ElementType.load:
        icon = Icons.move_to_inbox;
        color = Colors.orangeAccent;
        break;
      case ElementType.seriesInductor:
      case ElementType.shuntInductor:
        icon = Icons.grain;
        break;
      case ElementType.seriesCapacitor:
      case ElementType.shuntCapacitor:
        icon = Icons.horizontal_rule;
        break;
      default:
        icon = Icons.device_unknown;
    }

    if (el.type.toString().contains('Shunt')) {
      color = const Color(0xFFFF0055); // Magenta for Shunt
    }

    return Container(
      width: 100,
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF16213E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.5)),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.1), blurRadius: 4)],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 4),
          Text(
            el.displayName
                .toUpperCase()
                .replaceAll('SERIES', 'SER')
                .replaceAll('SHUNT', 'SHT'),
            style: TextStyle(
              fontSize: 8,
              color: Colors.white.withValues(alpha: 0.7),
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
          ),
          Text(
            '${el.value} ${el.unit}',
            style: const TextStyle(
              fontSize: 10,
              color: Colors.white,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(String label, IconData icon, Color color) {
    return Container(
      width: 100,
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade800),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.grey,
              fontSize: 10,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
