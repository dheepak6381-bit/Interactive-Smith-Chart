import 'package:flutter/material.dart';
import 'package:smith_chart/models/circuit_element.dart';

class SchematicWidget extends StatelessWidget {
  final List<CircuitElement> elements;

  const SchematicWidget({required this.elements, super.key});

  String _formatLength(double value, bool isElectricalLength, double velocityFactor) {
    if (isElectricalLength) {
      return '${value.toStringAsFixed(3)} λ (VF=${velocityFactor.toStringAsFixed(2)})';
    }
    return '${(value * 100.0).toStringAsFixed(2)} cm (VF=${velocityFactor.toStringAsFixed(2)})';
  }

  @override
  Widget build(BuildContext context) {
    // Physical order left-to-right: Source -> Last element -> ... -> Load (index 0)
    final reversedElements = elements.reversed.toList();

    return Container(
      height: 124,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'REAL-TIME SCHEMATIC (SOURCE → LOAD)',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey),
          ),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: reversedElements.length + 1,
              separatorBuilder: (ctx, i) => Center(
                child: Container(width: 20, height: 2, color: Theme.of(context).colorScheme.onSurface),
              ),
              itemBuilder: (ctx, i) {
                if (i == 0) return _buildSource(context);
                return _buildElement(context, reversedElements[i - 1]);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSource(BuildContext context) {
    final fg = Theme.of(context).colorScheme.onSurface;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: fg, width: 2),
          ),
          child: const Center(child: Text('S', style: TextStyle(fontWeight: FontWeight.bold))),
        ),
        const SizedBox(height: 4),
        const Text('Source', style: TextStyle(fontSize: 10)),
      ],
    );
  }

  Widget _buildElement(BuildContext context, CircuitElement e) {
    final fg = Theme.of(context).colorScheme.onSurface;
    if (e is TransmissionLine) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 20,
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: fg, width: 2),
                bottom: BorderSide(color: fg, width: 2),
              ),
            ),
            child: Center(
              child: Text(
                e.characteristicImpedance != null ? '${e.characteristicImpedance!.toStringAsFixed(0)}Ω' : 'TL',
                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _formatLength(e.value, e.isElectricalLength, e.velocityFactor),
            style: const TextStyle(fontSize: 9, fontFamily: 'monospace'),
          ),
        ],
      );
    } else if (e is ShortStub) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(width: 2, height: 14, color: fg),
          Container(
            width: 28,
            height: 32,
            decoration: BoxDecoration(
              border: Border.all(color: fg),
              color: Colors.blue.withValues(alpha: 0.1),
            ),
            child: const Center(child: Text('S.C.', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold))),
          ),
          const SizedBox(height: 4),
          Text(
            _formatLength(e.value, e.isElectricalLength, e.velocityFactor),
            style: const TextStyle(fontSize: 9, fontFamily: 'monospace'),
          ),
        ],
      );
    } else if (e is OpenStub) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(width: 2, height: 14, color: fg),
          Container(
            width: 28,
            height: 32,
            decoration: BoxDecoration(
              border: Border.all(color: fg),
              color: Colors.orange.withValues(alpha: 0.1),
            ),
            child: const Center(child: Text('O.C.', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold))),
          ),
          const SizedBox(height: 4),
          Text(
            _formatLength(e.value, e.isElectricalLength, e.velocityFactor),
            style: const TextStyle(fontSize: 9, fontFamily: 'monospace'),
          ),
        ],
      );
    } else if (e is LoadElement) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 34,
            height: 36,
            decoration: BoxDecoration(
              color: fg,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Center(
              child: Text(
                'ZL',
                style: TextStyle(color: Theme.of(context).cardColor, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${e.value.toStringAsFixed(1)}${e.imaginaryValue >= 0 ? '+' : '-'}j${e.imaginaryValue.abs().toStringAsFixed(1)}Ω',
            style: const TextStyle(fontSize: 9, fontFamily: 'monospace'),
          ),
        ],
      );
    } else {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 24,
            decoration: BoxDecoration(
              border: Border.all(color: fg),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Center(
              child: Text(
                '${e.value.toStringAsFixed(2)}${e.unit}',
                style: const TextStyle(fontSize: 8, fontFamily: 'monospace'),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(e.displayName, style: const TextStyle(fontSize: 9)),
        ],
      );
    }
  }
}
